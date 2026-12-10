import Foundation
import FoundationModelsAgents
import FoundationModelsRouter
import FoundationModelsSkills
import Testing

/// Pins the defaults and the limits of `AgentEnvironment`.
@Suite("Agent environment")
struct AgentEnvironmentTests {
    /// The token count that the budget tests give to `budget`.
    static let contextTokens = 8192

    /// A value for each limit that is not its default.
    static let customLimit = 7

    /// A limit that is below the lowest value that the environment accepts.
    static let limitBelowRange = -1

    /// The default depth limit of the package.
    static let expectedMaxDepth = 3

    /// The name of the one tool of the custom tool catalog.
    static let probeToolName = "Read"

    /// The name of the `skills` tool that the environment adds to its tool
    /// catalog.
    static let skillsToolName = "skills"

    /// Resolves a scripted profile with no plays.
    ///
    /// - Returns: The profile.
    /// - Throws: Whatever `ScriptedProfile.make` throws.
    static func makeProfile() async throws -> LanguageModelProfile {
        let (_, profile) = try await ScriptedProfile.make(script: ScriptedAgentScript([]))
        return profile
    }

    /// An environment with only the profile and the skills registry gets the
    /// default values.
    @Test("The defaults have their stated values")
    func defaultsHaveTheirStatedValues() async throws {
        let profile = try await Self.makeProfile()

        let environment = try await AgentEnvironment.make(profile: profile, skills: SkillsRegistry.makeEmpty(),
            inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace, correctiveRetryCap: nil,
            personNoticeSink: DroppingPersonNoticeSink())

        #expect(environment.profile === profile)
        #expect(environment.workingDirectory == URL.currentDirectory())
        #expect(environment.tools.names == [Self.skillsToolName])
        #expect(environment.defaultSlot == .standard)
        #expect(environment.maxDepth == AgentEnvironment.defaultMaxDepth)
        #expect(environment.maxDepth == Self.expectedMaxDepth)
        #expect(environment.budget(Self.contextTokens) == TokenBudget(limit: Self.contextTokens))
    }

    /// Each value that the host gives replaces its default.
    @Test("Each given value replaces its default")
    func givenValuesReplaceDefaults() async throws {
        let profile = try await Self.makeProfile()
        let directory = FileManager.default.temporaryDirectory
        var tools = ToolCatalog()
        tools.register(Self.probeToolName) { ProbeTool(name: Self.probeToolName) }

        let environment = try await AgentEnvironment.make(
            profile: profile, skills: SkillsRegistry.makeEmpty(), workingDirectory: directory,
            tools: tools, defaultSlot: .flash, maxDepth: Self.customLimit,
            budget: { _ in nil }, inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace, correctiveRetryCap: nil,
            personNoticeSink: DroppingPersonNoticeSink())

        #expect(environment.workingDirectory == directory)
        #expect(environment.tools.names == [Self.probeToolName, Self.skillsToolName])
        #expect(environment.defaultSlot == .flash)
        #expect(environment.maxDepth == Self.customLimit)
        #expect(environment.budget(Self.contextTokens) == nil)
    }

    /// Depth one is the lowest valid depth: a host-started run has it.
    @Test("The lowest valid depth makes an environment")
    func lowestValidDepthMakesAnEnvironment() async throws {
        let profile = try await Self.makeProfile()

        let environment = try await AgentEnvironment.make(
            profile: profile, skills: SkillsRegistry.makeEmpty(), maxDepth: 1,
            inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace, correctiveRetryCap: nil,
            personNoticeSink: DroppingPersonNoticeSink())

        #expect(environment.maxDepth == 1)
    }

    /// A registry in the open mode cannot work in a sandboxed process, thus
    /// `make` stops with the error of the tool mode.
    @Test("A sandboxed probe and an open registry throw openModeInSandbox")
    func sandboxedProbeWithOpenRegistryThrows() async throws {
        let profile = try await Self.makeProfile()

        await #expect(throws: ToolModeError.openModeInSandbox) {
            _ = try await AgentEnvironment.make(
                profile: profile, skills: SkillsRegistry.makeEmpty(),
                inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace, correctiveRetryCap: nil,
                sandboxProbe: .fixed(true),
                personNoticeSink: DroppingPersonNoticeSink())
        }
    }

    /// A registry in the open mode works in a process that is not
    /// sandboxed.
    @Test("A probe that is not sandboxed and an open registry make an environment")
    func unsandboxedProbeWithOpenRegistryMakesAnEnvironment() async throws {
        let profile = try await Self.makeProfile()

        let environment = try await AgentEnvironment.make(
            profile: profile, skills: SkillsRegistry.makeEmpty(),
            inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace, correctiveRetryCap: nil,
            sandboxProbe: .fixed(false),
            personNoticeSink: DroppingPersonNoticeSink())

        #expect(environment.tools.names == [Self.skillsToolName])
    }

    /// A registry in the sandboxed mode works in a sandboxed process.
    @Test("A sandboxed probe and a sandboxed registry make an environment")
    func sandboxedProbeWithSandboxedRegistryMakesAnEnvironment() async throws {
        let profile = try await Self.makeProfile()

        let environment = try await AgentEnvironment.make(
            profile: profile, skills: SkillsRegistry(roots: [], mode: .sandboxed, watch: .none),
            inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace, correctiveRetryCap: nil,
            sandboxProbe: .fixed(true),
            personNoticeSink: DroppingPersonNoticeSink())

        #expect(environment.tools.names == [Self.skillsToolName])
    }

    /// With no probe, `make` reads the current process. The test process is
    /// not sandboxed, thus an open registry makes an environment as before.
    @Test("No probe and an open registry make an environment")
    func noProbeWithOpenRegistryMakesAnEnvironment() async throws {
        let profile = try await Self.makeProfile()

        let environment = try await AgentEnvironment.make(profile: profile, skills: SkillsRegistry.makeEmpty(),
            inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace, correctiveRetryCap: nil,
            personNoticeSink: DroppingPersonNoticeSink())

        #expect(environment.tools.names == [Self.skillsToolName])
    }

    /// A skills tool that the host made first is the skills tool of the
    /// environment. Each made tool has its own catalog-notice board, thus the
    /// same board tells the same tool.
    @Test("A given skills tool is the skills tool of the environment")
    func givenSkillsToolIsTheSkillsToolOfTheEnvironment() async throws {
        let profile = try await Self.makeProfile()
        let skills = SkillsRegistry.makeEmpty()
        let given = try await AgentEnvironment.makeSkillsTool(skills: skills)

        let environment = try await AgentEnvironment.make(profile: profile, skills: skills, skillsTool: given,
            inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace, correctiveRetryCap: nil,
            personNoticeSink: DroppingPersonNoticeSink())

        #expect(environment.skillsTool.catalogNoticeBoard === given.catalogNoticeBoard)
    }

    /// With no given skills tool, `make` makes its own tool, as before.
    @Test("With no given skills tool, make makes a new skills tool")
    func noGivenSkillsToolMakesANewSkillsTool() async throws {
        let profile = try await Self.makeProfile()
        let skills = SkillsRegistry.makeEmpty()
        let other = try await AgentEnvironment.makeSkillsTool(skills: skills)

        let environment = try await AgentEnvironment.make(profile: profile, skills: skills,
            inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace, correctiveRetryCap: nil,
            personNoticeSink: DroppingPersonNoticeSink())

        #expect(environment.skillsTool.catalogNoticeBoard !== other.catalogNoticeBoard)
    }

    /// The `embedding` slot makes no session, thus it is not a default slot.
    @Test("The embedding slot is not a default slot")
    func embeddingDefaultSlotStopsTheProcess() async {
        await #expect(processExitsWith: .failure) {
            let profile = try await Self.makeProfile()
            _ = try await AgentEnvironment.make(
                profile: profile, skills: SkillsRegistry.makeEmpty(), defaultSlot: .embedding,
                inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace, correctiveRetryCap: nil,
                personNoticeSink: DroppingPersonNoticeSink())
        }
    }

    /// A host-started run has depth one, thus a depth of zero is not a limit.
    @Test("maxDepth is at least one")
    func zeroDepthStopsTheProcess() async {
        await #expect(processExitsWith: .failure) {
            let profile = try await Self.makeProfile()
            _ = try await AgentEnvironment.make(profile: profile, skills: SkillsRegistry.makeEmpty(), maxDepth: 0,
                inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace, correctiveRetryCap: nil,
                personNoticeSink: DroppingPersonNoticeSink())
        }
    }
}
