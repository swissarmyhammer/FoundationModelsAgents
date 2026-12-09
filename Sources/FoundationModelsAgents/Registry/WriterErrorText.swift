import FoundationModelsExtras

/// The texts that ``AgentWriterError`` and ``ScheduleWriterError`` share.
///
/// Each text of an item takes the ``Item`` of the writer: the noun of the
/// item and the group whose fields the correction names. Thus the two
/// writers give the same words, with only the noun and the group changed.
enum WriterErrorText {
    /// The item that a writer writes: an agent or a schedule.
    struct Item: Sendable {
        /// The noun of the item, for example `agent` and `agents`.
        let noun: NounAliasTable

        /// The indefinite article of the singular noun: `a` or `an`.
        let article: String

        /// The group of the fields that a correction names.
        let group: String

        /// The item of ``AgentWriterError``.
        static let agent = Item(noun: AgentsAliases.agent, article: "an", group: GroupCorrection.agents)

        /// The item of ``ScheduleWriterError``.
        static let schedule = Item(noun: SchedulesAliases.schedule, article: "a", group: GroupCorrection.schedules)

        /// The singular noun, for example `agent`.
        var singular: String {
            noun.singular
        }
    }

    /// The text between two items of a list.
    static let listSeparator = ", "

    /// The text between two findings of a file.
    private static let findingSeparator = "; "

    // MARK: - The texts of an item

    /// Gives the texts of an id that the id rule refuses.
    ///
    /// - Parameters:
    ///   - id: The id that is not valid.
    ///   - item: The item of the writer.
    /// - Returns: The texts.
    static func invalidID(_ id: String, of item: Item) -> TwoPartText {
        TwoPartText(
            message: "“\(id)” can’t be used as the ID of \(item.article) \(item.singular).",
            correction: "The id '\(id)' is not valid. \(item.article.capitalized) \(item.singular) id has 1 to "
                + "\(AgentDefinition.idCharacterLimit) characters of a-z, 0-9 and '-'. It does not start or end "
                + "with '-', and it does not contain '--'. Use a different id.")
    }

    /// Gives the texts of an item that exists in the target layer of an add.
    ///
    /// - Parameters:
    ///   - id: The id of the item.
    ///   - layer: The target layer.
    ///   - item: The item of the writer.
    /// - Returns: The texts.
    static func alreadyExists(id: String, layer: AgentWriteLayer, of item: Item) -> TwoPartText {
        TwoPartText(
            message: "The \(item.singular) “\(id)” already exists in the \(layer.rawValue) layer.",
            correction: "The \(item.singular) '\(id)' exists in the '\(layer.rawValue)' layer. To change it, "
                + GroupCorrection.use("update(input: {id: \(GroupCorrection.quoted(id))})", in: item.group))
    }

    /// Gives the texts of a new file with findings.
    ///
    /// - Parameters:
    ///   - id: The id of the item.
    ///   - findings: The text of each finding.
    ///   - item: The item of the writer.
    /// - Returns: The texts.
    static func invalidFile(id: String, findings: [String], of item: Item) -> TwoPartText {
        let list = findings.joined(separator: findingSeparator)
        return TwoPartText(
            message: "The \(item.singular) “\(id)” isn’t valid: \(list).",
            correction: "The \(item.singular) '\(id)' is not valid: \(list). No file changed. Correct the values "
                + "that the findings name, then send the call again.")
    }

    // MARK: - The texts of the Trash

    /// Gives the texts of ids that select no copy in the Trash.
    ///
    /// - Parameters:
    ///   - ids: The ids.
    ///   - item: The item of the writer.
    /// - Returns: The texts.
    static func notInTrash(ids: [String], of item: Item) -> TwoPartText {
        TwoPartText(
            message: notInTrashMessage(ids: ids, noun: item.noun),
            correction: "No \(item.singular) with the id or the trash id "
                + ids.map { "'\($0)'" }.joined(separator: listSeparator) + " is in the Trash. "
                + Trash.searchCorrective(group: item.group))
    }

    /// Gives the person text of ids that select no copy in the Trash.
    ///
    /// - Parameters:
    ///   - ids: The ids.
    ///   - noun: The noun of the items.
    /// - Returns: The text.
    static func notInTrashMessage(ids: [String], noun: NounAliasTable) -> String {
        let names = ids.map { "“\($0)”" }.joined(separator: listSeparator)
        let items = ids.count == 1 ? "the \(noun.singular) \(names)" : "the \(noun.plural) \(names)"
        return "The Trash doesn’t have \(items)."
    }

    /// Gives the texts of an `empty trash` with an empty list of ids.
    ///
    /// - Parameter item: The item of the writer.
    /// - Returns: The texts.
    static func noTrashIDs(of item: Item) -> TwoPartText {
        TwoPartText(
            message: "No \(item.noun.plural) were chosen, so nothing was deleted.",
            correction: "The list of ids is empty, thus nothing was deleted. Give one id or more, or leave the ids "
                + "out to delete each \(item.singular) in the Trash.")
    }

    // MARK: - The texts of a layer, a tag change and a file access

    /// Gives the texts of a layer that the stack does not have.
    ///
    /// - Parameter layer: The layer.
    /// - Returns: The texts.
    static func layerUnavailable(_ layer: AgentWriteLayer) -> TwoPartText {
        TwoPartText(
            message: "The \(layer.rawValue) layer isn’t available here.",
            correction: "The '\(layer.rawValue)' layer is not available here. Use a different layer.")
    }

    /// Gives the texts of a tag change that the shared edit refuses.
    ///
    /// - Parameter error: The refusal of `CatalogTags.edit(add:remove:)`.
    /// - Returns: The texts. The correction is the message of the refusal.
    static func invalidTags(_ error: TagEditError) -> TwoPartText {
        TwoPartText(message: tagMessage(of: error), correction: error.message)
    }

    /// Gives the person text of a tag change that the shared edit refuses.
    ///
    /// - Parameter error: The refusal of `CatalogTags.edit(add:remove:)`.
    /// - Returns: The text.
    static func tagMessage(of error: TagEditError) -> String {
        switch error {
        case .inBothLists(let tag): "The tag “\(tag)” can’t be both added and removed."
        case .empty: "A tag can’t be empty."
        }
    }

    /// Gives the texts of a failed shared write.
    ///
    /// - Parameter reason: The message of the shared write.
    /// - Returns: The texts.
    static func fileFailed(reason: String) -> TwoPartText {
        TwoPartText(message: "The change couldn’t be saved.", correction: reason)
    }

    /// Gives the texts of a failed coordination of a file.
    ///
    /// - Parameter reason: The description of the error of the coordinator.
    /// - Returns: The texts.
    static func coordinationFailed(reason: String) -> TwoPartText {
        TwoPartText(
            message: "The file couldn’t be opened. Try again.",
            correction: "The coordinated access to the file failed: \(reason). Try again.")
    }

    /// Gives the texts of a failed write of a file.
    ///
    /// - Parameter reason: The description of the error of the file system.
    /// - Returns: The texts.
    static func writeFailed(reason: String) -> TwoPartText {
        TwoPartText(
            message: "The change couldn’t be saved.",
            correction: "The change to the file failed: \(reason). Make sure that the folder is writable, then try "
                + "again.")
    }
}
