import Foundation

/// The note that the tool adds to its answer for each key of a call that the operation does not have.
///
/// Decision of the user (2026-12-07, Extras 1768128, `IgnoredKeysNote` of the `Operations` package): an
/// operation runs with the parameters that it knows, and its answer names each key that it ignored. A text answer
/// gets the sentence on a new line. The type of Extras is internal, so the tests build the same text here. Each
/// answer of the `agents` tool that a test compares whole is a text.
enum IgnoredKeys {
    /// The sentence that names the ignored keys.
    ///
    /// - Parameters:
    ///   - keys: The ignored keys, sorted.
    ///   - parameters: The parameters of the operation, in their declared order.
    /// - Returns: For example `ignored: name (this operation has no such parameter; it has: id)`.
    static func sentence(_ keys: [String], has parameters: [String]) -> String {
        let noun = keys.count == 1 ? "parameter" : "parameters"
        let has = parameters.isEmpty ? "none" : parameters.joined(separator: ", ")
        return "ignored: \(keys.joined(separator: ", ")) (this operation has no such \(noun); it has: \(has))"
    }

    /// A text answer with the note of the ignored keys on a new line.
    ///
    /// - Parameters:
    ///   - answer: The text answer with no ignored key.
    ///   - keys: The ignored keys, sorted.
    ///   - parameters: The parameters of the operation, in their declared order.
    /// - Returns: The answer of the same call with the ignored keys.
    static func text(_ answer: String, ignoring keys: [String], has parameters: [String]) -> String {
        answer + "\n" + sentence(keys, has: parameters)
    }
}
