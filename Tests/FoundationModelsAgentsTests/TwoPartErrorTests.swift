import Foundation
import FoundationModels
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Testing

/// Pins the two-part error (Extras `docs/SHARED-SURFACES.md`, "The two-part
/// error"): each error has a code, a text for a person (`message`), and a
/// text for a model (`correction`). A tool answers the shared render
/// `{"code", "message", "correction"}`, and an endpoint gives the correction
/// in `extensions.correction`.
@Suite("The two-part error")
struct TwoPartErrorTests {
    /// The keys of the answer of a tool for an error, sorted.
    private static let answerKeys = ["code", "correction", "message"]

    /// An id that the id rule refuses.
    private static let invalidID = "Bad_ID"

    /// The words of the items that a person text can name: a noun of the
    /// catalog is also the name of a root field of its endpoint.
    private static let nounNames: Set<String> = [
        AgentsAliases.agent.singular, AgentsAliases.agent.plural, SchedulesAliases.schedule.singular,
        SchedulesAliases.schedule.plural,
    ]

    /// The name of the tool that runs a GraphQL document.
    private static let graphQLToolName = "graphql"

    /// An id that no run has.
    private static let unknownRunID = "no-such-run"

    /// The message of a `send caller` call.
    private static let message = "The parser has a second entry point."

    /// The frontmatter of a schedule file that does not load: it has no
    /// `schedule` key.
    private static let scheduleWithNoSchedule = "title: no schedule key"

    // MARK: - The answer of a tool

    @Test("a refusal of the agents tool answers the code, the message and the correction")
    func agentsToolRefusalHasThreeKeys() async throws {
        let (harness, layer) = try await AgentsToolHarness.makeEmpty()
        defer {
            try? harness.delete()
            try? layer.delete()
        }

        let answer = try await harness.call("add agent", ["id": Self.invalidID, "description": "Reviews."])

        #expect(try Self.keys(of: answer) == Self.answerKeys, "\(answer)")
    }

    @Test("a refusal of the schedules tool answers the code, the message and the correction")
    func schedulesToolRefusalHasThreeKeys() async throws {
        let harness = try await SchedulesToolHarness.make()

        let answer = try await harness.call(
            "add schedule", ["id": Self.invalidID, "schedule": ScheduleFixture.cron, "prompt": "Review."])

        #expect(try Self.keys(of: answer) == Self.answerKeys, "\(answer)")
        await harness.tearDown()
    }

    @Test("check agent with an id that no run has answers NOT_FOUND")
    func unknownRunIsNotFound() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await harness.call("check agent", ["id": Self.unknownRunID])

        #expect(ToolAnswerFields.code(of: answer) == ToolkitCode.notFound, "\(answer)")
    }

    @Test("send caller in a session with no caller answers INVALID_AGENT")
    func noCallerIsInvalid() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let answer = try await harness.call("send caller", ["message": Self.message])

        #expect(ToolAnswerFields.code(of: answer) == AgentsAliases.agent.errorCodes.invalid, "\(answer)")
    }

    @Test("show schedule of a file that did not load answers INVALID_SCHEDULE")
    func notLoadedScheduleIsInvalid() async throws {
        let harness = try await SchedulesToolHarness.make(holding: [Self.scheduleWithNoSchedule])

        let answer = try await harness.call("show schedule", ["id": ScheduleFixture.id])

        #expect(ToolAnswerFields.code(of: answer) == SchedulesAliases.schedule.errorCodes.invalid, "\(answer)")
        await harness.tearDown()
    }

    // MARK: - The error of an endpoint

    @Test("an error of the agents endpoint gives its correction in extensions.correction")
    func agentsEndpointErrorHasCorrection() async throws {
        let layer = try TemporaryLayer.makeEmpty()
        defer { try? layer.delete() }
        let fixture = try await AgentsGraphFixture.make(layers: [layer.layer])

        let reply = try await fixture.run(
            "mutation($input: AddAgentInput!) { addAgent(input: $input) { id } }",
            variables: AgentsGraphMutationTests.input(["id": .string(Self.invalidID), "description": .string("R.")]))

        #expect(reply.corrections.count == 1 && reply.corrections.allSatisfy { $0 != nil }, "\(reply.text)")
    }

    @Test("an error of the schedules endpoint gives its correction in extensions.correction")
    func schedulesEndpointErrorHasCorrection() async throws {
        let fixture = try await SchedulesGraphFixture.make()

        let reply = try await fixture.mutate(
            "addSchedule",
            ["id": .string(Self.invalidID), "schedule": .string(ScheduleFixture.cron), "prompt": .string("Review.")])

        #expect(reply.corrections.count == 1 && reply.corrections.allSatisfy { $0 != nil }, "\(reply.text)")
        await fixture.tearDown()
    }

    // MARK: - The two texts of each error

    @Test("each error has a code, a person text and a correction", arguments: TwoPartErrorSamples.names)
    func eachErrorHasTwoTexts(name: String) throws {
        let error = try #require(TwoPartErrorSamples.all[name] as? any CodedError, "\(name) is not a CodedError")

        #expect(error.correction?.isEmpty == false, "\(name) has no correction")
    }

    @Test("a person text names no operation and no field", arguments: TwoPartErrorSamples.names)
    func personTextNamesNoOperation(name: String) async throws {
        let error = try #require(TwoPartErrorSamples.all[name] as? any CodedError, "\(name) is not a CodedError")
        let names = try await Self.operationAndFieldNames()

        #expect(Self.named(in: error.message, among: names).isEmpty, "\(name): \(error.message)")
    }

    @Test("the refusal of a session agent has a person text that names no operation")
    func sessionAgentRefusalNamesNoOperation() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }
        let names = try await Self.operationAndFieldNames()
        var refusal: (any Error)?
        do {
            _ = try harness.runHarness.registry.catalog().sessionAgent(named: "nobody")
        } catch {
            refusal = error
        }

        let error = try #require(refusal as? any CodedError, "the refusal is not a CodedError")
        #expect(Self.named(in: error.message, among: names).isEmpty, "\(error.message)")
    }

    // MARK: - Support

    /// Gives the keys of the JSON object of a tool answer, sorted.
    ///
    /// - Parameter answer: The answer of the tool.
    /// - Returns: The keys.
    /// - Throws: A failed requirement when the answer is not a JSON object.
    private static func keys(of answer: String) throws -> [String] {
        let object = try #require(
            try? JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any], "not a JSON object")
        return object.keys.sorted()
    }

    /// Gives each name that a person text must not hold: the op of each
    /// operation of the `agents` tool and of the `schedules` tool, each field
    /// of the groups `agents` and `schedules` with its root field, and the
    /// name of the `graphql` tool. A noun of the catalog is not in the list.
    ///
    /// - Returns: The names.
    /// - Throws: The error of a harness.
    private static func operationAndFieldNames() async throws -> Set<String> {
        let agents = try await AgentsToolHarness.make()
        defer { try? agents.delete() }
        let schedules = try await SchedulesGraphFixture.make()
        let groups = agents.tool.graphQLGroups + [schedules.graph.catalogGroup]
        let fields = groups.flatMap { group in
            [group.standardFields, group.extraFields].flatMap { fields in
                [fields.query, fields.mutation].flatMap { map in Array(map.keys) + Array(map.values) }
            }
        }
        let ops = (agents.tool.operationDescriptors + schedules.harness.tool.operationDescriptors).map(\.opString)
        await schedules.tearDown()
        return Set(fields + ops + [graphQLToolName]).subtracting(nounNames)
    }

    /// Gives each name of `names` that `text` holds as a whole word, with
    /// case.
    ///
    /// - Parameters:
    ///   - text: The person text.
    ///   - names: The names of the operations and of the fields.
    /// - Returns: The names in the text, sorted.
    private static func named(in text: String, among names: Set<String>) -> [String] {
        names.filter { name in
            text.range(of: "\\b\(NSRegularExpression.escapedPattern(for: name))\\b", options: .regularExpression) != nil
        }.sorted()
    }
}
