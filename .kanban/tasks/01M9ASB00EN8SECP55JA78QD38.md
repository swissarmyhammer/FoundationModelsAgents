---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9asgmefmdw61vdywv5jh7sk
  text: '2026-12-08, the SDL sketch went to the coordinator (via swissarmyhammer-f0): it adds the AgentRun type, agentRun(id:) and agentRuns queries for check, and the startAgent, sendAgent and cancelAgent mutations. Decisions D1-D6, with my recommendations: D1, a UI start is a host run and a model start has its session as the caller (Multitool must confirm that ToolContext reaches the resolver); D2, visibility by viewer, and external gets null; D3, check is a query; D4, send caller is .tool only, with no field; D5, a new code RUNNER_NOT_AVAILABLE; D6, the version becomes "3". Under the 15-minute rule each recommendation is taken if no answer comes. Build after that.'
  timestamp: 2026-12-08T12:19:35.504002+00:00
- actor: claude-code
  id: 01m9ashgch9z69cprd76t7mh47
  text: 2026-12-08, the coordinator ACCEPTED all of D1-D6. Four verbs have exposure both (start, check, send, cancel). send caller has exposure .tool only and no field; that is its exposure, not an exception. agentRuns(first:, after:) takes the shared default page size and has no maximum of this package. Multitool is asked to confirm that ToolContext reaches the resolver; if not, the composer passes the session. Extras is told about RUNNER_NOT_AVAILABLE. A subscription card is 01M9ASHBXR.
  timestamp: 2026-12-08T12:20:04.113464+00:00
- actor: claude-code
  id: 01m9asjat1chazvz9h7jq7t3kz
  text: '2026-12-08: Multitool confirmed D1 (a): ToolContext.current is set in the resolver through its graphql tool; the tunnel and the app have no ToolContext, and the viewer is the caller there. Multitool tests this in its M5 card 01M9ASAQCV. Extras: RUNNER_NOT_AVAILABLE is a code of this package (AgentsGraphError) and is listed in the code check of GraphQLEndpointConformance; there is no Extras change and no pin.'
  timestamp: 2026-12-08T12:20:31.169839+00:00
- actor: claude-code
  id: 01m9atg8t385as6k4gk3pntaz6
  text: 'Research (implement step): the runner is reached through AgentScheduleDirectory (registry.schedules; runners register there and leave on stop()). AgentRunner.scheduleContext(ofSession:) already makes an AgentsToolContext for the endpoint with the open run of the session as parent (depth, folder, own agent apply); start/send/cancel reuse it. The tool''s run-id alias set is toolNouns'' agent table minus agentOnlyNames = [agent, agentId, agentID]; the endpoint gets a separate noun table (AgentsAliases.run) so that the agent-only names (subagentType) do not reach the run id fields. Root field aliases runAgent/stopAgent come from that table (Extras puts root field aliases only in rootFields). Golden: GRAPHQL_GOLDEN_RECORD=1. No fieldMarks on AgentsGraph, thus no operation-field exception is needed for send caller. Coordinator: ToolContext reaches the resolver (Multitool); RUNNER_NOT_AVAILABLE is a case of AgentsGraphError and is in AgentsGraphError.codes.'
  timestamp: 2026-12-08T12:36:52.163537+00:00
- actor: claude-code
  id: 01m9ay4p0wjr5fnws2k4kdtbj0
  text: |-
    ### implement — changed
    - evidence: commit 1f1a707 on branch worktree-agent-af4151838cd99aed2. Full run: "Test run with 1596 tests in 175 suites passed after 14.048 seconds with 2 known issues" (the 2 known issues are the withKnownIssue cases of KnownProblemTests, which were there before). New: Graph/AgentsGraphRuns.swift, Graph/AgentsGraphSchema+Runs.swift, Tool/AgentWorkRefusal.swift, Tool/AgentsToolContext+Work.swift, Tests/AgentsGraphRunTests.swift (24 tests, red first, then green). Changed: AgentsAliases (runIDNames, run table), AgentsGraphError (RUNNER_NOT_AVAILABLE), AgentsGraph (version 3), schema, tool ops (shared checks), AgentRunner (everyRun), scheduleContext renamed to endpointContext, golden, README, DocC.
    - notes: (1) The coordinator first removed the external rule and then corrected it; the final code keeps the first brief (external refused, null/empty reads). (2) A model call that comes from a run gets that run as parent (depth limit, own agent), but Agent(a, b) of that run is not known to the endpoint (allowedNames nil), the same as the schedule mutations. (3) cancelAgent of a run that ended gives the run with no error, as cancel agent of the tool gives a success. (4) The rename scheduleContext -> endpointContext touches AgentRunner+Schedules.swift, which main 7715254 changes; expect a small rebase conflict there.
    - next: review
  timestamp: 2026-12-08T13:40:26.780442+00:00
- actor: claude-code
  id: 01m9bb49ah3wcwzmcffj29bg9m
  text: |-
    ### implement — changed (rebase onto 9016ccb)
    - evidence: commit 4a336c4 (rebased from 1f1a707 onto 9016ccb) on branch worktree-agent-af4151838cd99aed2. Full run: "Test run with 1501 tests in 171 suites passed after 8.740 seconds with 2 known issues" (the withKnownIssue cases of KnownProblemTests). IntegrationTests: "Build complete! (186.72 sec)".
    - changes in the rebase: the external client is removed from the run fields (no requireMutationAccess, no null/empty for external, no EXTERNAL_CLIENT_READ_ONLY, no external tests); endpointContext(ofSession:) is now in Run/AgentRunner+Endpoint.swift; the schedule parts of the conflicts are dropped (the schedules are in the schedules endpoint); endpointNouns = [agent, run]; runAgent/stopAgent come from agentVerbs; golden re-recorded (161 lines added, none removed; AgentRunPage has unknownKeys from the shared page type).
    - note: the IntegrationTests build fails in a worktree, because SwiftPM names the `..` package after its folder (agent-af4151838cd99aed2, not FoundationModelsAgents). I built it in a cloned copy with the folder name FoundationModelsAgents, then removed the copy.
    - next: review
  timestamp: 2026-12-08T17:27:25.265143+00:00
position_column: done
position_ordinal: ffd080
title: 'Agents endpoint: the five work verbs (start, check, send, cancel, send caller) as GraphQL fields'
---
Tool plan 2026-12-08 (TestudoApp catalog-contract 1e06c3fd rule 5; Extras SHARED-SURFACES 035050d). Today the agents endpoint has no field for start agent, check agent, send agent, cancel agent, send caller. Add them on today's endpoint (additive, no rename; exposure both later). A verb that runs work is a mutation (refused for trust `external`); check is a read. Open points for the SDL sketch, which goes to the coordinator before the build: the caller of a run started from GraphQL (an endpoint call has no session id), where its result mail goes, and the run type (id, agent, state, result). Steps: SDL sketch -> coordinator -> build -> golden -> tests red/green. Needs nothing from step 1. Parent: 01M9AS4XQC. #surface