@testable import FoundationModelsAgents
import Testing
import Yams

/// Pins `ScheduleFileText`: a change of a key replaces the lines of that key
/// only, thus the other keys, their order, and the comments of the file stay.
@Suite("Schedule file text")
struct ScheduleFileTextTests {
    /// The text of a file with comments.
    private static let commentedText = """
        ---
        # The daily report.
        title: Old title
        schedule: "0 9 * * 1-5"   # weekdays
        # The agent of each firing.
        agent: reporter
        ---
        Write the report.

        """

    /// A text value as the writer writes it.
    ///
    /// - Parameter text: The text.
    /// - Returns: The node.
    private static func text(_ text: String) -> Node {
        Node(text, Tag(.str), .doubleQuoted)
    }

    @Test("a change of one key keeps the other keys, their order and each comment line")
    func changeKeepsOtherLines() throws {
        let changed = try ScheduleFileText.changed(
            Self.commentedText, with: [ScheduleKeyChange(key: "title", value: Self.text("New title"))], prompt: nil)

        #expect(changed == Self.commentedText.replacingOccurrences(of: "title: Old title", with: "title: \"New title\""))
    }

    @Test("a comment at the end of a changed key line stays")
    func endOfLineCommentStays() throws {
        let changed = try ScheduleFileText.changed(
            Self.commentedText, with: [ScheduleKeyChange(key: "schedule", value: Self.text("every 1 hour"))],
            prompt: nil)

        #expect(
            changed == Self.commentedText.replacingOccurrences(
                of: "schedule: \"0 9 * * 1-5\"", with: "schedule: \"every 1 hour\""))
    }

    @Test("a new key goes after the last line of the frontmatter")
    func newKeyGoesLast() throws {
        let changed = try ScheduleFileText.changed(
            Self.commentedText, with: [ScheduleKeyChange(key: "machine", value: Self.text("studio"))], prompt: nil)

        #expect(
            changed == Self.commentedText.replacingOccurrences(
                of: "agent: reporter\n", with: "agent: reporter\nmachine: \"studio\"\n"))
    }

    @Test("a removed key leaves the comment at the end of its line")
    func removedKeyLeavesComment() throws {
        let changed = try ScheduleFileText.changed(
            Self.commentedText, with: [ScheduleKeyChange(key: "schedule", value: nil)], prompt: nil)

        #expect(
            changed == Self.commentedText.replacingOccurrences(of: "schedule: \"0 9 * * 1-5\"   ", with: ""))
    }

    @Test("a changed list keeps the comment lines between its items")
    func changedListKeepsInnerComments() throws {
        let text = "---\nschedule: \"0 9 * * *\"\ntags:\n  - a\n  # the second tag\n  - b\n---\nPrompt.\n"
        let tags = Node.sequence(Node.Sequence([Self.text("a")], Tag(.seq), .flow))

        let changed = try ScheduleFileText.changed(text, with: [ScheduleKeyChange(key: "tags", value: tags)], prompt: nil)

        #expect(changed == "---\nschedule: \"0 9 * * *\"\n  # the second tag\ntags: [\"a\"]\n---\nPrompt.\n")
    }

    @Test("a frontmatter that is not a mapping gives nil")
    func listFrontmatterGivesNil() throws {
        let changed = try ScheduleFileText.changed(
            "---\n- one\n---\nPrompt.\n", with: [ScheduleKeyChange(key: "title", value: Self.text("x"))], prompt: nil)

        #expect(changed == nil)
    }

    @Test("a new prompt replaces the body only")
    func newPromptKeepsFrontmatter() throws {
        let changed = try ScheduleFileText.changed(Self.commentedText, with: [], prompt: "A new prompt.\n")

        #expect(changed == Self.commentedText.replacingOccurrences(of: "Write the report.\n", with: "A new prompt.\n"))
    }

    @Test("a flow mapping is written again with the changed key")
    func flowMappingIsWrittenAgain() throws {
        let changed = try ScheduleFileText.changed(
            "---\n{schedule: \"0 9 * * *\", title: a}\n---\nPrompt.\n",
            with: [ScheduleKeyChange(key: "title", value: Self.text("b"))], prompt: nil)

        #expect(changed == "---\nschedule: \"0 9 * * *\"\ntitle: \"b\"\n---\nPrompt.\n")
    }

    @Test("make writes each key in the given order, then the prompt")
    func makeWritesKeysInOrder() throws {
        let made = try ScheduleFileText.make(
            [
                ScheduleKeyChange(key: "title", value: Self.text("Report")),
                ScheduleKeyChange(key: "schedule", value: Self.text("0 9 * * *"))
            ], prompt: "Prompt.\n")

        #expect(made == "---\ntitle: \"Report\"\nschedule: \"0 9 * * *\"\n---\nPrompt.\n")
    }
}
