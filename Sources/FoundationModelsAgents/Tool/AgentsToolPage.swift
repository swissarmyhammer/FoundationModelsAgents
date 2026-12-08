import FoundationModelsExtras
import FoundationModelsSkills

/// The end of a page of a list or of a search of the `agents` tool and of the
/// `schedules` tool: the cursor of the next page, and how to get that page.
///
/// `list agents`, `list diagnostics` and `search agents`, and the lists and
/// the search of the `schedules` tool, end a page in this one form, thus the
/// model reads one form.
struct AgentsToolPage {
    /// The op of the operation, for example `list agents`.
    let op: String

    /// The sentence that tells that more items follow, for example
    /// `More agents follow.`.
    let moreSentence: String

    /// The parameters that the call of the next page gives again, for
    /// example `query`. None when the next page needs only the cursor.
    var sameParameters: [String] = []

    /// The answer of a page that is empty after a cursor: the items after
    /// the cursor are gone.
    static let noMoreItems = "No more items follow this cursor. Call again with no cursor to get the first page."

    /// Gives the text after a page while more items follow.
    ///
    /// - Parameter cursor: The cursor of the next page.
    /// - Returns: `nextCursor: <cursor>`, then the sentence that tells how to
    ///   get the next page.
    func nextPage(after cursor: String) -> String {
        let separator = sameParameters.count > 1 ? ", and " : " and "
        let same = sameParameters.isEmpty ? "" : "the same \(sameParameters.joined(separator: " and "))\(separator)"
        return "nextCursor: \(cursor)\n\(moreSentence) To get them, call \(op) with \(same)this cursor."
    }

    /// Reads the size and the cursor of a call, and gives the answer of its
    /// page.
    ///
    /// A size below one, or a cursor that is not a cursor of the list, gives
    /// the corrective of the page error (`INVALID_PAGE_SIZE` or
    /// `INVALID_CURSOR`), also when `answer` throws it. A filter that does not
    /// parse gives the corrective of the `SearchQueryError` that `answer`
    /// throws (`INVALID_QUERY`).
    ///
    /// - Parameters:
    ///   - limit: The page size of the call, or `nil` for
    ///     `ListPaging.defaultSize`.
    ///   - cursor: The cursor of the call, or `nil` for the first page. The
    ///     search gives `nil`, because the metadata registry reads its cursor.
    ///   - answer: Gives the answer of the page of a request.
    /// - Returns: The answer, or the corrective of the page error or of the
    ///   filter.
    /// - Throws: The error of `answer` that is not a page error or a filter
    ///   error.
    static func answer(
        limit: Int?, cursor: String?, _ answer: (PageRequest) async throws -> AgentsToolAnswer
    ) async throws -> AgentsToolAnswer {
        do {
            return try await answer(try PageRequest(size: limit, cursor: cursor))
        } catch let error as PageError {
            return .corrective(AgentsToolText.pageRefusal(error))
        } catch let error as SearchQueryError {
            return .corrective(AgentsToolText.refusal(of: error))
        }
    }
}
