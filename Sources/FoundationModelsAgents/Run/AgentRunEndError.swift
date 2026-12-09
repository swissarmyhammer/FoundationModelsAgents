import FoundationModelsExtras

/// Why the end of a run is not on disk, although the run ended and its caller has its result.
///
/// The error is one two-part error (Extras `docs/SHARED-SURFACES.md`, "The two-part error"). A
/// restored run that ends gives its result to its caller also when the mark of its end fails
/// (`AgentRun.conclude`). Then its `toolAnswer` comes after the text of the result, thus the
/// caller gets the end and the reason. The session of the run stays unended on disk, thus a later
/// restore finds the run.
enum AgentRunEndError: CodedError, Equatable {
    /// The mark of the end of the session failed, for example because the disk is full.
    /// `reason` is the description of the error of the mark.
    case notSaved(reason: String)

    /// The code of the error: `INTERNAL`, because the failure is in the storage of the host
    /// and not in the input of the caller.
    var code: String {
        switch self {
        case .notSaved: ToolkitCode.internalFailure
        }
    }

    /// The text for a person, in Apple's style: what is wrong. It names no operation, tool, field
    /// or argument.
    var message: String {
        texts.message
    }

    /// The text for a model: what is wrong, and what occurs next.
    var correction: String? {
        texts.correction
    }

    /// The two texts of the error. Each case has an arm of its own, thus a new case does not
    /// compile until it has its texts.
    private var texts: TwoPartText {
        switch self {
        case .notSaved(let reason):
            TwoPartText(
                message: "The end of this run couldn’t be saved.",
                correction: "The run ended, and the text before this error is its result, but the record of its "
                    + "end was not saved: \(reason). Use this result, and do not start the run again. At the next "
                    + "start, the host finds the run again: it marks the run ended when this result is in your "
                    + "transcript, else it restores the run.")
        }
    }
}
