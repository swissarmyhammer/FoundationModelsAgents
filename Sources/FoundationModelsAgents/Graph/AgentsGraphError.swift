import FoundationModelsExtras

/// A call that the `agents` GraphQL endpoint refuses (AG-8).
///
/// The endpoint gives each case in the `errors` list of a response, with its
/// ``code`` in `extensions.code`, its ``message`` for a person, and its
/// ``correction`` for a model in `extensions.correction`. An id that no agent
/// has is not an error: `agent(id:)` gives `null`.
public enum AgentsGraphError: CodedError, Equatable, CaseIterable {
    /// `CATALOG_NOT_LOADED`: the host did not load the registry yet, thus the
    /// registry read no file. An empty list would tell that the folder has no
    /// agent, which is not known yet.
    case catalogNotLoaded

    /// `RUNNER_NOT_AVAILABLE`: no ``AgentRunner`` over the registry can do
    /// the work of `startAgent`, `sendAgent` or `cancelAgent`. The host made
    /// no runner, or it stopped each runner (``AgentRunner/stop()``).
    case runnerNotAvailable

    /// Each code that the endpoint gives of its own: the code of each case,
    /// in the order of the cases (`CATALOG_NOT_LOADED` and
    /// `RUNNER_NOT_AVAILABLE`), then the codes of the agent mutations:
    /// `AGENT_EXISTS`, `AGENT_READ_ONLY` and `INVALID_AGENT`, then the codes
    /// of the search: `INVALID_QUERY` and `INVALID_CURSOR`. The codes of the toolkit
    /// are not in the list. The endpoint gives no warning code. This
    /// is the one list of the codes of the endpoint, for the code check of
    /// the conventions (EXTRAS-9 rule 8, EXTRAS-11).
    public static var codes: [String] {
        allCases.map(\.code) + AgentsGraphWriteError.codes + AgentSearchRefusal.codes
    }

    /// The code of the error, for example `CATALOG_NOT_LOADED`.
    public var code: String {
        switch self {
        case .catalogNotLoaded: "CATALOG_NOT_LOADED"
        case .runnerNotAvailable: "RUNNER_NOT_AVAILABLE"
        }
    }

    /// The text for a person, in Apple's style: what is wrong.
    public var message: String {
        switch self {
        case .catalogNotLoaded: "Agents aren’t loaded yet."
        case .runnerNotAvailable: AgentsToolText.stopped.message
        }
    }

    /// The text for a model: what is wrong, and how to correct the call.
    public var correction: String? {
        switch self {
        case .catalogNotLoaded:
            "The agent catalog of the session folder is not loaded yet. Send the query again after the host "
                + "loads the agent registry."
        case .runnerNotAvailable:
            "No agent runner is available: the host made no runner, or it stopped the runner. Send the call again "
                + "after the host makes a runner."
        }
    }
}
