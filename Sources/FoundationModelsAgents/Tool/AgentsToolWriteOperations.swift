import Foundation
import FoundationModels
import FoundationModelsExtras
import Operations

/// Makes a new agent (`add agent`, AG-9).
///
/// The call gives the full text of the `AGENT.md` in `content`, or its
/// separate fields. The write goes to
/// ``AgentWriter/add(id:content:fields:layer:)``, the writer
/// of the `addAgent` mutation, then the registry reloads. Thus `start agent`
/// of the new id starts it in the same session. No gate stands in front of
/// the write (D78, D87).
@Generable
@Operation(
    verb: "add", noun: "agent",
    description: "Make a new agent: write its AGENT.md in the user or the project layer. Give its id, and its description and body, or the full text of its AGENT.md as content.",
    mount: ToolMount(mode: .runToCompletion), exposure: .graphQL)
struct AddAgent {
    /// The id of the new agent: the name of its folder. The other names are
    /// the aliases of the `id` of ``AgentsAliases/agent``.
    @Guide(description: AgentsToolGuides.id)
    var id: String

    /// The display name, or `nil` for the id.
    @Guide(description: AgentsToolGuides.name)
    var name: String?

    /// The description, or `nil` for a call with `content`.
    @Guide(description: "Optional. When to use the agent. An add agent call with no content must have it.")
    var description: String?

    /// The `model` key, or `nil` for no key.
    @Guide(description: "Optional. The model key of the agent.")
    var model: String?

    /// The `color` key, or `nil` for no key.
    @Guide(description: "Optional. The color key of the agent.")
    var color: String?

    /// The `background` key, or `nil` for no key.
    @Guide(description: "Optional. The background key of the agent.")
    var background: Bool?

    /// The `enabled` key, or `nil` for no key: the agent is then on. The guide
    /// text is the same in `add agent` and `edit agent`, because the fused
    /// schema has one `enabled` field.
    @Guide(description: AgentsToolGuides.enabled)
    var enabled: Bool?

    /// The Markdown body, or `nil` for an empty body.
    @Guide(description: "Optional. The Markdown body of the AGENT.md: the instructions of the agent.")
    var body: String?

    /// The full text of the `AGENT.md`, or `nil` for the separate fields. The guide
    /// text is the same in the two operations, because the fused schema has
    /// one `content` field.
    @Guide(description: AgentsToolGuides.content)
    var content: String?

    /// The layer to write, `user` or `project`, or `nil` for `user`. The
    /// guide text is the same in each write operation, because the fused schema has one `layer` field.
    @Guide(description: AgentsToolGuides.layer)
    var layer: String?
}

extension AddAgent {
    /// The separate fields of the call.
    private var fields: AgentFileFields {
        AgentFileFields(
            name: name, description: description, model: model, color: color, background: background,
            enabled: enabled, body: body)
    }

    /// Writes the new agent, reloads the registry, and reports the result.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The file that the add wrote and its layer, then the
    ///   diagnostics of the new catalog for the id. A corrective for a bad layer, or with the
    ///   `toolAnswer` of ``AgentWriterError``.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        try await AgentsToolWrite(id: id, layerName: layer, addsAgent: true, sentence: .added, reportsDiagnostics: true).run(
            in: context
        ) { writer, layer throws(AgentWriterError) in
            try writer.add(id: id, content: content, fields: fields, layer: layer)
        }
    }
}

/// Changes an agent (`edit agent`, AG-9).
///
/// The call gives the separate fields to change in the `AGENT.md`, or the
/// full text of one file in `content`: `AGENT.md`, or the file of `path`. The
/// write goes to
/// ``AgentWriter/edit(id:content:path:fields:layer:)``, the
/// writer of the `updateAgent` mutation, then the registry reloads. No gate
/// stands in front of the write (D78, D87).
@Generable
@Operation(
    verb: "edit", noun: "agent",
    description: "Change the given fields of an agent, or replace the full text of one file of its folder with content. An AGENT.md with no frontmatter gets the fences and the keys, and its text stays as the body.",
    mount: ToolMount(mode: .runToCompletion), exposure: .graphQL)
struct EditAgent {
    /// The id of the agent. The other names are the aliases of the `id` of
    /// ``AgentsAliases/agent``.
    @Guide(description: AgentsToolGuides.id)
    var id: String

    /// The display name, or `nil` for no change.
    @Guide(description: AgentsToolGuides.name)
    var name: String?

    /// The description, or `nil` for no change.
    @Guide(description: "Optional. When to use the agent. An add agent call with no content must have it.")
    var description: String?

    /// The `model` key, or `nil` for no change.
    @Guide(description: "Optional. The model key of the agent.")
    var model: String?

    /// The `color` key, or `nil` for no change.
    @Guide(description: "Optional. The color key of the agent.")
    var color: String?

    /// The `background` key, or `nil` for no change.
    @Guide(description: "Optional. The background key of the agent.")
    var background: Bool?

    /// The `enabled` key, or `nil` for no change: `false` turns the agent
    /// off, as `disable agent` does, and `true` turns it on, as
    /// `enable agent` does (D251).
    @Guide(description: AgentsToolGuides.enabled)
    var enabled: Bool?

    /// The Markdown body, or `nil` for no change.
    @Guide(description: "Optional. The Markdown body of the AGENT.md: the instructions of the agent.")
    var body: String?

    /// The full text of the file, or `nil` for the separate fields. The guide
    /// text is the same in the two operations, because the fused schema has
    /// one `content` field.
    @Guide(description: AgentsToolGuides.content)
    var content: String?

    /// The path of the file that `content` replaces, relative to the agent
    /// folder, or `nil` for `AGENT.md`.
    @Guide(description: "Optional, only with content. The path of the file, relative to the agent folder. Leave it out for AGENT.md.")
    var path: String?

    /// The layer to write, `user` or `project`, or `nil` for the writable
    /// layer of the highest precedence that holds the agent. The guide text is
    /// the same in each write operation, because the fused schema has one `layer` field.
    @Guide(description: AgentsToolGuides.layer)
    var layer: String?
}

extension EditAgent {
    /// The separate fields of the call.
    private var fields: AgentFileFields {
        AgentFileFields(
            name: name, description: description, model: model, color: color, background: background,
            enabled: enabled, body: body)
    }

    /// Writes the change, reloads the registry, and reports the result.
    ///
    /// - Parameter context: The shared context of the tool.
    /// - Returns: The file that the edit wrote and its layer. For an edit of
    ///   `AGENT.md`, then the diagnostics of the new catalog for the id.
    ///   When the catalog content of the id did not change,
    ///   a sentence that says so. The same for a call with no `content` and
    ///   no field, which writes no file. A corrective for a bad layer, or with
    ///   the `toolAnswer` of ``AgentWriterError``.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func execute(in context: AgentsToolContext) async throws -> AgentsToolAnswer {
        let write = AgentsToolWrite(
            id: id, layerName: layer, addsAgent: false, sentence: .edited,
            reportsDiagnostics: AgentWriter.isAgentDocument(path))
        return try await write.run(
            in: context, nothingToWrite: AgentsToolWriteText.nothingToEdit(id)
        ) { writer, layer throws(AgentWriterError) in
            try writer.edit(
                id: id, content: content, path: path, fields: fields, layer: layer)
        }
    }
}

/// What the `layer` value of an operation of the Trash selects.
enum TrashLayerScope: Equatable {
    /// No value: the Trash of each writable layer.
    case eachWritableLayer

    /// The Trash of one write layer.
    case layer(AgentWriteLayer)

    /// A value that is not a write layer. The value is the refused text.
    case invalid(String)
}

/// The steps that the write operations share: read the layer, write, reload,
/// and give the answer.
struct AgentsToolWrite {
    /// The id of the agent.
    let id: String

    /// The `layer` value of the call, or `nil` for the default layer of the
    /// operation.
    let layerName: String?

    /// Whether the operation makes a new agent. With no `layer`, an add
    /// writes ``AgentWriteLayer/user``, and each other write goes to the layer
    /// of ``AgentWriter/layer(ofChange:in:)``.
    let addsAgent: Bool

    /// The first sentence of a successful write.
    let sentence: AgentsToolWriteText.Sentence

    /// Whether the answer gives the diagnostics of the new catalog for the
    /// id: `true` after a write of `AGENT.md`.
    let reportsDiagnostics: Bool

    /// Gives the error of a refused write. `trash agent` gives the error of
    /// the Trash for a read-only agent (``AgentWriterError/trashRefusal``).
    var refusal: (AgentWriterError) -> AgentWriterError = { $0 }

    /// Reads the layer, runs `write`, reloads the registry, and gives the
    /// answer.
    ///
    /// The answer compares the catalog before the write with the catalog
    /// after the reload, with the rule of the change log of the `agents`
    /// endpoint (``AgentCatalogChanges/change(from:to:)``). Thus the answer
    /// says that the catalog did not change exactly when the reload gives no
    /// change event for the id.
    ///
    /// - Parameters:
    ///   - context: The shared context of the tool.
    ///   - nothingToWrite: The answer when the write changed no file. The
    ///     registry then does not reload. The default is `nil`, for a write
    ///     that always changes a file.
    ///   - readOnlyWrite: The write of an agent that only read-only layers
    ///     hold, with the writer and the catalog before the write, or `nil`
    ///     to refuse such an agent with `readOnly`. A tag change writes the
    ///     facts file of the user layer, thus its answer names the user
    ///     layer. The default is `nil`.
    ///   - write: The write, with the writer of the registry and the layer.
    ///     It gives each file or folder that it changed.
    /// - Returns: The answer, or a corrective for a bad layer or a refused
    ///   write. A refused write changes no file.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    func run(
        in context: AgentsToolContext, nothingToWrite: String? = nil,
        readOnlyWrite: ((AgentWriter, AgentCatalog) throws(AgentWriterError) -> [URL])? = nil,
        _ write: (AgentWriter, AgentWriteLayer) throws(AgentWriterError) -> [URL]
    ) async throws -> AgentsToolAnswer {
        let registry = context.runner.registry
        let writer = AgentWriter(registry: registry)
        let before = registry.catalog()
        let readOnlyChange = layerName == nil && !addsAgent && writer.isReadOnly(id, in: before) ? readOnlyWrite : nil
        let layer: AgentWriteLayer
        let changed: [URL]
        do throws(AgentWriterError) {
            if let layerName {
                guard let named = Self.layer(named: layerName) else {
                    return Self.invalidLayerAnswer(layerName)
                }
                layer = named
            } else if addsAgent || readOnlyChange != nil {
                layer = .user
            } else {
                layer = try writer.layer(ofChange: id, in: before)
            }
            if let readOnlyChange {
                changed = try readOnlyChange(writer, before)
            } else {
                changed = try write(writer, layer)
            }
        } catch {
            return .corrective(refusal(error).toolAnswer)
        }
        return try await answer(changed: changed, layer: layer, before: before, in: context, nothingToWrite)
    }

    /// Reloads the registry after a write, and gives the answer.
    ///
    /// - Parameters:
    ///   - changed: Each file or folder that the write changed.
    ///   - layer: The layer of the write.
    ///   - before: The catalog before the write.
    ///   - context: The shared context of the tool.
    ///   - nothingToWrite: The answer when the write changed no file, or
    ///     `nil` for a write that always changes a file.
    /// - Returns: The answer.
    /// - Throws: The error of ``AgentRegistry/reload()``.
    private func answer(
        changed: [URL], layer: AgentWriteLayer, before: AgentCatalog, in context: AgentsToolContext,
        _ nothingToWrite: String?
    ) async throws -> AgentsToolAnswer {
        let registry = context.runner.registry
        if changed.isEmpty, let nothingToWrite {
            return .success(nothingToWrite)
        }
        try await registry.reload()
        let after = registry.catalog()
        var parts = [sentence.text(id: id, layer: layer, changed: changed)]
        if reportsDiagnostics {
            parts.append(AgentsToolWriteText.catalogReport(of: id, in: after))
        }
        if !Self.changes(id, from: before, to: after) {
            parts.append(AgentsToolWriteText.unchanged(id: id, layer: layer, in: after))
        }
        return .success(AgentsToolWriteText.joined(parts))
    }

    /// Reads the `layer` value of an operation of the Trash that reads each
    /// layer when it has no `layer`.
    ///
    /// - Parameter name: The value, or `nil`.
    /// - Returns: ``TrashLayerScope/eachWritableLayer`` with no value,
    ///   ``TrashLayerScope/layer(_:)`` for a write layer, and
    ///   ``TrashLayerScope/invalid(_:)`` for a value that is not a write layer.
    static func trashLayerScope(named name: String?) -> TrashLayerScope {
        guard let name else {
            return .eachWritableLayer
        }
        guard let layer = layer(named: name) else {
            return .invalid(name)
        }
        return .layer(layer)
    }

    /// Runs one write of the Trash that reads each layer when it has no
    /// `layer`: `restore agent` and `empty trash`. It reads the layer, calls
    /// the writer, and gives the answer of the result.
    ///
    /// - Parameters:
    ///   - name: The `layer` value of the call, or `nil` for each writable
    ///     layer.
    ///   - context: The shared context of the tool.
    ///   - operation: The write, with the writer of the registry and the
    ///     layer, or `nil` for each writable layer.
    ///   - answer: Gives the answer of the result of the write.
    /// - Returns: The answer, or a corrective for a bad layer or with the
    ///   `toolAnswer` of ``AgentWriterError``.
    /// - Throws: The error of `answer`.
    static func runTrashOperation<Value>(
        layer name: String?, in context: AgentsToolContext,
        _ operation: (AgentWriter, AgentWriteLayer?) throws(AgentWriterError) -> Value,
        answer: (Value) async throws -> AgentsToolAnswer
    ) async throws -> AgentsToolAnswer {
        let layer: AgentWriteLayer?
        switch trashLayerScope(named: name) {
        case .eachWritableLayer:
            layer = nil
        case .layer(let named):
            layer = named
        case .invalid(let invalidName):
            return invalidLayerAnswer(invalidName)
        }
        let value: Value
        do {
            value = try operation(AgentWriter(registry: context.runner.registry), layer)
        } catch {
            return .corrective(error.toolAnswer)
        }
        return try await answer(value)
    }

    /// Reads a `layer` value in any case and style, as each tool of the
    /// catalog contract does.
    ///
    /// - Parameter name: The value, for example `user` or `PROJECT`.
    ///   `everywhere` is the user layer.
    /// - Returns: The layer, or `nil` when the value is not a write layer.
    static func layer(named name: String) -> AgentWriteLayer? {
        CatalogLayer.Name(toolValue: name, among: AgentWriteLayer.allCases.map(\.catalogName))
            .flatMap(AgentWriteLayer.init)
    }

    /// Gives the corrective of a `layer` value that is not a write layer
    /// (``layer(named:)`` gives `nil` for it).
    ///
    /// - Parameter name: The value.
    /// - Returns: The `toolAnswer` of ``AgentWriterError/invalidLayer(_:)``.
    static func invalidLayerAnswer(_ name: String) -> AgentsToolAnswer {
        .corrective(AgentWriterError.invalidLayer(name).toolAnswer)
    }

    /// Tells whether the catalog content of `id` changed between two
    /// catalogs.
    ///
    /// - Parameters:
    ///   - id: The id of the agent.
    ///   - previous: The catalog before the write.
    ///   - next: The catalog after the reload.
    /// - Returns: `true` when the change of the two catalogs adds, changes or
    ///   removes `id`.
    private static func changes(_ id: String, from previous: AgentCatalog, to next: AgentCatalog) -> Bool {
        guard let change = AgentCatalogChanges.change(from: previous, to: next) else {
            return false
        }
        return (change.added + change.changed + change.removed).contains(id)
    }
}
