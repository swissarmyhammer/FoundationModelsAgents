import Foundation
@testable import FoundationModelsAgents
import FoundationModelsExtras
import Testing

/// Pins `ScheduleWriter`: the add, the edit, the Trash, the turn on and
/// off, and the tags of `schedules/<id>/SCHEDULE.md` in the user layer or the
/// project layer of a `user < project` stack.
///
/// Each row makes a new `ScheduleWriterStack` in temporary folders, and
/// reads the result with the schedule reader (`ScheduleCatalogBuilder`).
/// Each row gives the writer the same fixed current time.
@Suite("Schedule writer")
struct ScheduleWriterTests {
    /// The id of the schedule that most rows write.
    private static let id = ScheduleFixture.id

    /// The current time of each write: 2027-01-01T00:00:00Z.
    private static let now = Date(timeIntervalSince1970: 1_798_761_600)

    /// One hour, in seconds.
    private static let hour: TimeInterval = 3600

    /// A time before `now`, as the file writes it.
    private static let pastTime = "2026-06-30T18:00:00Z"

    /// A time after `now`, as the file writes it.
    private static let laterTime = "2027-06-30T18:00:00Z"

    /// The time zone of the normalized form row.
    private static let paris = "Europe/Paris"

    /// The fields of a valid new schedule.
    private static let newFields = ScheduleFileFields(schedule: ScheduleFixture.cron, prompt: ScheduleFixture.prompt)

    /// The text of a schedule file in a layer before a write.
    private static let oldText = ScheduleFixture.text()

    /// The path of the facts file of the schedules in a layer.
    private static let factsPath = "schedules.facts.yaml"

    /// The text of a schedule file with comments.
    private static let commentedText = ScheduleFixture.text([
        "# The daily report.",
        "title: Old title",
        "\(ScheduleFixture.scheduleLine)   # weekdays",
        "# The agent of each firing.",
        "agent: reporter"
    ])

    /// Ids that the id rule refuses.
    private static let invalidIDs = ["Bad_ID", "a--b"]

    // MARK: - add

    @Test("add with no layer writes <user root>/schedules/<id>/SCHEDULE.md, and the file loads with no diagnostic")
    func addWritesUserLayer() throws {
        let stack = try ScheduleWriterStack.make()
        defer { stack.delete() }

        let changed = try stack.writer.add(id: Self.id, fields: Self.newFields, now: Self.now)
        let catalog = stack.catalog()

        #expect(changed == [stack.user.root.appendingPathComponent(ScheduleFixture.documentPath())])
        #expect(catalog.definition(named: Self.id)?.layer == .user)
        #expect(catalog.diagnostics.isEmpty)
    }

    @Test("add with layer project writes <project root>/schedules/<id>/SCHEDULE.md")
    func addWritesProjectLayer() throws {
        let stack = try ScheduleWriterStack.make()
        defer { stack.delete() }

        let changed = try stack.writer.add(id: Self.id, fields: Self.newFields, layer: .project, now: Self.now)

        #expect(changed == [stack.project.root.appendingPathComponent(ScheduleFixture.documentPath())])
        #expect(stack.catalog().definition(named: Self.id)?.layer == .project)
    }

    @Test("add writes the schedule in its normalized form")
    func addNormalizesSchedule() throws {
        let stack = try ScheduleWriterStack.make()
        defer { stack.delete() }
        var fields = Self.newFields
        fields.schedule = "every 60 minutes"

        _ = try stack.writer.add(id: Self.id, fields: fields, now: Self.now)

        #expect(try stack.user.text(at: ScheduleFixture.documentPath()).contains("schedule: every 1 hour\n"))
    }

    @Test("add writes until with the offset of the time zone, and the reader reads the same time")
    func addWritesUntilWithOffset() throws {
        let stack = try ScheduleWriterStack.make()
        defer { stack.delete() }
        var fields = Self.newFields
        fields.timeZone = Self.paris
        fields.until = Self.laterTime

        _ = try stack.writer.add(id: Self.id, fields: fields, now: Self.now)

        #expect(try stack.user.text(at: ScheduleFixture.documentPath()).contains("until: \"2027-06-30T20:00:00+02:00\"\n"))
        #expect(stack.catalog().definition(named: Self.id)?.until == ISO8601DateFormatter().date(from: Self.laterTime))
    }

    @Test("add of an id that exists in the target layer gives alreadyExists and changes no file")
    func addOfExistingScheduleFails() throws {
        let stack = try ScheduleWriterStack.make(user: [ScheduleFixture.documentPath(): Self.oldText])
        defer { stack.delete() }

        try stack.expectNoChange(.alreadyExists(id: Self.id, layer: .user)) {
            try stack.writer.add(id: Self.id, fields: Self.newFields, now: Self.now)
        }
    }

    @Test("add of an invalid id gives invalidID and changes no file", arguments: invalidIDs)
    func addOfInvalidIDFails(id: String) throws {
        let stack = try ScheduleWriterStack.make()
        defer { stack.delete() }

        try stack.expectNoChange(.invalidID(id)) {
            try stack.writer.add(id: id, fields: Self.newFields, now: Self.now)
        }
    }

    @Test("add of a one-time schedule in the past gives refusedSchedule and changes no file")
    func addOfPastOneTimeScheduleFails() throws {
        let stack = try ScheduleWriterStack.make()
        defer { stack.delete() }
        var fields = Self.newFields
        fields.schedule = Self.pastTime

        let error = try stack.expectNoChange { try stack.writer.add(id: Self.id, fields: fields, now: Self.now) }

        #expect(Self.isRefusedSchedule(error))
    }

    @Test("add of an until that is not later than now gives untilNotLater and changes no file")
    func addOfPastUntilFails() throws {
        let stack = try ScheduleWriterStack.make()
        defer { stack.delete() }
        var fields = Self.newFields
        fields.until = Self.pastTime

        try stack.expectNoChange(.untilNotLater(Self.pastTime)) {
            try stack.writer.add(id: Self.id, fields: fields, now: Self.now)
        }
    }

    @Test("add of a file with a finding of the schedule rules gives invalidFile and changes no file")
    func addOfInvalidFileFails() throws {
        let stack = try ScheduleWriterStack.make()
        defer { stack.delete() }
        var fields = Self.newFields
        fields.count = 0

        let error = try stack.expectNoChange { try stack.writer.add(id: Self.id, fields: fields, now: Self.now) }

        #expect(Self.isInvalidFile(error))
    }

    @Test("a stack with no project layer gives layerUnavailable")
    func missingProjectLayerFails() throws {
        let stack = try ScheduleWriterStack.make()
        defer { stack.delete() }
        let writer = ScheduleWriter(localLayers: [stack.user.userLayer])

        try stack.expectNoChange(.layerUnavailable(.project)) {
            try writer.add(id: Self.id, fields: Self.newFields, layer: .project, now: Self.now)
        }
    }

    @Test("a write never goes to a defaults layer")
    func noWriteToDefaultsLayer() throws {
        let stack = try ScheduleWriterStack.make()
        defer { stack.delete() }
        let writer = ScheduleWriter(localLayers: [stack.user.layer(source: .defaults)])

        try stack.expectNoChange(.layerUnavailable(.user)) {
            try writer.add(id: Self.id, fields: Self.newFields, now: Self.now)
        }
    }

    @Test("a write never goes to a marketplace layer above the user layer")
    func noWriteToMarketplaceLayer() throws {
        let stack = try ScheduleWriterStack.make()
        defer { stack.delete() }
        let writer = ScheduleWriter(localLayers: [stack.user.userLayer, stack.project.layer(source: .marketplace)])

        let changed = try writer.add(id: Self.id, fields: Self.newFields, now: Self.now)

        #expect(changed == [stack.user.root.appendingPathComponent(ScheduleFixture.documentPath())])
    }

    // MARK: - edit

    @Test("edit keeps the other keys, their order and the comments of the file")
    func editKeepsOtherLines() throws {
        let stack = try ScheduleWriterStack.make(user: [ScheduleFixture.documentPath(): Self.commentedText])
        defer { stack.delete() }

        _ = try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(title: "New title"), now: Self.now)

        #expect(
            try stack.user.text(at: ScheduleFixture.documentPath())
                == Self.commentedText.replacingOccurrences(of: "title: Old title", with: "title: New title"))
    }

    @Test("an edit of a file with no frontmatter adds the fences and the keys, and the text stays as the prompt")
    func editOfAFileWithNoFrontmatterAddsTheFences() throws {
        let stack = try ScheduleWriterStack.make(user: [ScheduleFixture.documentPath(): ScheduleFixture.prompt])
        defer { stack.delete() }

        _ = try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(schedule: ScheduleFixture.cron), now: Self.now)
        let text = try stack.user.text(at: ScheduleFixture.documentPath())

        #expect(text == ScheduleFixture.text(["schedule: \(ScheduleFixture.cron)"]))
    }

    @Test("an edit of a frontmatter in the flow form is refused with a corrective, and changes no file")
    func editOfFlowMappingIsRefused() throws {
        let text = "---\n{schedule: \"\(ScheduleFixture.cron)\", title: Old}\n---\n\(ScheduleFixture.prompt)"
        let stack = try ScheduleWriterStack.make(user: [ScheduleFixture.documentPath(): text])
        defer { stack.delete() }

        let error = try stack.expectNoChange {
            try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(title: "New title"), now: Self.now)
        }

        #expect(
            error?.correction
                == "The frontmatter of the SCHEDULE.md of '\(Self.id)' cannot change line by line, thus no file "
                + "changed: it is one flow mapping, such as '{a: 1}', thus its keys have no lines of their own. "
                + "Write each key on a line of its own. Correct the file, then try again.")
    }

    @Test("an edit of a frontmatter that reads only with a value in quotes is refused with a corrective that names the line")
    func editOfColonRetryTextIsRefused() throws {
        let text = ScheduleFixture.text([ScheduleFixture.scheduleLine, "title: Report: daily"])
        let stack = try ScheduleWriterStack.make(user: [ScheduleFixture.documentPath(): text])
        defer { stack.delete() }

        let error = try stack.expectNoChange {
            try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(machine: "studio"), now: Self.now)
        }

        #expect(
            error?.correction
                == "The frontmatter of the SCHEDULE.md of '\(Self.id)' cannot change line by line, thus no file "
                + "changed: the line 'title: Report: daily' reads as YAML only with its value in double quotes. "
                + "Write it as 'title: \"Report: daily\"'. Correct the file, then try again.")
    }

    @Test("each write changes only the file of that schedule, in the target layer")
    func editChangesOnlyItsFile() throws {
        let other = ScheduleFixture.documentPath(of: "other")
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): Self.oldText, other: Self.oldText],
            project: [other: Self.oldText])
        defer { stack.delete() }
        let before = try stack.snapshot()

        _ = try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(title: "New title"), now: Self.now)
        let after = try stack.snapshot()

        #expect(Set(after.keys) == Set(before.keys))
        #expect(
            after.keys.filter { after[$0] != before[$0] }
                == [stack.user.root.appendingPathComponent(ScheduleFixture.documentPath()).path])
    }

    @Test("edit with no layer writes the highest layer that holds the schedule")
    func editWritesHighestLayer() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): Self.oldText], project: [ScheduleFixture.documentPath(): Self.oldText])
        defer { stack.delete() }

        let changed = try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(title: "New title"), now: Self.now)

        #expect(changed == [stack.project.root.appendingPathComponent(ScheduleFixture.documentPath())])
        #expect(try stack.user.text(at: ScheduleFixture.documentPath()) == Self.oldText)
    }

    @Test("edit with a layer writes that layer")
    func editWritesGivenLayer() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): Self.oldText], project: [ScheduleFixture.documentPath(): Self.oldText])
        defer { stack.delete() }

        let changed = try stack.writer.edit(
            id: Self.id, fields: ScheduleFileFields(title: "New title"), layer: .user, now: Self.now)

        #expect(changed == [stack.user.root.appendingPathComponent(ScheduleFixture.documentPath())])
    }

    @Test("edit of a schedule that no layer holds gives notFound and changes no file")
    func editOfMissingScheduleFails() throws {
        let stack = try ScheduleWriterStack.make()
        defer { stack.delete() }

        try stack.expectNoChange(.notFound(id: Self.id, layer: nil, existsIn: [])) {
            try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(title: "x"), now: Self.now)
        }
    }

    @Test("edit with a layer that does not hold the schedule names the layers that hold it")
    func editOfOtherLayerNamesHolders() throws {
        let stack = try ScheduleWriterStack.make(user: [ScheduleFixture.documentPath(): Self.oldText])
        defer { stack.delete() }

        try stack.expectNoChange(.notFound(id: Self.id, layer: .project, existsIn: [.user])) {
            try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(title: "x"), layer: .project, now: Self.now)
        }
    }

    @Test("edit that gives the file a finding of the schedule rules gives invalidFile and changes no file")
    func editOfInvalidValueFails() throws {
        let stack = try ScheduleWriterStack.make(user: [ScheduleFixture.documentPath(): Self.oldText])
        defer { stack.delete() }

        let error = try stack.expectNoChange {
            try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(agent: "Bad_Agent"), now: Self.now)
        }

        #expect(Self.isInvalidFile(error))
    }

    @Test("edit removes each key that it names, and the file loads with no diagnostic")
    func editRemovesKey() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): ScheduleFixture.text([ScheduleFixture.scheduleLine, "count: 3"])])
        defer { stack.delete() }

        _ = try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(), removing: ["count"], now: Self.now)

        #expect(try stack.user.text(at: ScheduleFixture.documentPath()) == Self.oldText)
        #expect(stack.catalog().diagnostics.isEmpty)
    }

    @Test("edit cannot remove the schedule key")
    func editCannotRemoveSchedule() throws {
        let stack = try ScheduleWriterStack.make(user: [ScheduleFixture.documentPath(): Self.oldText])
        defer { stack.delete() }

        let error = try stack.expectNoChange {
            try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(), removing: ["schedule"], now: Self.now)
        }

        #expect(Self.isCannotRemove(error))
    }

    @Test("edit of the prompt replaces the body only")
    func editOfPromptKeepsFrontmatter() throws {
        let stack = try ScheduleWriterStack.make(user: [ScheduleFixture.documentPath(): Self.commentedText])
        defer { stack.delete() }

        _ = try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(prompt: "A new prompt.\n"), now: Self.now)

        #expect(
            try stack.user.text(at: ScheduleFixture.documentPath())
                == Self.commentedText.replacingOccurrences(of: ScheduleFixture.prompt, with: "A new prompt.\n"))
    }

    @Test("edit with no change writes no file")
    func editWithNoChangeWritesNothing() throws {
        let stack = try ScheduleWriterStack.make(user: [ScheduleFixture.documentPath(): Self.oldText])
        defer { stack.delete() }

        let changed = try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(), now: Self.now)

        #expect(changed.isEmpty)
    }

    // MARK: - trash, restore and empty

    /// The time of the first trash of a row.
    private static let firstTrash = Date(timeIntervalSince1970: 1_000_000)

    /// The time of the second trash of a row, after the first one.
    private static let secondTrash = Date(timeIntervalSince1970: 2_000_000)

    /// The files of a layer that holds the schedule.
    private static let scheduleFiles = [ScheduleFixture.documentPath(): oldText]

    @Test("trash moves the schedule folder of the highest layer to its Trash, and the lower copy stays")
    func trashMovesHighestCopy() throws {
        let stack = try ScheduleWriterStack.make(user: Self.scheduleFiles, project: Self.scheduleFiles)
        defer { stack.delete() }

        _ = try stack.writer.trash(id: Self.id, layer: nil, at: Self.firstTrash)

        #expect(stack.catalog().definition(named: Self.id)?.layer == .user)
    }

    @Test("trash keeps the file of the schedule byte for byte in the Trash")
    func trashKeepsTheFile() throws {
        let stack = try ScheduleWriterStack.make(user: Self.scheduleFiles)
        defer { stack.delete() }

        let copies = try stack.writer.trash(id: Self.id, layer: nil, at: Self.firstTrash)

        #expect(copies.map { try? String(contentsOf: $0.url.appending(path: "SCHEDULE.md"), encoding: .utf8) } == [Self.oldText])
    }

    @Test("trash of a schedule that no layer holds gives notFound and changes no file")
    func trashOfMissingScheduleFails() throws {
        let stack = try ScheduleWriterStack.make()
        defer { stack.delete() }

        try stack.expectNoChange(.notFound(id: Self.id, layer: nil, existsIn: [])) {
            try stack.writer.trash(id: Self.id, layer: nil, at: Self.firstTrash).map(\.url)
        }
    }

    @Test("the copies of the schedules in the Trash are newest first")
    func scheduleCopiesAreNewestFirst() throws {
        let stack = try ScheduleWriterStack.make(user: Self.scheduleFiles, project: Self.scheduleFiles)
        defer { stack.delete() }
        let first = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)
        let second = try stack.writer.trash(id: Self.id, layer: .project, at: Self.secondTrash)

        #expect(try stack.writer.trashedCopies(in: nil).map(\.trashID) == (second + first).map(\.trashID))
    }

    @Test("restore puts the schedule back in its layer")
    func restorePutsTheScheduleBack() throws {
        let stack = try ScheduleWriterStack.make(project: Self.scheduleFiles)
        defer { stack.delete() }
        _ = try stack.writer.trash(id: Self.id, layer: nil, at: Self.firstTrash)

        _ = try stack.writer.restore(id: Self.id, trashID: nil, layer: nil)

        #expect(stack.catalog().definition(named: Self.id)?.layer == .project)
    }

    @Test("a live schedule in the layer of the copy refuses the restore, and no file changes")
    func restoreOverALiveScheduleFails() throws {
        let stack = try ScheduleWriterStack.make(user: Self.scheduleFiles)
        defer { stack.delete() }
        _ = try stack.writer.trash(id: Self.id, layer: nil, at: Self.firstTrash)
        try stack.user.write(Self.oldText, at: ScheduleFixture.documentPath())

        try stack.expectNoChange(.restoreBlocked(id: Self.id, layer: .user)) {
            [try stack.writer.restore(id: Self.id, trashID: nil, layer: nil).url]
        }
    }

    @Test("restore of an id that is not in the Trash gives notInTrash")
    func restoreOfMissingScheduleFails() throws {
        let stack = try ScheduleWriterStack.make()
        defer { stack.delete() }

        try stack.expectNoChange(.notInTrash(ids: [Self.id])) {
            [try stack.writer.restore(id: Self.id, trashID: nil, layer: nil).url]
        }
    }

    @Test("emptyTrash with an id deletes each copy of that schedule")
    func emptyTrashDeletesTheSchedule() throws {
        let stack = try ScheduleWriterStack.make(user: Self.scheduleFiles, project: Self.scheduleFiles)
        defer { stack.delete() }
        _ = try stack.writer.trash(id: Self.id, layer: .user, at: Self.firstTrash)
        _ = try stack.writer.trash(id: Self.id, layer: .project, at: Self.secondTrash)

        let emptied = try stack.writer.emptyTrash(ids: [Self.id], layer: nil)

        #expect(emptied.deleted.map(\.id) == [Self.id, Self.id])
    }

    @Test("emptyTrash with an empty list of ids gives noTrashIDs")
    func emptyTrashOfNoIDsFails() throws {
        let stack = try ScheduleWriterStack.make()
        defer { stack.delete() }

        #expect(throws: ScheduleWriterError.noTrashIDs) {
            try stack.writer.emptyTrash(ids: [], layer: nil)
        }
    }

    // MARK: - enable and disable

    @Test("disable turns the schedule off, and the one new diagnostic is the off advisory")
    func disableTurnsOff() throws {
        let stack = try ScheduleWriterStack.make(user: [ScheduleFixture.documentPath(): Self.oldText])
        defer { stack.delete() }

        _ = try stack.writer.disable(id: Self.id)
        let catalog = stack.catalog()

        #expect(catalog.definition(named: Self.id)?.isEnabled == false)
        #expect(catalog.diagnostics.map(\.code) == [.disabledSchedule])
    }

    @Test("enable turns an off schedule on")
    func enableTurnsOn() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): ScheduleFixture.text([ScheduleFixture.scheduleLine, "enabled: false"])])
        defer { stack.delete() }

        _ = try stack.writer.enable(id: Self.id, now: Self.now)
        let catalog = stack.catalog()

        #expect(catalog.definition(named: Self.id)?.isEnabled == true)
        #expect(catalog.diagnostics.isEmpty)
    }

    @Test("enable of a schedule that is on writes no file")
    func enableOfOnScheduleWritesNothing() throws {
        let stack = try ScheduleWriterStack.make(user: [ScheduleFixture.documentPath(): Self.oldText])
        defer { stack.delete() }

        let changed = try stack.writer.enable(id: Self.id, now: Self.now)

        #expect(changed.isEmpty)
    }

    @Test("enable of a one-time schedule whose time is past gives ended and changes no file")
    func enableOfPastOneTimeScheduleFails() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): ScheduleFixture.text(["schedule: \"\(Self.pastTime)\"", "enabled: false"])])
        defer { stack.delete() }
        let time = try #require(ISO8601DateFormatter().date(from: Self.pastTime))

        try stack.expectNoChange(.ended(id: Self.id, end: .oneTimePassed(time), timeZone: .current)) {
            try stack.writer.enable(id: Self.id, now: Self.now)
        }
    }

    @Test("enable of a schedule whose until is past gives ended and changes no file")
    func enableOfPastUntilFails() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): ScheduleFixture.text(Self.pastUntilLines + ["enabled: false"])])
        defer { stack.delete() }
        let until = try #require(ISO8601DateFormatter().date(from: Self.pastTime))

        try stack.expectNoChange(.ended(id: Self.id, end: .untilPassed(until), timeZone: .current)) {
            try stack.writer.enable(id: Self.id, now: Self.now)
        }
    }

    @Test("the corrective of an ended schedule says why, and that an edit of until, count or schedule makes it active")
    func endedCorrectiveSaysWhatToDo() throws {
        let until = try #require(ISO8601DateFormatter().date(from: Self.pastTime))
        let message = try #require(
            ScheduleWriterError.ended(id: Self.id, end: .untilPassed(until), timeZone: .gmt).correction)

        #expect(message.contains("'until' time \(Self.pastTime) is past"))
        #expect(message.contains(ScheduleWriterError.reactivation))
    }

    @Test("the corrective of an ended schedule says that its file shows the end, and that the scheduler decides")
    func endedCorrectiveNamesTheFileView() throws {
        let message = try #require(
            ScheduleWriterError.ended(id: Self.id, end: .oneTimePassed(Self.now), timeZone: .gmt).correction)

        #expect(
            message.hasPrefix(
                "The schedule '\(Self.id)' cannot be turned on: its file shows that it has ended, because its "
                    + "one-time time 2027-01-01T00:00:00Z is past. The scheduler of each Mac decides the end from its "
                    + "own record of the schedule."))
    }

    @Test("an edit of until to a later time, with enabled true, makes an ended schedule active")
    func editOfUntilMakesActive() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): ScheduleFixture.text(Self.pastUntilLines + ["enabled: false"])])
        defer { stack.delete() }

        _ = try stack.writer.edit(
            id: Self.id, fields: ScheduleFileFields(until: Self.laterTime, enabled: true), now: Self.now)
        let definition = try #require(stack.catalog().definition(named: Self.id))

        #expect(definition.isEnabled)
        #expect(ScheduleEnd.of(schedule: definition.schedule, until: definition.until, at: Self.now) == nil)
    }

    @Test("an edit of schedule of a past one-time schedule makes it active")
    func editOfScheduleMakesActive() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): ScheduleFixture.text(["schedule: \"\(Self.pastTime)\""])])
        defer { stack.delete() }

        _ = try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(schedule: Self.laterTime), now: Self.now)
        let definition = try #require(stack.catalog().definition(named: Self.id))

        #expect(ScheduleEnd.of(schedule: definition.schedule, until: definition.until, at: Self.now) == nil)
    }

    @Test("an edit with enabled true that leaves the schedule ended gives ended and changes no file")
    func editThatLeavesEndedFails() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): ScheduleFixture.text(Self.pastUntilLines + ["enabled: false"])])
        defer { stack.delete() }
        let until = try #require(ISO8601DateFormatter().date(from: Self.pastTime))

        try stack.expectNoChange(.ended(id: Self.id, end: .untilPassed(until), timeZone: .current)) {
            try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(title: "x", enabled: true), now: Self.now)
        }
    }

    @Test("an edit of until to a time that is not later than now gives untilNotLater and changes no file")
    func editOfPastUntilFails() throws {
        let stack = try ScheduleWriterStack.make(user: [ScheduleFixture.documentPath(): Self.oldText])
        defer { stack.delete() }

        try stack.expectNoChange(.untilNotLater(Self.pastTime)) {
            try stack.writer.edit(id: Self.id, fields: ScheduleFileFields(until: Self.pastTime), now: Self.now)
        }
    }

    // MARK: - tags

    @Test("tag adds each new tag after the tags of the file")
    func tagAddsNewTags() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): ScheduleFixture.text([ScheduleFixture.scheduleLine, "tags: [a, b]"])])
        defer { stack.delete() }

        _ = try stack.writer.tag(id: Self.id, with: ["b", "c"])

        #expect(stack.catalog().definition(named: Self.id)?.tags == ["a", "b", "c"])
    }

    @Test("tag with each tag that the file has writes no file")
    func tagOfKnownTagWritesNothing() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): ScheduleFixture.text([ScheduleFixture.scheduleLine, "tags: [a]"])])
        defer { stack.delete() }

        let changed = try stack.writer.tag(id: Self.id, with: ["a"])

        #expect(changed.isEmpty)
    }

    @Test("untag removes each named tag")
    func untagRemovesTags() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): ScheduleFixture.text([ScheduleFixture.scheduleLine, "tags: [a, b, c]"])])
        defer { stack.delete() }

        _ = try stack.writer.untag(id: Self.id, removing: ["a", "c"])

        #expect(stack.catalog().definition(named: Self.id)?.tags == ["b"])
    }

    @Test("untag of the last tag removes the tags key")
    func untagOfLastTagRemovesKey() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): ScheduleFixture.text([ScheduleFixture.scheduleLine, "tags: [a]"])])
        defer { stack.delete() }

        _ = try stack.writer.untag(id: Self.id, removing: ["a"])

        #expect(try stack.user.text(at: ScheduleFixture.documentPath()) == Self.oldText)
    }

    @Test("an empty tag gives invalidTags of the shared edit and changes no file")
    func emptyTagFails() throws {
        let stack = try ScheduleWriterStack.make(user: [ScheduleFixture.documentPath(): Self.oldText])
        defer { stack.delete() }

        try stack.expectNoChange(.invalidTags(.empty(tag: " "))) {
            try stack.writer.tag(id: Self.id, with: [" "])
        }
    }

    @Test("tag of a tag that the file has by its key writes no file")
    func tagOfSameKeyWritesNothing() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): ScheduleFixture.text([ScheduleFixture.scheduleLine, "tags: [code-review]"])])
        defer { stack.delete() }

        let changed = try stack.writer.tag(id: Self.id, with: ["Code Review"])

        #expect(changed.isEmpty)
    }

    @Test("tag of a tag that the facts entry has moves the tag into the file")
    func tagLeavesTheFactsEntry() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): Self.oldText, Self.factsPath: "\(Self.id):\n  tags: [a, b]\n"])
        defer { stack.delete() }

        _ = try stack.writer.tag(id: Self.id, with: ["a"])

        #expect(stack.catalog().definition(named: Self.id)?.tags == ["a"])
        #expect(stack.facts.facts(of: Self.id)?.tags == ["b"])
    }

    @Test("untag removes the tag from the file and from the facts entry")
    func untagRemovesFromTheFacts() throws {
        let stack = try ScheduleWriterStack.make(
            user: [
                ScheduleFixture.documentPath(): ScheduleFixture.text([ScheduleFixture.scheduleLine, "tags: [a]"]),
                Self.factsPath: "\(Self.id):\n  tags: [a, b]\n"
            ])
        defer { stack.delete() }

        _ = try stack.writer.untag(id: Self.id, removing: ["a"])

        #expect(try stack.user.text(at: ScheduleFixture.documentPath()) == Self.oldText)
        #expect(stack.facts.facts(of: Self.id)?.tags == ["b"])
    }

    @Test("edit with a tag change writes the fields and the tags in one write")
    func editWithTags() throws {
        let stack = try ScheduleWriterStack.make(user: [ScheduleFixture.documentPath(): Self.oldText])
        defer { stack.delete() }

        _ = try stack.writer.edit(
            id: Self.id, fields: ScheduleFileFields(prompt: "New prompt."),
            tags: CatalogTags.edit(add: ["daily"], remove: []), now: Self.now)

        let definition = stack.catalog().definition(named: Self.id)
        #expect(definition?.tags == ["daily"])
        #expect(definition?.prompt == "New prompt.")
    }

    @Test("a frontmatter that the line edit refuses gives uneditableFrontmatter for a tag")
    func flowMappingRefusesATag() throws {
        let stack = try ScheduleWriterStack.make(
            user: [ScheduleFixture.documentPath(): "---\n{schedule: \"0 9 * * *\"}\n---\nPrompt.\n"])
        defer { stack.delete() }

        let error = try stack.expectNoChange { try stack.writer.tag(id: Self.id, with: ["a"]) }

        #expect(error?.code == CatalogTags.Code.uneditableFile)
    }

    // MARK: - fixture values

    /// The frontmatter lines of a recurring schedule whose until is past.
    private static let pastUntilLines = [ScheduleFixture.scheduleLine, "until: \"\(pastTime)\""]

    /// Tells whether `error` is a refused schedule.
    ///
    /// - Parameter error: The error of a write.
    /// - Returns: `true` for `refusedSchedule`.
    private static func isRefusedSchedule(_ error: ScheduleWriterError?) -> Bool {
        if case .refusedSchedule = error { true } else { false }
    }

    /// Tells whether `error` is a file with a finding.
    ///
    /// - Parameter error: The error of a write.
    /// - Returns: `true` for `invalidFile`.
    private static func isInvalidFile(_ error: ScheduleWriterError?) -> Bool {
        if case .invalidFile = error { true } else { false }
    }

    /// Tells whether `error` is a key that the edit cannot remove.
    ///
    /// - Parameter error: The error of a write.
    /// - Returns: `true` for `cannotRemove`.
    private static func isCannotRemove(_ error: ScheduleWriterError?) -> Bool {
        if case .cannotRemove = error { true } else { false }
    }
}

/// A `user < project` stack in temporary folders, and a writer over its two
/// layers.
private struct ScheduleWriterStack {
    /// The user layer.
    let user: TemporaryLayer

    /// The project layer.
    let project: TemporaryLayer

    /// The writer over the two layers.
    let writer: ScheduleWriter

    /// The layers of the stack, lowest precedence first.
    var layers: [DotfolderStack.Layer] {
        [user.userLayer, project.layer]
    }

    /// Makes the two layers with the files that a row gives.
    ///
    /// - Parameters:
    ///   - user: The files of the user layer, by path.
    ///   - project: The files of the project layer, by path.
    /// - Returns: The stack.
    /// - Throws: The error of the file system.
    static func make(user: [String: String] = [:], project: [String: String] = [:]) throws -> ScheduleWriterStack {
        let userLayer = try TemporaryLayer.make(holding: user)
        let projectLayer = try TemporaryLayer.make(holding: project)
        return ScheduleWriterStack(
            user: userLayer, project: projectLayer,
            writer: ScheduleWriter(localLayers: [userLayer.userLayer, projectLayer.layer]))
    }

    /// The facts file of the schedules of the user layer.
    var facts: CatalogItemFacts {
        CatalogItemFacts(layerRoot: user.root, nouns: "schedules")
    }

    /// Reads the schedules of the two layers with the schedule reader.
    ///
    /// - Returns: The catalog.
    func catalog() -> ScheduleCatalog {
        ScheduleCatalogBuilder.build(localLayers: layers)
    }

    /// Reads each item under the folders of the stack.
    ///
    /// - Returns: The contents of each item, by its path.
    /// - Throws: The error of the file system.
    func snapshot() throws -> [String: Data] {
        try TemporaryLayer.snapshot(of: [user, project])
    }

    /// Runs `operation`, and checks that it throws `expected` and that no
    /// file of the stack changes.
    ///
    /// - Parameters:
    ///   - expected: The error that `operation` must throw.
    ///   - operation: The write.
    /// - Throws: The error of the file system.
    func expectNoChange(_ expected: ScheduleWriterError, _ operation: () throws -> [URL]) throws {
        let before = try snapshot()
        #expect(throws: expected) { _ = try operation() }
        #expect(try snapshot() == before)
    }

    /// Runs `operation`, and checks that it throws and that no file of the
    /// stack changes.
    ///
    /// - Parameter operation: The write.
    /// - Returns: The error of `operation`, or `nil` when it did not throw.
    /// - Throws: The error of the file system.
    func expectNoChange(_ operation: () throws -> [URL]) throws -> ScheduleWriterError? {
        let before = try snapshot()
        let error = #expect(throws: ScheduleWriterError.self) { _ = try operation() }
        #expect(try snapshot() == before)
        return error
    }

    /// Removes the folders of the stack.
    func delete() {
        try? user.delete()
        try? project.delete()
    }
}
