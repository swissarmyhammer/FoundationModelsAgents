import FoundationModels
import Synchronization

@testable import FoundationModelsAgents

/// One step of a scripted play.
enum ScriptedAgentStep: Sendable {
    /// Calls the mounted tool `name` with the arguments `argumentsJSON`.
    ///
    /// The real `LanguageModelSession` runs the tool and writes its output
    /// into the transcript. The next step then runs.
    case toolCall(name: String, argumentsJSON: String)

    /// Calls the mounted tool `name` with the arguments that `arguments`
    /// holds when the model reaches the step. The test sets the arguments
    /// after it makes the script.
    case deferredToolCall(name: String, arguments: ScriptedArguments)

    /// Calls the mounted tool `name` `count` times with `argumentsJSON` in
    /// one pass: one `.toolCalls` entry that holds `count` calls.
    case repeatedToolCall(name: String, argumentsJSON: String, count: Int)

    /// Calls the mounted tool `name` with the op `operation` and, as `id`,
    /// the completion token of the pending envelope in the last tool output
    /// of the transcript. Thus the call names a background call of the pass
    /// before, as a model does when it reads the envelope.
    case toolCallWithLastToken(name: String, operation: String)

    /// Answers with `text`. The turn ends here.
    case finalText(String)

    /// Answers with the text of each prompt of the session after the first
    /// prompt, with a blank line between two prompts. The turn ends here.
    ///
    /// A run that waits for its children reads their final messages as mail,
    /// in the prompts of its answers to mail. Thus this answer holds each
    /// final message that the run read.
    case finalTextOfLaterPrompts

    /// Answers with the text of the newest prompt of the session only. The
    /// turn ends here.
    ///
    /// A real model replies to each final message by itself. Thus a run that
    /// reads one final message in each answer to mail answers with that
    /// final message only, and not with the final messages of earlier
    /// answers.
    case finalTextOfLastPrompt

    /// Holds the turn until the test opens the gate. The step gives no
    /// output, thus the next output step runs in the same generation call.
    case wait(ScriptedGate)

    /// Holds the turn until the test opens the gate, only in the first life of
    /// the session: a restored session continues the same play, and its
    /// transcript has the restored-run prompt
    /// (`AgentsToolText.restoredRunContinue`), thus it passes the step. A test
    /// uses it to cut a session in an answer of its first life.
    case waitInFirstLife(ScriptedGate)

    /// Holds the turn until the test opens the gate, also when the turn is
    /// cancelled (``ScriptedGate/waitThroughCancel()``). Thus a run that
    /// cancels this run waits for it until the test opens the gate. The step
    /// gives no output.
    case holdThroughCancel(ScriptedGate)

    /// Throws `error` from the generation call that reaches the step. The
    /// step gives no output, thus a later call at the same position throws
    /// again.
    case fail(any Error & Sendable)
}

/// The steps that a session plays when its key matches.
struct ScriptedAgentPlay: Sendable {
    /// The text that selects the play.
    ///
    /// The play matches a session when the session instructions or the first
    /// prompt of the session contain this text.
    let key: String

    /// The steps of the play, in order. They continue across the turns of
    /// one session.
    let steps: [ScriptedAgentStep]
}

/// A failure of a scripted generation call.
enum ScriptedAgentModelError: Error, Equatable {
    /// No play key is in the session instructions or in the first prompt.
    case noMatchingPlay(instructions: String, firstPrompt: String)

    /// The session asked for one more output after the last step of the play.
    case playExhausted(key: String)
}

/// The script that each ``ScriptedAgentModel`` of one profile plays.
///
/// The script also records each prompt and each tool output that the model
/// gets, and the tool names of each play, thus a test reads them back from
/// the script it made.
///
/// A class, because each slot model and the test share one script. The
/// identity of the script is the cache key of the executor. A `Mutex`
/// guards each log, thus the `Sendable` conformance is compiler-checked.
final class ScriptedAgentScript: Sendable {
    /// The plays, in match order. The first play that matches wins.
    let plays: [ScriptedAgentPlay]

    /// The prompts that the model got, and the tests that wait for a prompt.
    private struct PromptLog {
        /// One test that waits for a prompt that holds `text`.
        struct Waiter {
            /// The text that the prompt holds.
            let text: String

            /// The continuation of the test.
            let continuation: CheckedContinuation<Void, Never>
        }

        /// The prompts that the model got, in arrival order.
        var prompts: [String] = []

        /// The tests that wait for a prompt.
        var waiters: [Waiter] = []
    }

    /// The prompts that the model got, in arrival order, and the tests that
    /// wait for a prompt (``waitForPrompt(containing:)``).
    private let promptLog = Mutex(PromptLog())

    /// The tool outputs that the model got, in arrival order.
    private let toolOutputLog = Mutex<[String]>([])

    /// The names of the tools that the model could call, by the key of the
    /// play of the session.
    private let toolNameLog = Mutex<[String: [String]]>([:])

    /// Makes a script of `plays`.
    ///
    /// - Parameter plays: The plays, in match order.
    init(_ plays: [ScriptedAgentPlay]) {
        self.plays = plays
    }

    /// The prompts that the model got, in arrival order. A tool round of a
    /// turn gives no new prompt, thus each turn records its prompt one time.
    var prompts: [String] {
        promptLog.withLock { $0.prompts }
    }

    /// Records `prompt`, and resumes each test that waits for a prompt that
    /// holds a text of `prompt`.
    ///
    /// - Parameter prompt: The prompt that the model got.
    func record(prompt: String) {
        let arrived = promptLog.withLock { log in
            log.prompts.append(prompt)
            let arrived = log.waiters.filter { prompt.contains($0.text) }
            log.waiters.removeAll { prompt.contains($0.text) }
            return arrived
        }
        for waiter in arrived {
            waiter.continuation.resume()
        }
    }

    /// Waits until the model got a prompt that holds `text`. Returns at once
    /// when the model got such a prompt already.
    ///
    /// The wait is an event: ``record(prompt:)`` resumes it. It uses no clock.
    ///
    /// - Parameter text: The text that the prompt holds.
    func waitForPrompt(containing text: String) async {
        await withCheckedContinuation { continuation in
            let hasArrived = promptLog.withLock { log in
                guard !log.prompts.contains(where: { $0.contains(text) }) else {
                    return true
                }
                log.waiters.append(PromptLog.Waiter(text: text, continuation: continuation))
                return false
            }
            if hasArrived {
                continuation.resume()
            }
        }
    }

    /// The text of each tool output that the model got, in arrival order.
    /// Each tool round records the output of its last tool call one time.
    var toolOutputs: [String] {
        toolOutputLog.withLock { $0 }
    }

    /// Records the text of a tool output.
    ///
    /// - Parameter toolOutput: The text of the tool output that the model
    ///   got.
    func record(toolOutput: String) {
        toolOutputLog.withLock { $0.append(toolOutput) }
    }

    /// The names of the tools that the session of the play `key` could
    /// call, in the order of the session.
    ///
    /// - Parameter key: The key of a play.
    /// - Returns: The names, or `nil` when no generation call played `key`.
    func toolNames(ofPlay key: String) -> [String]? {
        toolNameLog.withLock { $0[key] }
    }

    /// Records the names of the tools that the session of the play `key`
    /// could call in a generation call.
    ///
    /// - Parameters:
    ///   - toolNames: The names of the enabled tool definitions.
    ///   - key: The key of the play of the session.
    func record(toolNames: [String], ofPlay key: String) {
        toolNameLog.withLock { $0[key] = toolNames }
    }

    /// The play whose key is in `instructions` or in `firstPrompt`.
    ///
    /// - Parameters:
    ///   - instructions: The text of the session instructions.
    ///   - firstPrompt: The text of the first prompt of the session.
    /// - Returns: The first play that matches.
    /// - Throws: ``ScriptedAgentModelError/noMatchingPlay(instructions:firstPrompt:)``
    ///   when no play matches.
    func play(instructions: String, firstPrompt: String) throws -> ScriptedAgentPlay {
        let match = plays.first { play in
            instructions.contains(play.key) || firstPrompt.contains(play.key)
        }
        if let match {
            return match
        }
        throw ScriptedAgentModelError.noMatchingPlay(instructions: instructions, firstPrompt: firstPrompt)
    }
}

/// A tool-calling `LanguageModel` that plays a ``ScriptedAgentScript``.
///
/// The model keeps no generation state. Each generation call reads the full
/// transcript that the session gives it, and counts the tool calls and the
/// responses in it. That count is the position in the play. Thus the play
/// continues across tool rounds and across turns of one session.
struct ScriptedAgentModel: LanguageModel {
    /// The executor that plays the script.
    typealias Executor = ScriptedAgentExecutor

    /// The script that the model plays.
    let script: ScriptedAgentScript

    /// Tool calling only. Without it, the SDK refuses a session with tools.
    var capabilities: LanguageModelCapabilities {
        LanguageModelCapabilities([.toolCalling])
    }

    /// The cache key of the executor: the identity of the script.
    var executorConfiguration: ScriptedAgentExecutor.Configuration {
        ScriptedAgentExecutor.Configuration(script: ObjectIdentifier(script))
    }
}

/// The executor of ``ScriptedAgentModel``: it emits the next output step of
/// the play.
struct ScriptedAgentExecutor: LanguageModelExecutor {
    /// The cache key that the SDK makes and reuses the executor by.
    struct Configuration: Sendable, Hashable {
        /// The identity of the script that the model plays.
        let script: ObjectIdentifier
    }

    /// The model that this executor runs for.
    typealias Model = ScriptedAgentModel

    /// One step that gives output: the steps of ``ScriptedAgentStep``
    /// without the gate and the failure.
    private enum Output {
        /// Calls the tool `name` `count` times with `argumentsJSON` in one
        /// `.toolCalls` entry.
        case toolCalls(name: String, argumentsJSON: String, count: Int)

        /// Answers with the text.
        case finalText(String)
    }

    /// The token count of each emitted fragment. The scripted model meters
    /// nothing.
    private static let emittedTokenCount = 1

    /// The count of calls in the pass of a step with one tool call.
    private static let singleCall = 1

    /// Makes an executor. The configuration holds nothing that the executor
    /// reads: the script arrives with the model on each call.
    ///
    /// - Parameter configuration: The cache key.
    /// - Throws: Never. `throws` comes from the `LanguageModelExecutor`
    ///   requirement.
    init(configuration: Configuration) throws {}

    /// Records a new prompt, finds the play, records the tool names of the
    /// play, waits on each gate before the next output step, and emits that
    /// step.
    ///
    /// - Parameters:
    ///   - request: The generation request with the full transcript.
    ///   - model: The model with the script.
    ///   - channel: The channel that the output goes into.
    /// - Throws: ``ScriptedAgentModelError`` when no play matches or the play
    ///   has no more output steps, `CancellationError` from a gate, or the
    ///   error of a ``ScriptedAgentStep/fail(_:)`` step.
    func respond(
        to request: LanguageModelExecutorGenerationRequest,
        model: ScriptedAgentModel,
        streamingInto channel: LanguageModelExecutorGenerationChannel
    ) async throws {
        let transcript = request.transcript
        if case .prompt(let prompt) = transcript.last {
            model.script.record(prompt: ScriptedTranscriptText.text(of: prompt.segments))
        }
        if case .toolOutput(let output) = transcript.last {
            model.script.record(toolOutput: ScriptedTranscriptText.text(of: output.segments))
        }
        let play = try model.script.play(
            instructions: ScriptedTranscriptText.instructions(of: transcript),
            firstPrompt: ScriptedTranscriptText.firstPrompt(of: transcript))
        model.script.record(toolNames: request.enabledToolDefinitions.map(\.name), ofPlay: play.key)
        let position = Self.outputCount(in: transcript)
        let step = try await Self.nextOutputStep(of: play, after: position, in: transcript)
        await Self.emit(step, position: position, into: channel)
    }

    /// The number of output steps that the transcript already holds: one for
    /// each `.toolCalls` entry and one for each `.response` entry.
    ///
    /// - Parameter transcript: The transcript of the generation call.
    /// - Returns: The count of played output steps.
    private static func outputCount(in transcript: Transcript) -> Int {
        transcript.count(where: { entry in
            if case .toolCalls = entry { return true }
            if case .response = entry { return true }
            return false
        })
    }

    /// Waits on each gate after the played output steps, and gives the next
    /// output step.
    ///
    /// - Parameters:
    ///   - play: The play of the session.
    ///   - position: The count of played output steps.
    ///   - transcript: The transcript of the generation call. A
    ///     ``ScriptedAgentStep/finalTextOfLaterPrompts`` step and a
    ///     ``ScriptedAgentStep/finalTextOfLastPrompt`` step read its prompts.
    /// - Returns: The next output step.
    /// - Throws: ``ScriptedAgentModelError/playExhausted(key:)`` when the play
    ///   has no more output steps, `CancellationError` from a gate, or the
    ///   error of a ``ScriptedAgentStep/fail(_:)`` step.
    private static func nextOutputStep(
        of play: ScriptedAgentPlay, after position: Int, in transcript: Transcript
    ) async throws -> Output {
        var outputsSeen = 0
        for step in play.steps {
            if let output = output(of: step, in: transcript) {
                if outputsSeen == position { return output }
                outputsSeen += 1
            } else if outputsSeen == position {
                try await hold(at: step, in: transcript)
            }
        }
        throw ScriptedAgentModelError.playExhausted(key: play.key)
    }

    /// Gives the output of `step`.
    ///
    /// - Parameters:
    ///   - step: A step of the play.
    ///   - transcript: The transcript of the generation call. A
    ///     ``ScriptedAgentStep/finalTextOfLaterPrompts`` step and a
    ///     ``ScriptedAgentStep/finalTextOfLastPrompt`` step read its prompts.
    /// - Returns: The output, or `nil` for a gate or a failure step.
    private static func output(of step: ScriptedAgentStep, in transcript: Transcript) -> Output? {
        switch step {
        case .wait, .waitInFirstLife, .holdThroughCancel, .fail:
            nil
        case .toolCall(let name, let argumentsJSON):
            .toolCalls(name: name, argumentsJSON: argumentsJSON, count: singleCall)
        case .deferredToolCall(let name, let arguments):
            .toolCalls(name: name, argumentsJSON: arguments.json, count: singleCall)
        case .repeatedToolCall(let name, let argumentsJSON, let count):
            .toolCalls(name: name, argumentsJSON: argumentsJSON, count: count)
        case .toolCallWithLastToken(let name, let operation):
            .toolCalls(
                name: name,
                argumentsJSON: ScriptedTranscriptText.idArguments(
                    for: operation, id: ScriptedTranscriptText.lastCompletionToken(of: transcript)),
                count: singleCall)
        case .finalText(let text):
            .finalText(text)
        case .finalTextOfLaterPrompts:
            .finalText(ScriptedTranscriptText.laterPrompts(of: transcript))
        case .finalTextOfLastPrompt:
            .finalText(ScriptedTranscriptText.lastPrompt(of: transcript))
        }
    }

    /// Runs a step that gives no output: it waits on the gate of a
    /// ``ScriptedAgentStep/wait(_:)`` or a
    /// ``ScriptedAgentStep/holdThroughCancel(_:)`` step, or throws the error
    /// of a ``ScriptedAgentStep/fail(_:)`` step.
    ///
    /// - Parameters:
    ///   - step: A step with no output.
    ///   - transcript: The transcript of the generation call. A
    ///     ``ScriptedAgentStep/waitInFirstLife(_:)`` step reads its prompts.
    /// - Throws: `CancellationError` from a gate, or the error of the step.
    private static func hold(at step: ScriptedAgentStep, in transcript: Transcript) async throws {
        if case .wait(let gate) = step {
            try await gate.wait()
        }
        if case .waitInFirstLife(let gate) = step,
            !ScriptedTranscriptText.hasPrompt(AgentsToolText.restoredRunContinue, in: transcript)
        {
            try await gate.wait()
        }
        if case .holdThroughCancel(let gate) = step {
            await gate.waitThroughCancel()
        }
        if case .fail(let error) = step {
            throw error
        }
    }

    /// Emits one output step into `channel`.
    ///
    /// - Parameters:
    ///   - output: The output step.
    ///   - position: The position of the step, which makes the entry id and
    ///     the tool call ids.
    ///   - channel: The channel that the output goes into.
    private static func emit(
        _ output: Output, position: Int, into channel: LanguageModelExecutorGenerationChannel
    ) async {
        switch output {
        case .toolCalls(let name, let argumentsJSON, let count):
            let entryID = "scripted-call-\(position)-entry"
            for index in 0..<count {
                await channel.send(
                    .toolCalls(
                        entryID: entryID,
                        action: .toolCall(
                            id: "scripted-call-\(position)-\(index)",
                            name: name,
                            action: .appendArguments(argumentsJSON, tokenCount: emittedTokenCount))))
            }
        case .finalText(let text):
            await channel.send(.response(action: .appendText(text, tokenCount: emittedTokenCount)))
        }
    }
}
