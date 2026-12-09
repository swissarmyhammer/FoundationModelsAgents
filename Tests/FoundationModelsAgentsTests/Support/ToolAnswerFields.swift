import Foundation

/// Reads the fields of the answer of a tool for an error: the shared render
/// `{"code", "message", "correction"}` of Extras (`CodedError.toolAnswer`).
enum ToolAnswerFields {
    /// Gives the `code` of the answer of a tool.
    ///
    /// - Parameter answer: The answer of the tool.
    /// - Returns: The code, or `nil` when the answer is not a JSON object
    ///   with a text `code`, for example a plain text.
    static func code(of answer: String) -> String? {
        let object = try? JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any]
        return object?["code"] as? String
    }
}
