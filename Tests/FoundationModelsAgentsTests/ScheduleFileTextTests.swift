@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins `ScheduleFileText`: a change of a key replaces the lines of that key
/// only, thus the other keys, their order, and the comments of the file stay.
/// A frontmatter that the line edit cannot change by its lines is refused,
/// and is never written again.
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

    /// A text value as the writer gives it.
    ///
    /// - Parameter text: The text.
    /// - Returns: The value.
    private static func text(_ text: String) -> FrontmatterValue {
        .scalar(text)
    }

    @Test("a change of one key keeps the other keys, their order and each comment line")
    func changeKeepsOtherLines() throws {
        let changed = try ScheduleFileText.changed(
            Self.commentedText, with: [ScheduleKeyChange(key: "title", value: Self.text("New title"))], prompt: nil)

        #expect(changed == Self.commentedText.replacingOccurrences(of: "title: Old title", with: "title: New title"))
    }

    @Test("a comment at the end of a changed key line stays")
    func endOfLineCommentStays() throws {
        let changed = try ScheduleFileText.changed(
            Self.commentedText, with: [ScheduleKeyChange(key: "schedule", value: Self.text("every 1 hour"))],
            prompt: nil)

        #expect(
            changed == Self.commentedText.replacingOccurrences(
                of: "schedule: \"0 9 * * 1-5\"", with: "schedule: every 1 hour"))
    }

    @Test("a new key goes after the last line of the frontmatter")
    func newKeyGoesLast() throws {
        let changed = try ScheduleFileText.changed(
            Self.commentedText, with: [ScheduleKeyChange(key: "machine", value: Self.text("studio"))], prompt: nil)

        #expect(
            changed == Self.commentedText.replacingOccurrences(
                of: "agent: reporter\n", with: "agent: reporter\nmachine: studio\n"))
    }

    @Test("a removed key leaves the comment at the end of its line")
    func removedKeyLeavesComment() throws {
        let changed = try ScheduleFileText.changed(
            Self.commentedText, with: [ScheduleKeyChange(key: "schedule", value: nil)], prompt: nil)

        #expect(
            changed == Self.commentedText.replacingOccurrences(of: "schedule: \"0 9 * * 1-5\"   ", with: ""))
    }

    @Test("a changed list keeps its block form and the comment lines between its items")
    func changedListKeepsInnerComments() throws {
        let text = "---\nschedule: \"0 9 * * *\"\ntags:\n  - a\n  # the second tag\n  - b\n---\nPrompt.\n"
        let tags = FrontmatterValue.list(["a"])

        let changed = try ScheduleFileText.changed(text, with: [ScheduleKeyChange(key: "tags", value: tags)], prompt: nil)

        #expect(changed == "---\nschedule: \"0 9 * * *\"\n  # the second tag\ntags:\n  - a\n---\nPrompt.\n")
    }

    @Test("a frontmatter that is not a mapping is refused")
    func listFrontmatterIsRefused() throws {
        #expect {
            try ScheduleFileText.changed(
                "---\n- one\n---\nPrompt.\n", with: [ScheduleKeyChange(key: "title", value: Self.text("x"))],
                prompt: nil)
        } throws: { error in
            Self.isNotParsable(error)
        }
    }

    @Test("a new prompt replaces the body only")
    func newPromptKeepsFrontmatter() throws {
        let changed = try ScheduleFileText.changed(Self.commentedText, with: [], prompt: "A new prompt.\n")

        #expect(changed == Self.commentedText.replacingOccurrences(of: "Write the report.\n", with: "A new prompt.\n"))
    }

    @Test("a flow mapping is refused, and is not written again")
    func flowMappingIsRefused() throws {
        #expect(throws: FrontmatterEditError.flowMapping) {
            try ScheduleFileText.changed(
                "---\n{schedule: \"0 9 * * *\", title: a}\n---\nPrompt.\n",
                with: [ScheduleKeyChange(key: "title", value: Self.text("b"))], prompt: nil)
        }
    }

    @Test("make writes each key in the given order, then the prompt")
    func makeWritesKeysInOrder() throws {
        let made = try ScheduleFileText.make(
            [
                ScheduleKeyChange(key: "title", value: Self.text("Report")),
                ScheduleKeyChange(key: "schedule", value: Self.text("0 9 * * *"))
            ], prompt: "Prompt.\n")

        #expect(made == "---\ntitle: Report\nschedule: 0 9 * * *\n---\nPrompt.\n")
    }

    @Test("make keeps a prompt that starts with a fence line as the body")
    func makeKeepsFencedPromptAsBody() throws {
        let prompt = "---\ntitle: In the prompt\n---\nPrompt.\n"

        let made = try ScheduleFileText.make([ScheduleKeyChange(key: "title", value: Self.text("Report"))], prompt: prompt)

        #expect(made == "---\ntitle: Report\n---\n" + prompt)
    }

    /// Tells whether an error is a refusal of a frontmatter that the line
    /// edit cannot read.
    ///
    /// - Parameter error: The error of the edit.
    /// - Returns: `true` for `notParsable`.
    private static func isNotParsable(_ error: any Error) -> Bool {
        if case .notParsable = error as? FrontmatterEditError { true } else { false }
    }
}
