import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import GraphQL
import Testing

/// Pins contract rule 5 for the result of each write verb of the
/// `schedules` tool: the verb and its mutation, with the same input, make the
/// same files.
@Suite("Schedules graph conformance")
struct SchedulesGraphConformanceTests {
    /// A write verb in its two forms.
    struct Write: Sendable, CustomTestStringConvertible {
        /// The op of the tool.
        let op: String

        /// The fields of the call of the tool.
        let fields: [String: String]

        /// The mutation of the endpoint.
        let mutation: String

        /// The input of the mutation.
        let input: [String: Map]

        var testDescription: String {
            "\(op) and \(mutation)"
        }
    }

    /// The id of the schedule of each write.
    private static let id = ScheduleFixture.id

    /// The folder of a new schedule, which the two sides give: the tool gives
    /// the folder of its session to a call with none, and the endpoint has no
    /// session.
    private static let folder = "/tmp/schedules-graph-folder"

    /// One write for each write verb of the tool.
    private static let writes = [
        Write(
            op: "add schedule",
            fields: ["id": "weekly", "schedule": ScheduleFixture.cron, "prompt": "Review.", "folder": folder],
            mutation: "addSchedule",
            input: [
                "id": .string("weekly"), "schedule": .string(ScheduleFixture.cron), "prompt": .string("Review."),
                "folder": .string(folder)
            ]),
        Write(
            op: "edit schedule", fields: ["id": id, "title": "Daily"], mutation: "updateSchedule",
            input: ["id": .string(id), "title": .string("Daily")]),
        Write(
            op: "disable schedule", fields: ["id": id], mutation: "updateSchedule",
            input: ["id": .string(id), "enabled": .bool(false)]),
        Write(op: "trash schedule", fields: ["id": id], mutation: "trashSchedule", input: ["id": .string(id)])
    ]

    /// A trash id in a path of the Trash: a ULID, 26 digits of Crockford
    /// base 32.
    private static var trashID: Regex<Substring> {
        /[0-9A-HJKMNP-TV-Z]{26}/
    }

    /// Gives the text of each file of the user layer of a fixture, by its
    /// path, with each trash id in a path masked.
    ///
    /// - Parameter fixture: The fixture.
    /// - Returns: The files.
    /// - Throws: The error of the file system.
    private static func files(of fixture: SchedulesGraphFixture) throws -> [String: String] {
        let layer = fixture.harness.user
        var files: [String: String] = [:]
        for path in try FileManager.default.subpathsOfDirectory(atPath: layer.root.path) {
            files[path.replacing(trashID, with: "<trash id>")] = (try? layer.text(at: path)) ?? "folder"
        }
        return files
    }

    @Test("a write verb of the tool and its mutation with the same input make the same files", arguments: writes)
    func writesMakeTheSameFiles(write: Write) async throws {
        let tool = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)
        let endpoint = try await SchedulesGraphFixture.make(holding: SchedulesToolHarness.ownLines)
        let before = try Self.files(of: tool)

        let answer = try await tool.harness.perform(write.op, write.fields)
        let reply = try await endpoint.mutate(write.mutation, write.input)

        #expect(reply.codes.isEmpty, "\(reply.text)")
        #expect(try Self.files(of: tool) != before, "\(answer)")
        #expect(try Self.files(of: tool) == Self.files(of: endpoint))
        await tool.tearDown()
        await endpoint.tearDown()
    }

    @Test("show schedule shows each value of the schedule that the endpoint gives")
    func showGivesTheValuesOfTheItem() async throws {
        let fixture = try await SchedulesGraphFixture.make(
            holding: SchedulesToolHarness.ownLines + ["title: Morning report"])

        let reply = try await fixture.run("{ schedule(id: \"\(Self.id)\") { id title agent state machine } }")
        let shown = try await fixture.harness.perform("show schedule", ["id": Self.id])

        for value in try reply.object("schedule").values {
            let text = try #require(value as? String)
            #expect(shown.contains(text), "\(text) is not in: \(shown)")
        }
        await fixture.tearDown()
    }
}
