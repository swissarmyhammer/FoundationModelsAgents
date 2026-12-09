import Foundation

/// One answer of a tool for an error: the shared render
/// `{"code", "message", "correction"}` of a `CodedError` of Extras
/// (`toolAnswer`), as a test reads it.
struct ToolErrorAnswer: Equatable {
    /// The code of the error, for example `INVALID_AGENT`.
    let code: String

    /// The text for a person.
    let message: String

    /// The text for a model, or `nil` for an error with no correction.
    let correction: String?

    /// Reads an answer of a tool. The JSON object is on the first line: the
    /// note of the keys that the operation ignored can follow it on lines of
    /// its own.
    ///
    /// - Parameter answer: The answer.
    /// - Returns: `nil` when the first line is not the JSON object of an
    ///   error.
    init?(_ answer: String) {
        let line = answer.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
        guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
            let code = object["code"] as? String, let message = object["message"] as? String
        else {
            return nil
        }
        self.code = code
        self.message = message
        correction = object["correction"] as? String
    }
}
