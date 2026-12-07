import Foundation
import FoundationModelsExtras

/// The read of the full text of one `SCHEDULE.md` with the schedule rules:
/// the decode of the reader (`ScheduleFrontmatter.decode`) and the rules of
/// the reader (`ScheduleDefinitionRules`).
///
/// `ScheduleWriter` reads the current file and each new file with it, thus a
/// file that the writer writes loads with the same rules.
struct ScheduleFileRead {
    /// The layer of the file.
    let layer: AgentWriteLayer

    /// The decoded frontmatter, or `nil` when the file has no frontmatter
    /// block or its frontmatter did not decode.
    let frontmatter: ScheduleFrontmatter?

    /// The findings of the rules, in order.
    let findings: [ScheduleFinding]

    /// The checked values, or `nil` when a rule gave a skip.
    let checked: CheckedSchedule?

    /// Reads the full text of one schedule file.
    ///
    /// - Parameters:
    ///   - text: The full text of the file.
    ///   - layer: The layer of the file.
    init(text: String, layer: AgentWriteLayer) {
        let document = FrontmatterDocument.split(text: text)
        self.layer = layer
        frontmatter = document.frontmatter.flatMap(ScheduleFrontmatter.decode)
        guard let frontmatter else {
            findings = [ScheduleDefinitionRules.noFrontmatterFinding]
            checked = nil
            return
        }
        var rules = ScheduleDefinitionRules(frontmatter: frontmatter, layer: layer)
        checked = rules.check(body: document.body)
        findings = rules.findings
    }

    /// Gives the time zone that a new `schedule` or `until` value is read in.
    ///
    /// - Parameter text: The `timeZone` value of the call, or `nil`.
    /// - Returns: The time zone of `text`, else the time zone of the file,
    ///   else the current time zone.
    func timeZone(given text: String?) -> TimeZone {
        ScheduleFieldChanges.timeZone(of: [text, frontmatter?.timeZone])
    }
}
