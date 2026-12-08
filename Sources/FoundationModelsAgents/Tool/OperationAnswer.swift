import Foundation

/// The answer of an operation of the `agents` tool and of the `schedules`
/// tool, as the model reads it.
enum OperationAnswer {
    /// Gives the plain text of an answer of `OperationTool`.
    ///
    /// Each operation gives plain text, and `OperationTool` encodes it as a
    /// JSON string. A corrective of the resolver is plain text already.
    ///
    /// - Parameter answer: The answer of `OperationTool`.
    /// - Returns: The decoded text, or `answer` when it is not a JSON string.
    static func plainText(of answer: String) -> String {
        (try? JSONDecoder().decode(String.self, from: Data(answer.utf8))) ?? answer
    }
}
