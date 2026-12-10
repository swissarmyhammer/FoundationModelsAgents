import FoundationModelsAgents
import FoundationModelsExtras
import FoundationModelsSkills
import Testing

/// Pins that the `skills` tool of `AgentEnvironment.make` has no marketplace
/// operation. The `marketplaces` tool of FoundationModelsMarketplaces has them
/// (D249).
@Suite("Agent environment marketplaces")
struct AgentEnvironmentMarketplaceTests {
    @Test(
        "The skills tool has skill operations and no marketplace operation, with and without a selection model",
        arguments: [false, true])
    func skillsToolHasNoMarketplaceOperation(hasSelectionModel: Bool) async throws {
        let profile = try await AgentEnvironmentTests.makeProfile()

        let environment = try await AgentEnvironment.make(
            profile: profile, skills: SkillsRegistry.makeEmpty(),
            skillsSelectionModel: hasSelectionModel ? SelectionProbeModel(calls: SelectionProbeCalls()) : nil,
            inlineSettleGrace: AgentEnvironment.defaultInlineSettleGrace, correctiveRetryCap: nil,
            personNoticeSink: DroppingPersonNoticeSink())

        let nouns = environment.skillsTool.operationDescriptors.map(\.noun)
        #expect(nouns.contains("skill"))
        #expect(!nouns.contains { $0.hasPrefix("marketplace") })
    }
}
