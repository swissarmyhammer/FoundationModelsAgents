import FoundationModelsExtras
import Graphiti
import GraphQL

// The schema parts of the runs of the `agents` endpoint: the `AgentRun`
// type, the inputs of the work mutations, the reads `agentRun` and
// `agentRuns`, and the mutations `startAgent`, `sendAgent` and `cancelAgent`.
// The resolvers are in `AgentsGraphRuns.swift`.

extension AgentsGraphAPI {
    // MARK: Types

    /// The `AgentRunState` enum.
    ///
    /// - Returns: The enum.
    static func runStateEnum() -> SchemaType {
        Enum(AgentsGraphRunState.self, as: "AgentRunState") {
            Value(.running).description("The run works.")
            Value(.finished).description("The run finished. Its result is in result.")
            Value(.failed).description("The run failed. The reason is in failure.")
            Value(.cancelled).description("A caller cancelled the run.")
        }
        .description("The state of a run of an agent.")
    }

    /// The `AgentRun` type.
    ///
    /// - Returns: The type.
    static func runType() -> SchemaType {
        Type(AgentsGraphRun.self, as: "AgentRun") {
            Field("id", at: \.id).description("The id of the run. sendAgent and cancelAgent take it.")
            Field("agentId", at: \.agentId).description("The id of the agent of the run.")
            Field("agent", at: \.agent)
                .description("The agent of the run in the catalog, or null when the catalog has no such agent now.")
            Field("caller", at: \.caller)
                .description("The session that started the run, or null for a run that the host or a client of the host started.")
            Field("parentRunId", at: \.parentRunId)
                .description("The run that started this run, or null when no run started it.")
            Field("depth", at: \.depth).description("The depth of the run. A run that the host started has depth 1.")
            Field("state", at: \.state).description("The state of the run.")
            Field("startedAt", at: \.startedAt).description("The time of the start of the run.")
            Field("result", at: \.result).description("The full final text of a finished run, else null.")
            Field("failure", at: \.failure).description("The reason of a failed run, else null.")
            Field("progress", at: \.progress)
                .description("The progress of a run that works: its last tools and its text so far. Null after the end.")
            Field("workingDirectory", at: \.workingDirectory)
                .description("The absolute path of the working folder of the run, or null when its setup failed.")
            Field("report", at: \.report)
                .description("The text of the state of the run, as check agent of the agents tool gives it.")
        }
        .description("One run of an agent: a task that an agent works on, or did work on.")
    }

    /// The `StartAgentInput` input.
    ///
    /// - Returns: The input.
    static func startAgentInput() -> SchemaType {
        Input(StartAgentInput.self) {
            InputField("name", at: \.name).description("The id of the agent to start, as agent(id:) takes it.")
            InputField("prompt", at: \.prompt).description(AgentsToolGuides.prompt)
            InputField("workingDirectory", at: \.workingDirectory)
                .description(
                    "The path of an existing folder for the run. Omit it for the folder of the creator of the run. "
                        + "A relative path starts from that folder.")
        }
        .description("The fields of startAgent: the fields of start agent of the agents tool.")
    }

    /// The `SendAgentInput` input.
    ///
    /// - Returns: The input.
    static func sendAgentInput() -> SchemaType {
        Input(SendAgentInput.self) {
            InputField("id", at: \.id).description("The id of the run that gets the message.")
            InputField("message", at: \.message).description(AgentsToolGuides.message)
        }
        .description("The fields of sendAgent: the fields of send agent of the agents tool.")
    }

    /// The `CancelAgentInput` input.
    ///
    /// - Returns: The input.
    static func cancelAgentInput() -> SchemaType {
        Input(CancelAgentInput.self) {
            InputField("id", at: \.id).description("The id of the run to cancel.")
        }
        .description("The fields of cancelAgent: the fields of cancel agent of the agents tool.")
    }

    // MARK: Query fields

    /// The `Query.agentRun(id:)` field.
    ///
    /// - Returns: The field.
    static func agentRunField() -> QueryField {
        Field("agentRun", at: AgentsGraphResolver.agentRun) {
            Argument("id", at: \.id)
                .description("The id of the run, or the completion token of the start agent call that started it.")
        }
        .description(
            "One run, as check agent with an id gives it, or null for a run that you cannot see. "
                + "The read never waits, and it does not change what check agent tells as unchanged.")
    }

    /// The `Query.agentRuns(first:after:)` field.
    ///
    /// - Returns: The field.
    static func agentRunsField() -> QueryField {
        Field("agentRuns", at: AgentsGraphResolver.agentRuns) {
            Argument(GraphQLPage.firstArgument, at: \.first).defaultValue(ListPaging.defaultSize)
                .description(ListPaging.firstText)
            Argument(GraphQLPage.afterArgument, at: \.after).description(ListPaging.afterText)
        }
        .description(
            "One page of the runs that you can see, oldest first, as check agent with no id gives them. A model "
                + "sees the runs of its session. A client of the host sees each run.")
    }

    // MARK: Mutation fields

    /// The `Mutation.startAgent` field.
    ///
    /// - Returns: The field.
    static func startAgentField() -> QueryField {
        Field("startAgent", at: AgentsGraphResolver.startAgent) {
            Argument("input", at: \.input).description("The agent and its task.")
        }
        .description(
            "Starts an agent on a task, and never waits for the run. Gives the run: a run whose setup failed has "
                + "the state FAILED. Gives NOT_FOUND for an unknown agent, INVALID_AGENT, CATALOG_NOT_LOADED or "
                + "RUNNER_NOT_AVAILABLE.")
    }

    /// The `Mutation.sendAgent` field.
    ///
    /// - Returns: The field.
    static func sendAgentField() -> QueryField {
        Field("sendAgent", at: AgentsGraphResolver.sendAgent) {
            Argument("input", at: \.input).description("The run and the message.")
        }
        .description(
            "Sends a message to a run that you can see. The run answers it before it ends. Gives the run, or "
                + "NOT_FOUND, INVALID_AGENT for a blank message or a run that ended, or RUNNER_NOT_AVAILABLE.")
    }

    /// The `Mutation.cancelAgent` field.
    ///
    /// - Returns: The field.
    static func cancelAgentField() -> QueryField {
        Field("cancelAgent", at: AgentsGraphResolver.cancelAgent) {
            Argument("input", at: \.input).description("The run to cancel.")
        }
        .description(
            "Stops a run and the runs that it started, before their work is done. Gives the run, or NOT_FOUND "
                + "or RUNNER_NOT_AVAILABLE.")
    }
}
