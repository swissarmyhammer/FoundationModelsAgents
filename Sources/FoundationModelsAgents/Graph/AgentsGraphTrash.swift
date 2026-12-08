import Foundation
import FoundationModelsExtras
import Graphiti

// The Trash of the `agents` endpoint (decision of the user, 2026-12-07), in
// the shapes of the column `trash` of the catalog contract (Extras
// docs/SHARED-SURFACES.md): the mutations `trashAgent`, `restoreAgent` and
// `emptyTrash`, each with one `input`, the item fields `trashID`, `trashedAt`
// and `uncovered`, and the Trash in `agents(filter: "is:trashed")`. Each write
// goes to `AgentWriter`, the writer of the `trash agent`, `restore agent` and
// `empty trash` operations of the `agents` tool. `removeAgent` and
// `deleteAgent` are aliases of `trashAgent` in the table of the noun.

// MARK: - Inputs and payloads

/// The one optional `input` argument of a mutation whose fields are each
/// optional: `emptyTrash`.
struct AgentsGraphOptionalInputArguments<Input: Decodable & Sendable>: Decodable, Sendable {
    /// The `input` object of the mutation, or `nil`.
    let input: Input?
}

/// The `input` object of `trashAgent`.
struct TrashAgentInput: Codable, Sendable {
    /// The id of the agent to move to the Trash.
    let id: ToolkitID

    /// The name of the layer to move it from, or `nil` for the writable layer
    /// of the highest precedence that holds the agent.
    let layer: String?
}

/// The `input` object of `restoreAgent`.
struct RestoreAgentInput: Codable, Sendable {
    /// The id of the agent to put back.
    let id: ToolkitID

    /// The trash id of one copy, or `nil` for the newest copy.
    let trashID: ToolkitID?

    /// The name of the layer whose Trash to read, or `nil` for each writable
    /// layer.
    let layer: String?
}

/// The `input` object of `emptyTrash`.
struct EmptyTrashInput: Codable, Sendable {
    /// The copies to delete, or `nil` for each copy. The id of an agent
    /// selects each copy of it, and a trash id one copy.
    let ids: [ToolkitID]?

    /// The name of the layer whose Trash to empty, or `nil` for each writable
    /// layer.
    let layer: String?
}

/// The `EmptyTrashPayload` object: what `emptyTrash` deleted for good.
struct EmptyTrashPayload: Sendable {
    /// The count of the deleted folders of the Trash: the copies and the
    /// folders that were not a readable entry.
    let count: Int

    /// The id of the agent of each deleted copy, newest first. An id with two
    /// copies is in the list two times.
    let ids: [ToolkitID]
}

// MARK: - Resolvers

extension AgentsGraphResolver {
    /// Resolves `Mutation.trashAgent`: moves the folders of an agent in one
    /// layer to the Trash of that layer.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The agent and the layer.
    /// - Returns: The copy in the Trash, with the copy of a lower layer that
    ///   applies now in `uncovered`.
    /// - Throws: `NOT_FOUND` when no layer, or not the given layer, holds the
    ///   id; `AGENT_READ_ONLY` with the corrective of the Trash when only
    ///   read-only layers hold it, or for a read-only layer; `INVALID_AGENT`
    ///   for an unknown layer or a refused move; or the error of the reload.
    func trashAgent(
        context: AgentsGraphContext, arguments: AgentsGraphInputArguments<TrashAgentInput>
    ) async throws -> AgentsGraphAgent {
        let registry = try writableRegistry(for: context)
        let input = arguments.input
        let id = input.id.text
        let writer = AgentWriter(registry: registry)
        let requested = try input.layer.map(Self.layerName(of:))
        let layer: AgentWriteLayer
        do {
            layer = try writableLayer(of: writer, holding: id, requested: requested, in: registry)
        } catch AgentsGraphWriteError.agentReadOnly(let readOnlyID) {
            throw AgentsGraphWriteError.trashReadOnly(id: readOnlyID)
        }
        let copies = try Self.performing { () throws(AgentWriterError) in
            try writer.trash(id: id, layer: layer, at: Date())
        }
        try await registry.reload()
        let catalog = registry.catalog()
        let uncovered = writer.uncovered(id, below: layer, in: catalog).map { AgentsGraphAgent($0, in: catalog) }
        guard let copy = copies.last else {
            throw GraphQLToolkitError.notFound(kind: Self.notFoundKind, id: id)
        }
        return AgentsGraphAgent(trashed: copy, uncovered: uncovered)
    }

    /// Resolves `Mutation.restoreAgent`: puts a copy of an agent from the
    /// Trash back in its layer.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The agent, the trash id and the layer.
    /// - Returns: The agent that the catalog gives for the id after the
    ///   restore.
    /// - Throws: `NOT_FOUND` when the Trash holds no copy that fits;
    ///   `AGENT_EXISTS` when the layer of the copy holds the id live;
    ///   `AGENT_READ_ONLY` for a read-only layer; `INVALID_AGENT` for an
    ///   unknown layer or a restored agent that does not load; or the error of
    ///   the reload.
    func restoreAgent(
        context: AgentsGraphContext, arguments: AgentsGraphInputArguments<RestoreAgentInput>
    ) async throws -> AgentsGraphAgent {
        let registry = try writableRegistry(for: context)
        let input = arguments.input
        let id = input.id.text
        let layer = try Self.writeLayer(ofText: input.layer)
        _ = try Self.performing { () throws(AgentWriterError) in
            try AgentWriter(registry: registry).restore(id: id, trashID: input.trashID?.text, layer: layer)
        }
        guard let agent = try await reloaded(registry, giving: id) else {
            throw AgentsGraphWriteError.invalidAgent(
                message: "The agent \"\(id)\" is back in its layer, but it does not load. Read diagnostics to see why.")
        }
        return agent
    }

    /// Resolves `Mutation.emptyTrash`: deletes agent copies in the Trash for
    /// good. It is the only mutation that deletes an agent. The catalog does
    /// not change, thus the registry does not reload.
    ///
    /// - Parameters:
    ///   - context: The context of the call.
    ///   - arguments: The ids and the layer, each one optional. No input
    ///     deletes each copy of each writable layer.
    /// - Returns: The count and the ids of the deleted copies.
    /// - Throws: `NOT_FOUND` when the ids select no copy; `AGENT_READ_ONLY`
    ///   for a read-only layer; `INVALID_AGENT` for an unknown layer or an
    ///   empty list of ids.
    func emptyTrash(
        context: AgentsGraphContext, arguments: AgentsGraphOptionalInputArguments<EmptyTrashInput>
    ) async throws -> EmptyTrashPayload {
        let registry = try writableRegistry(for: context)
        let layer = try Self.writeLayer(ofText: arguments.input?.layer)
        let ids = arguments.input?.ids?.map(\.text)
        let result = try Self.performing { () throws(AgentWriterError) in
            try AgentWriter(registry: registry).emptyTrash(ids: ids, layer: layer)
        }
        return EmptyTrashPayload(count: result.count, ids: result.deleted.map { ToolkitID($0.id) })
    }

    /// The object of an entry of a page of `Query.agents`: a live agent of
    /// the catalog, or a copy in the Trash with the live agent that it
    /// uncovered.
    ///
    /// - Parameters:
    ///   - entry: The entry.
    ///   - catalog: The catalog of the call.
    ///   - writer: The writer of the registry, or `nil` for an endpoint with
    ///     no registry, which has no Trash.
    /// - Returns: The object.
    static func agent(of entry: AgentSearchEntry, in catalog: AgentCatalog, writer: AgentWriter?) -> AgentsGraphAgent {
        guard let copy = entry.trashed else {
            return AgentsGraphAgent(entry.definition, in: catalog)
        }
        let uncovered = writer?.uncovered(copy.id, below: copy.layer, in: catalog)
        return AgentsGraphAgent(trashed: copy, uncovered: uncovered.map { AgentsGraphAgent($0, in: catalog) })
    }

    /// The entries of the agent copies in the Trash of the registry of the
    /// endpoint, for `Query.agents`.
    ///
    /// - Returns: The entries, or none for an endpoint with no registry.
    /// - Throws: `INTERNAL` when a Trash folder cannot be read.
    func trashEntries() throws -> [AgentSearchEntry] {
        guard let registry = registryReference.registry else {
            return []
        }
        return try Self.performing { () throws(AgentWriterError) in try AgentWriter(registry: registry).trashEntries() }
    }

    /// The write layer that an optional `layer` text of an input of the Trash
    /// names, in any case.
    ///
    /// - Parameter text: The `layer` text of the input, or `nil`.
    /// - Returns: The write layer, or `nil` with no text: each writable layer.
    /// - Throws: `INVALID_AGENT` for a text that names no layer of the agents;
    ///   `AGENT_READ_ONLY` for a read-only layer.
    private static func writeLayer(ofText text: String?) throws -> AgentWriteLayer? {
        try text.map { try writeLayer(named: try layerName(of: $0)) }
    }

    /// The layer that a `layer` text of an input of the Trash names, in any
    /// case.
    ///
    /// - Parameter text: The `layer` text of the input.
    /// - Returns: The layer.
    /// - Throws: `INVALID_AGENT` for a text that names no layer of the agents.
    private static func layerName(of text: String) throws -> CatalogLayer.Name {
        guard let name = CatalogLayer.Name(toolValue: text, among: CatalogLayer.Name.ofAgents) else {
            let names = CatalogLayer.Name.ofAgents.map(\.rawValue).joined(separator: ", ")
            throw AgentsGraphWriteError.invalidAgent(message: "The layer \"\(text)\" is not valid. Give one of \(names).")
        }
        return name
    }
}

// MARK: - The schema

extension AgentsGraphAPI {
    /// The text of the description of the `layer` field of an input of the
    /// Trash that reads each layer when it has no layer.
    private static let trashLayerDescription =
        "The layer whose Trash to read, USER or PROJECT. Omit it for each writable layer."

    /// The `EmptyTrashPayload` type.
    ///
    /// - Returns: The type.
    static func emptyTrashPayloadType() -> SchemaType {
        Type(EmptyTrashPayload.self) {
            Field("count", at: \.count)
                .description("The count of the deleted folders of the Trash, also the ones that were not readable.")
            Field("ids", at: \.ids).description("The id of the agent of each deleted copy, newest first.")
        }
        .description("What emptyTrash deleted for good.")
    }

    /// The `TrashAgentInput` input.
    ///
    /// - Returns: The input.
    static func trashInput() -> SchemaType {
        Input(TrashAgentInput.self) {
            InputField("id", at: \.id).description("The id of the agent to move to the Trash.")
            InputField("layer", at: \.layer)
                .description(
                    "The layer, USER or PROJECT, which must hold the agent. Omit it for the writable layer of the "
                        + "highest precedence that holds the agent.")
        }
        .description("The fields of trashAgent.")
    }

    /// The `RestoreAgentInput` input.
    ///
    /// - Returns: The input.
    static func restoreInput() -> SchemaType {
        Input(RestoreAgentInput.self) {
            InputField("id", at: \.id).description("The id of the agent to put back.")
            InputField("trashID", at: \.trashID)
                .description("The trash id of one copy in the Trash. Omit it for the newest copy.")
            InputField("layer", at: \.layer).description(trashLayerDescription)
        }
        .description("The fields of restoreAgent.")
    }

    /// The `EmptyTrashInput` input.
    ///
    /// - Returns: The input.
    static func emptyTrashInput() -> SchemaType {
        Input(EmptyTrashInput.self) {
            InputField("ids", at: \.ids)
                .description(
                    "The agents to delete: the id of an agent deletes each of its copies in the Trash, and a "
                        + "trash id one copy. Omit them to delete each agent in the Trash.")
            InputField("layer", at: \.layer)
                .description("The layer whose Trash to empty, USER or PROJECT. Omit it for each writable layer.")
        }
        .description("The fields of emptyTrash.")
    }

    /// The `Mutation.trashAgent` field.
    ///
    /// - Returns: The field.
    static func trashAgentField() -> QueryField {
        Field("trashAgent", at: AgentsGraphResolver.trashAgent) {
            Argument("input", at: \.input).description("The agent to move to the Trash.")
        }
        .description(
            "Moves an agent and all its files to the Trash of its layer, and gives the copy in the Trash, with the "
                + "copy of a lower layer that applies now in uncovered. Gives NOT_FOUND, AGENT_READ_ONLY, "
                + "INVALID_AGENT or EXTERNAL_CLIENT_READ_ONLY for an agent that cannot go to the Trash.")
    }

    /// The `Mutation.restoreAgent` field.
    ///
    /// - Returns: The field.
    static func restoreAgentField() -> QueryField {
        Field("restoreAgent", at: AgentsGraphResolver.restoreAgent) {
            Argument("input", at: \.input).description("The agent to put back.")
        }
        .description(
            "Puts an agent from the Trash back in its layer, and gives the agent that wins for the id. Gives "
                + "NOT_FOUND for a copy that the Trash does not hold, AGENT_EXISTS when the layer of the copy holds "
                + "the id, or AGENT_READ_ONLY, INVALID_AGENT or EXTERNAL_CLIENT_READ_ONLY.")
    }

    /// The `Mutation.emptyTrash` field.
    ///
    /// - Returns: The field.
    static func emptyTrashField() -> QueryField {
        Field("emptyTrash", at: AgentsGraphResolver.emptyTrash) {
            Argument("input", at: \.input).description("The agents in the Trash to delete. Omit it to delete each one.")
        }
        .description(
            "Deletes agents in the Trash for good, with no way to restore them. Gives NOT_FOUND when the ids select "
                + "no copy, or AGENT_READ_ONLY, INVALID_AGENT or EXTERNAL_CLIENT_READ_ONLY.")
    }
}
