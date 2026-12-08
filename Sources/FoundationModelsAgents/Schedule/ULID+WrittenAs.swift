import Foundation
import ULID

extension ULID {
    /// Reads an id that a model or a client wrote.
    ///
    /// - Parameter text: The text. White space at the start or the end, and
    ///   the case of the letters, do not matter.
    init?(writtenAs text: String) {
        self.init(ulidString: text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
    }
}
