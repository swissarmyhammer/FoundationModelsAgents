/// The telemetry vocabulary of the package: the name of the span of a run,
/// the name of each span event, the key of each span attribute and each log
/// metadata value, the label of the logger, the message of each log record,
/// the name of each metric, the values of the outcome of a run, and the
/// values of the direction and the outcome of a message.
///
/// Rule 3 of the OpenTelemetry design of 2026-09-28: each package keeps all of
/// its telemetry names in one vocabulary file. A name is written one time,
/// here, and each other source file reads it from here. A name is part of the
/// observable surface of the package: a dashboard, a query or an alert of a
/// host reads it. Thus change a name only as a deliberate break.
///
/// Each name starts with the prefix `FoundationModelsAgents.`, thus a span, a
/// log record or a metric of this package stays recognizable beside the
/// telemetry of the Router, of Extras and of the host.
///
/// The package uses only the APIs `swift-distributed-tracing`, `swift-log` and
/// `swift-metrics`. It bootstraps no backend: the executable of the host does.
/// Until the host bootstraps a backend, each span, log record and metric goes
/// to the no-op default of its API. Make a logger or a metric for each run,
/// never in a stored `static let`: a logger keeps the handler of the time
/// that it was made, and a metric keeps the factory of that time.
///
/// ## No content
///
/// A span attribute, a log message, a log metadata value and a metric
/// dimension never carry content: no prompt text, no task text, no response
/// text, no final message text, no text of a message that `send agent` or
/// `send caller` sends, no tool arguments and no tool output. Each
/// record leaves the process through the backend of the host, and the package
/// cannot know where that backend sends it. Names, ids, counts, depths,
/// outcomes and durations are safe. Content is not.
///
/// `TelemetryContentSafetyTests` proves the rule: it runs a scripted parent
/// and child with a secret word in the task text, in the answer of the child
/// and in a tool argument, and it fails when a span, a log record or a metric
/// holds the secret word. It also sends a message with a secret word through
/// `send caller` and `send agent`, and it fails when the telemetry holds that
/// word.
enum AgentsTelemetry {
    /// The prefix of each name of the package.
    private static let prefix = "FoundationModelsAgents."

    /// The label of each logger of the package: the logger of the runner and
    /// of its runs. A label is a name, not content.
    static let logLabel = prefix + "runner"

    /// The operation name of each span of the package.
    enum SpanName {
        /// The span of one agent run, from its start to its final state. The
        /// name carries no content.
        static let run = prefix + "run"
    }

    /// The name of each span event of the package.
    enum EventName {
        /// The event of one call of `send agent` or `send caller` that sent a
        /// message, or that found no run or no caller to take it. The event
        /// goes on the active span of the call: the tool span in a Router
        /// session. The name carries no content.
        static let messageSent = prefix + "agent.message.sent"
    }

    /// The key of each attribute of the span of a run and of the span event
    /// of a message.
    ///
    /// A key names an identifier, a name, a count or an outcome. The value of
    /// a key never holds content.
    enum AttributeKey {
        /// The name of the agent of the run: the id of its definition. The
        /// value is a name, not content.
        static let agentName = prefix + "agent.name"

        /// The id of the run. The value is an id, not content.
        static let runID = prefix + "run.id"

        /// The id of the run that started this run. A run that the host
        /// started has no parent run, and its span has no such key. The value
        /// is an id, not content.
        static let parentRunID = prefix + "run.parent_id"

        /// The id of the session whose tool call started the run. A run that
        /// the host started has no caller session, and its span has no such
        /// key. The value is an id, not content.
        static let callerSessionID = prefix + "caller.session_id"

        /// The depth of the run: a host-started run is at
        /// `AgentRunner.hostDepth`, and each child run is one level deeper.
        /// The value is a count, not content.
        static let depth = prefix + "run.depth"

        /// How the run ended. See ``AgentsTelemetry/Outcome``. The value is an
        /// outcome, not content.
        static let outcome = prefix + "run.outcome"

        /// Why a failed run failed. See ``AgentsTelemetry/FailureKind``. Only
        /// a run whose ``outcome`` is ``AgentsTelemetry/Outcome/failed`` has
        /// this key. The value is a kind, not the text of the failure, thus
        /// it carries no content.
        static let failureKind = prefix + "run.failure_kind"

        /// Where a message went. See ``AgentsTelemetry/MessageDirection``.
        /// The value is a direction, not content.
        static let messageDirection = prefix + "message.direction"

        /// What became of a message. See ``AgentsTelemetry/MessageOutcome``.
        /// The value is an outcome, not content.
        static let messageOutcome = prefix + "message.outcome"

        /// The count of characters of a message. The value is a count, never
        /// the text of the message, thus it carries no content.
        static let messageLength = prefix + "message.length"
    }

    /// The key of each metadata value of the log records of a run and of a
    /// message.
    ///
    /// A key with the meaning of a span attribute is the key of that
    /// attribute, thus a log record and a span of one run use the same keys.
    /// ``durationSeconds`` and ``errorType`` have no span attribute: the span
    /// has its own duration and its own error.
    enum LogMetadataKey {
        /// The name of the agent of the run. The value is a name, not
        /// content.
        static let agentName = AttributeKey.agentName

        /// The id of the run. The value is an id, not content.
        static let runID = AttributeKey.runID

        /// The id of a session that a record is about, when it is not the session of a run. The
        /// value is an id, not content.
        static let sessionID = prefix + "session.id"

        /// The name of a record that the restore could not read, for example the name of the file
        /// of the task prompt record. The value is a name, not content.
        static let recordName = prefix + "restore.record"

        /// The id of a scheduled agent. The value is an id, not content.
        static let scheduleID = prefix + "schedule.id"

        /// The normalized schedule of a scheduled agent: a cron text, a time,
        /// or an interval. The value is not content.
        static let schedule = prefix + "schedule.spec"

        /// The state of a scheduled agent: active, paused or ended.
        static let scheduleState = prefix + "schedule.state"

        /// The number of a firing of a scheduled agent.
        static let scheduleFiring = prefix + "schedule.firing"

        /// Why a firing of a scheduled agent started no run. The value names
        /// an agent or a limit, not content.
        static let scheduleFailure = prefix + "schedule.failure"

        /// Why the scheduler of the schedules skipped a firing, missed
        /// firings, or ended a schedule. The package writes the text: it
        /// names a firing, a count or a time, never a prompt or a result.
        static let scheduleReason = prefix + "schedule.reason"

        /// The id of the run that started this run. The value is an id, not
        /// content.
        static let parentRunID = AttributeKey.parentRunID

        /// The id of the session whose tool call started the run. The value is
        /// an id, not content.
        static let callerSessionID = AttributeKey.callerSessionID

        /// The depth of the run. The value is a count, not content.
        static let depth = AttributeKey.depth

        /// How the run ended. The value is an outcome, not content.
        static let outcome = AttributeKey.outcome

        /// Why a failed run failed. The value is a kind, not content.
        static let failureKind = AttributeKey.failureKind

        /// The duration of a run in seconds, from its start to its final
        /// state. Only an end record has this key. The value is a duration,
        /// not content.
        static let durationSeconds = prefix + "run.duration_seconds"

        /// The name of the type of the error of a failed run, for example
        /// `AgentRunFailure`. Only a failed record has this key. The value is
        /// a type name, never the text of the error, thus it carries no
        /// content.
        static let errorType = prefix + "run.error_type"

        /// Where a message went. The value is a direction, not content.
        static let messageDirection = AttributeKey.messageDirection

        /// What became of a message. The value is an outcome, not content.
        static let messageOutcome = AttributeKey.messageOutcome

        /// The count of characters of a message. The value is a count, not
        /// content.
        static let messageLength = AttributeKey.messageLength
    }

    /// The message of each log record of a run, other than the "enter" record
    /// of its span, and of each message record.
    ///
    /// Each message of a run record starts with the name of the span of a
    /// run, thus a query can find all the records of the runs from one name.
    /// The message of a message record is the name of its span event. A
    /// message never holds content.
    enum LogMessage {
        /// The message of the record that a run writes when it starts.
        static let runStarted = SpanName.run + " started"

        /// The message of the record of a new scheduled agent.
        static let scheduleCreated = prefix + "schedule created"

        /// The message of the record of a firing of a scheduled agent.
        static let scheduleFired = prefix + "schedule fired"

        /// The message of the record of a firing that was skipped, because
        /// the run of the previous firing still worked.
        static let scheduleSkipped = prefix + "schedule skipped"

        /// The message of the record of a scheduled agent that a call or the
        /// close of its session ended.
        static let scheduleCancelled = prefix + "schedule cancelled"

        /// The message of the record of a firing of a schedule that could not start its run. The
        /// reason that the host gave is in the metadata.
        static let scheduleStartFailed = prefix + "schedule start failed"

        /// The message of the record of the firings of a schedule that were missed while the
        /// process was down or the computer slept. The firing that runs for them has its own record.
        static let scheduleMissed = prefix + "schedule missed"

        /// The message of the record of a schedule that ended: its count, its until time, or its
        /// one time.
        static let scheduleEnded = prefix + "schedule ended"

        /// The message of the record that the scheduler of the schedules writes when the store of
        /// the host cannot save the record of a schedule. The scheduler goes on, and the next save
        /// of that record writes it in full.
        static let scheduleRecordNotSaved = prefix + "schedule record not saved"

        /// The message of the record of a schedule state record that the store could not delete at the empty of
        /// the Trash.
        static let scheduleRecordNotDeleted = prefix + "schedule record not deleted"

        /// The message of the record of a firing whose `notify` session was not open, thus that
        /// session did not get the mail of the result. The session id is in the metadata.
        static let scheduleNotifyClosed = prefix + "schedule notify session not open"

        /// The message of the record that a run writes when the mark of its
        /// session as ended failed. A restore may then find the session.
        static let sessionEndMarkFailed = SpanName.run + " could not mark its session ended"

        /// The message of the record that a run writes when the Router refuses the end mark,
        /// because the host suspended the session. The session stays unended on purpose.
        static let sessionEndMarkSuspended = SpanName.run + " left its suspended session unended"

        /// The message of the record that the restore writes when it cannot read the journal
        /// or the children of a session. The restore claims nothing for that session.
        static let claimReadFailed = SpanName.run + " could not read the claims of a session"

        /// The message of the record that the restore writes when a record of the task prompt of a
        /// session exists but cannot be read. The restore then uses the next source of the prompt.
        static let recordReadFailed = SpanName.run + " could not read a prompt record of a session"

        /// The message of the record that a run writes when it cannot write the record of its task
        /// prompt (`AgentTaskPromptRecord`). A restore then reads the first prompt that the Router
        /// recorded, and a kill before the first answer of the run loses the prompt.
        static let taskPromptNotRecorded = SpanName.run + " could not record its task prompt"

        /// The message of the record that a message call writes when it cannot encode the typed record
        /// for the host. The host gets no record for that message.
        static let messageRecordNotEncoded = SpanName.run + " could not encode the record of a sent message"

        /// Gives the message of the record that a run writes at its final
        /// state: `FoundationModelsAgents.run finished`, `... failed` or
        /// `... cancelled`.
        ///
        /// - Parameter outcome: How the run ended.
        /// - Returns: The message.
        static func runEnded(_ outcome: Outcome) -> String {
            SpanName.run + " " + outcome.rawValue
        }

        /// The message of the record that one call of `send agent` or
        /// `send caller` writes. It is the name of the span event of the
        /// call.
        static let messageSent = EventName.messageSent
    }

    /// The name of each metric of the package.
    ///
    /// A dimension of a metric has a small, fixed set of values: the agent
    /// name and the outcome. A run id, a session id or any other value with no
    /// limit is never a dimension.
    enum MetricName {
        /// The counter of the agent runs that ended. The name carries no
        /// content.
        static let runCount = prefix + "runs"

        /// The timer of the duration of each agent run, from its start to its
        /// final state. The name carries no content.
        static let runDuration = prefix + "run.duration"
    }

    /// The key of each dimension of the metrics of a run.
    ///
    /// A key is the key of the span attribute with the same meaning, thus a
    /// metric, a span and a log record of one run use the same keys. Each key
    /// has a small, fixed set of values: the agent names of the catalog, the
    /// three values of ``AgentsTelemetry/Outcome`` and the values of
    /// ``AgentsTelemetry/FailureKind``. The ids and the depth of a run are
    /// never a dimension, because their values have no limit.
    enum MetricDimension {
        /// The name of the agent of the run. The value is a name, not
        /// content.
        static let agentName = AttributeKey.agentName

        /// How the run ended. The value is an outcome, not content.
        static let outcome = AttributeKey.outcome

        /// Why a failed run failed. Only the metrics of a failed run have
        /// this dimension. The value is a kind, not content.
        static let failureKind = AttributeKey.failureKind
    }

    /// The value that ``AttributeKey/outcome`` carries: how a run ended.
    ///
    /// Each value is one of the three terminal states of a run. A value is an
    /// outcome, not content.
    enum Outcome: String {
        /// The run finished with a result.
        case finished

        /// The run failed. ``AttributeKey/failureKind`` tells why.
        case failed

        /// The run was cancelled before it finished.
        case cancelled
    }

    /// The value that ``AttributeKey/failureKind`` carries: why a run failed.
    ///
    /// The set of values is fixed, thus a kind can also be a metric
    /// dimension. A kind is not the text of the failure, thus it carries no
    /// content.
    enum FailureKind: String {
        /// The run went above the `maxTurns` limit of its agent.
        case hitMaxTurns

        /// The run failed with an error.
        case error

        /// The run was stopped.
        case stopped

        /// The setup of the run failed before the run made its session: the
        /// body or a skill did not render, an `AGENTS.md` file was not
        /// readable, or the tools of the agent could not be made.
        case setupFailed

        /// The host started a run before the first load of the registry, and
        /// the runner started no run.
        case catalogNotLoaded
    }

    /// The value that ``AttributeKey/messageDirection`` carries: where a
    /// message went. A value is a direction, not content.
    enum MessageDirection: String {
        /// `send agent`: from a caller to a run that it started.
        case toRun = "to_run"

        /// `send caller`: from a run to the session that started it.
        case toCaller = "to_caller"
    }

    /// The value that ``AttributeKey/messageOutcome`` carries: what became of
    /// a message. A value is an outcome, not content.
    enum MessageOutcome: String {
        /// The run or the caller got the message.
        case delivered

        /// The run had ended, and it got no message.
        case ended

        /// The run that sent the message has no caller, and nobody got it.
        case noCaller = "no_caller"

        /// The run has a caller, but the mail to it did not go out.
        case notDelivered = "not_delivered"
    }
}
