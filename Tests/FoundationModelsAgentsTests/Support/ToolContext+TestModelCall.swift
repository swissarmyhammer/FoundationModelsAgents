import Foundation
import FoundationModelsExtras
import ULID

@testable import FoundationModelsAgents

extension ToolContext {
    /// Makes the context of a tool call of a model, in the run plane of an
    /// interactive session: the one form that the tests of a model call use.
    ///
    /// - Parameters:
    ///   - session: The session of the model. The default is a new session.
    ///   - tool: The name of the tool of the call. The default is `graphql`.
    ///   - op: The op of the call. The default is `query`.
    ///   - completionToken: The completion token of the call. The default is
    ///     a new token.
    ///   - modelTextBudget: The budget of the model text of the answer, or
    ///     `nil` for no budget.
    ///   - attachmentSink: Gets each attachment of the call. The default
    ///     drops it.
    ///   - workingDirectory: The working directory of the session of the
    ///     model, or `nil` (the default) for a session with no folder.
    /// - Returns: The context.
    static func testModelCall(
        in session: ULID = ULID(), tool: String = "graphql", op: String = "query",
        completionToken: String = ToolContext.makeCompletionToken(), modelTextBudget: ModelTextBudget? = nil,
        attachmentSink: @escaping @Sendable (ToolCallAttachment) -> Void = { _ in }, workingDirectory: URL? = nil
    ) -> ToolContext {
        ToolContext(
            sessionID: session,
            runPlane: RunPlane(userPresence: .interactive, workRegistry: WorkRegistry(sessionID: session)),
            sink: DroppingSink(), tool: tool, op: op, completionToken: completionToken, isCancelled: { false },
            attachmentSink: attachmentSink, inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace,
            correctiveRetryCap: nil, personNoticeSink: DroppingPersonNoticeSink(), workingDirectory: workingDirectory,
            modelTextBudget: modelTextBudget)
    }

    /// Makes the context of a call of the `agents` tool by a model whose
    /// context has room for `room` tokens of the answer.
    ///
    /// - Parameters:
    ///   - op: The op of the call.
    ///   - room: The tokens that the context of the model has left.
    ///   - countTokens: Counts the tokens of a text.
    /// - Returns: The context.
    static func testAgentsCall(
        op: String, room: Int, countTokens: @escaping @Sendable (String) -> Int
    ) -> ToolContext {
        testModelCall(
            tool: ToolVocabulary.agentsToolName, op: op,
            modelTextBudget: ModelTextBudget(tokensLeft: { room }, countTokens: countTokens))
    }
}
