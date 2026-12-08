import ULID

extension AgentRunner {
    /// Gives the context of the `agents` endpoint, which has no tool context,
    /// for one session: the context that starts, finds and sends to a run of
    /// the run fields. The context can run each agent.
    ///
    /// - Parameter session: The session that makes the call, or `nil` for the
    ///   host.
    /// - Returns: The context: the open run `session` is its parent, thus the
    ///   depth, the folder and the own agent of that run apply.
    func endpointContext(ofSession session: ULID?) -> AgentsToolContext {
        AgentsToolContext(
            runner: self, allowedNames: nil, parent: session.flatMap { openRuns[$0]?.parentRun },
            callerLink: nil, grant: .full)
    }
}
