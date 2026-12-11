import Foundation
import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsRouter
import FoundationModelsSkills
import Marketplace

/// The compiled copy of the Swift example of `README.md`.
///
/// The text between the two marker comments in ``run(profile:folders:)`` is
/// the README block, line for line. `ReadmeExampleTests` compares the texts,
/// and runs the copy with a scripted profile. Thus the README cannot hold
/// code that does not compile, or code that does not run.
enum ReadmeExampleSource {
    /// The folders that the example reads. The README names each one as a
    /// variable of the host.
    struct Folders {
        /// The working directory of the project. Its project layer is
        /// `.agents/`, and the runs work in it.
        let projectDirectory: URL

        /// The `defaults` layer of the agent files that the host ships.
        let shippedAgentsURL: URL

        /// The `defaults` layer of the skill folders that the host ships.
        let shippedSkillsURL: URL

        /// The `user` layer of the agent files and of the skill folders.
        let userConfigURL: URL

        /// The location of the git repository of the marketplace, for
        /// example an HTTPS URL that ends in `.git`, or a `file://` URL.
        let marketplaceURL: String

        /// The cache folder of the marketplace store.
        let cacheDirectory: URL

        /// The dotfolder watch service of the host: the service over the one
        /// `FolderWatcher` of the process.
        let watchService: DotfolderWatchService
    }

    /// What the example gives back to the test.
    struct Outcome {
        /// The listing of the catalog after `load()`.
        let listing: [AgentListing]

        /// The final text of the host-driven run.
        let review: String

        /// The answer of the turn that reads the final message of the
        /// model-driven run.
        let answer: String?
    }

    /// Runs the README example.
    ///
    /// - Parameters:
    ///   - profile: The resolved profile of the host Router.
    ///   - folders: The folders that the example reads.
    /// - Returns: The listing, the result of the host-driven run, and the
    ///   answer of the root session after the model-driven run.
    /// - Throws: The error of `load()`, of `AgentEnvironment.make`, of a tool,
    ///   of a run, or of a turn.
    static func run(profile: LanguageModelProfile, folders: Folders) async throws -> Outcome {
        let projectDirectory = folders.projectDirectory
        let shippedAgentsURL = folders.shippedAgentsURL
        let shippedSkillsURL = folders.shippedSkillsURL
        let userConfigURL = folders.userConfigURL
        let marketplaceURL = folders.marketplaceURL
        let cacheDirectory = folders.cacheDirectory
        let watchService = folders.watchService

        // README example: begin
        // The host makes the dependencies: two dotfolder stacks and one marketplace store.
        let agentStack = DotfolderStack(
            name: "agents",
            workingDirectory: projectDirectory,
            defaultsDirectory: shippedAgentsURL,
            userDirectory: userConfigURL)
        let skillStack = DotfolderStack(
            name: "skills",
            workingDirectory: projectDirectory,
            defaultsDirectory: shippedSkillsURL,
            userDirectory: userConfigURL)
        let market = MarketplaceStore(
            sources: [MarketplaceSource(marketplaceURL)],
            layout: SkillMarketplaceLayout.skills,
            cacheDirectory: cacheDirectory,
            policy: MarketplacePolicy(fetchTimeout: nil),   // the host sets a limit for a fetch, or none
            stream: .cancellableStream,
            stack: agentStack)   // the facts file of the marketplaces is in its user layer

        // The registry init reads no file. Start the store, then load the catalog.
        let registry = AgentRegistry(
            marketplaces: market, stack: agentStack, variables: ["project": "acme"], watchService: watchService)
        await market.start()
        try await registry.load()
        let listing = registry.catalog().listing   // [AgentListing], one for each agent

        // Skills are separate from agents. An agent uses skills through its
        // `skills:` preload and through the `skills` tool. The environment makes the
        // `skills` tool from this one registry, and adds it to its tool catalog.
        // The mode `.open` lets a skill run its scripts. An app in the App Sandbox
        // gives `.sandboxed`.
        let skills = SkillsRegistry(marketplaces: market, stack: skillStack, mode: .open, watch: .none)
        let environment = try await AgentEnvironment.make(
            profile: profile, skills: skills, workingDirectory: projectDirectory,
            inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace, correctiveRetryCap: nil,
            personNoticeSink: DroppingPersonNoticeSink())
        let runner = AgentRunner(registry: registry, environment: environment)

        // Host-driven: start a run, then wait for its final text.
        let run = try await runner.start("security-reviewer", prompt: "Review Sources/Parser.swift.")
        let review = try await run.result()

        // Model-driven: a root Router session gets the agents tool, and the same skills tool as the runs.
        let agentsTool = try await AgentsTool.make(context: AgentsToolContext(runner: runner))
        // A `start agent` call waits for the run up to `inlineSettleGrace` seconds. A run that
        // ends in that time gives its final message as the output of the call. With 0, each
        // run goes to the background at once. This host has no UI for questions, thus the
        // session is headless: a question ends at once with a cancel and a reason.
        let root = profile.standard.makeSession(
            configuration: SessionConfiguration(
                instructions: "You give work to agents with the agents tool.",
                workingDirectory: projectDirectory,
                tools: [agentsTool, environment.skillsTool],
                inlineSettleGrace: 0, correctiveRetryCap: nil,
                personNoticeSink: DroppingPersonNoticeSink(),
                userPresence: .headless))
        let events = await root.streamSessionEvents()   // subscribe before the first message
        let askID = try root.send("Ask code-reviewer to review Sources/Parser.swift.")
        _ = try await root.awaitAnswer(of: askID)       // wait on an id only after send returned it

        // The run works in the background. When it ends, the Router gives its
        // final message to the root session as mail, and the root answers it.
        // An answer to mail alone holds none of the ids that the host sent. A failed
        // answer to mail alone also ends the wait: no reply comes for that mail.
        let hostMailIDs: Set<MailID> = [askID]
        var answer: String?
        for await output in events {
            if case .answered(let mailAnswer) = output.event, !mailAnswer.mailIds.contains(where: hostMailIDs.contains) {
                answer = mailAnswer.reply
                break
            }
            if case .answerFailed(let failure) = output.event, !failure.mailIds.contains(where: hostMailIDs.contains) {
                break
            }
        }

        // The Router does not know the runs of a session: cancel them before close().
        await runner.cancelRuns(caller: root.id)
        await root.close()
        // README example: end

        return Outcome(listing: listing, review: review, answer: answer)
    }

    /// Runs the README example of the `schedules` tool: the host makes the
    /// tool of one session.
    ///
    /// - Parameters:
    ///   - scheduleRunner: The one scheduler of the process.
    ///   - computerName: The display name of this Mac.
    ///   - sessionFolder: The folder of the session.
    /// - Returns: The tool.
    /// - Throws: The error of `SchedulesTool.make`.
    static func makeSchedulesTool(
        scheduleRunner: ScheduleRunner, computerName: String, sessionFolder: URL
    ) throws -> SchedulesTool {
        // README example: begin
        let schedules = try SchedulesTool.make(
            runner: scheduleRunner, machineName: computerName, sessionFolder: sessionFolder)
        // README example: end
        return schedules
    }

    /// Runs the README example of the `schedules` tool with the endpoint of
    /// the host: the tool gives the group `schedules`.
    ///
    /// - Parameters:
    ///   - scheduleRunner: The one scheduler of the process.
    ///   - computerName: The display name of this Mac.
    ///   - sessionFolder: The folder of the session.
    ///   - schedulesGraph: The one endpoint of the scheduler.
    /// - Returns: The tool.
    /// - Throws: The error of `SchedulesTool.make`.
    static func makeSchedulesToolWithGroup(
        scheduleRunner: ScheduleRunner, computerName: String, sessionFolder: URL, schedulesGraph: SchedulesGraph
    ) throws -> SchedulesTool {
        // README example: begin
        let schedules = try SchedulesTool.make(
            runner: scheduleRunner, machineName: computerName, sessionFolder: sessionFolder, graph: schedulesGraph)
        // README example: end
        return schedules
    }

    /// Runs the README example of the `schedules` endpoint: the host makes
    /// the one endpoint of its scheduler.
    ///
    /// - Parameters:
    ///   - scheduleRunner: The one scheduler of the process.
    ///   - computerName: The display name of this Mac.
    /// - Returns: The endpoint.
    /// - Throws: The error of `SchedulesGraph.init(runner:machineName:)`.
    static func makeSchedulesGraph(scheduleRunner: ScheduleRunner, computerName: String) throws -> SchedulesGraph {
        // README example: begin
        let schedulesGraph = try SchedulesGraph(runner: scheduleRunner, machineName: computerName)
        // README example: end
        return schedulesGraph
    }
}
