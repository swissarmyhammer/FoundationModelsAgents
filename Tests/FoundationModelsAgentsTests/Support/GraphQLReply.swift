import Foundation
import FoundationModelsExtras
import Testing

/// One GraphQL response that a test reads.
struct GraphQLReply {
    /// The JSON text of the response.
    let text: String

    /// The `data` object, or `nil` when the response has none.
    let data: [String: Any]?

    /// The `extensions.code` of each error, in order: one entry for each
    /// error, thus the codes stay in line with ``corrections``. An error
    /// with no code gives `nil`.
    let codes: [String?]

    /// The `extensions.correction` of each error, in order: the text for a
    /// model, or `nil` for an error with no correction.
    let corrections: [String?]

    /// The `message` of each warning in `extensions.warnings`, in order.
    let warnings: [String]

    /// Reads a response.
    ///
    /// - Parameter text: The JSON text.
    /// - Throws: A failed requirement when the text is not a JSON object.
    init(_ text: String) throws {
        self.text = text
        let object = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        data = object["data"] as? [String: Any]
        let errors = object["errors"] as? [[String: Any]] ?? []
        codes = Self.extensionString("code", of: errors)
        corrections = Self.extensionString("correction", of: errors)
        let extensions = object["extensions"] as? [String: Any]
        let warningList = extensions?["warnings"] as? [[String: Any]] ?? []
        warnings = warningList.compactMap { warning in warning["message"] as? String }
    }

    /// The code of a document that names a field, an argument or an `input`
    /// field that the schema does not have: `GRAPHQL_VALIDATION_FAILED`.
    static let validationFailedCode = GraphQLToolkitError.unknownName(correction: "").code

    /// Tells if the response refuses a wrong name: the endpoint rewrites no
    /// name, thus the document fails validation, and the correction offers
    /// the real name in its "Did you mean" sentence, in quotes.
    ///
    /// - Parameter realName: The real name that the correction must offer.
    /// - Returns: `true` when an error has ``validationFailedCode`` and a
    ///   correction that offers `realName`, and the response has no data.
    func refusesWrongName(offering realName: String) -> Bool {
        data == nil && codes.contains(Self.validationFailedCode)
            && corrections.contains { correction in correction?.contains("Did you mean") == true
                && correction?.contains("\"\(realName)\"") == true }
    }

    /// Reads one text key of the `extensions` of each error.
    ///
    /// - Parameters:
    ///   - key: The key, for example `code`.
    ///   - errors: The errors of the response.
    /// - Returns: One entry for each error, in order: the text, or `nil`
    ///   for an error with no such text.
    private static func extensionString(_ key: String, of errors: [[String: Any]]) -> [String?] {
        errors.map { error in (error["extensions"] as? [String: Any])?[key] as? String }
    }

    /// The object of one field of `data`.
    ///
    /// - Parameter name: The response key of the field.
    /// - Returns: The object.
    /// - Throws: A failed requirement when the field is not an object.
    func object(_ name: String) throws -> [String: Any] {
        try #require(data?[name] as? [String: Any], "no object \(name) in \(text)")
    }

    /// The list of objects of one field of `data`.
    ///
    /// - Parameter name: The response key of the field.
    /// - Returns: The objects, in the order of the response.
    /// - Throws: A failed requirement when the field is not a list of
    ///   objects.
    func objects(_ name: String) throws -> [[String: Any]] {
        try #require(data?[name] as? [[String: Any]], "no list \(name) in \(text)")
    }

    /// The items of one page field of `data`: a `<Noun>Page` with `items`
    /// and `nextCursor`.
    ///
    /// - Parameter name: The response key of the page field.
    /// - Returns: The objects of `items`, in the order of the response.
    /// - Throws: A failed requirement when the field is not a page.
    func pageItems(_ name: String) throws -> [[String: Any]] {
        try #require((data?[name] as? [String: Any])?["items"] as? [[String: Any]], "no page \(name) in \(text)")
    }

    /// Tells whether one field of `data` is JSON `null`.
    ///
    /// - Parameter name: The response key of the field.
    /// - Returns: `true` when `data` has the key and its value is `null`.
    func isNull(_ name: String) -> Bool {
        data?[name] is NSNull
    }
}

extension GraphQLViewer {
    /// The person of a test: a call from a device of the user.
    ///
    /// The gate of each endpoint refuses a mutation of a call with no viewer
    /// and no `ToolContext` (`UNKNOWN_CALLER`). Thus a test that calls an
    /// endpoint directly calls as this person, or runs in a `ToolContext` to
    /// call as a model.
    static let testPerson = GraphQLViewer(clientId: "test-person")
}
