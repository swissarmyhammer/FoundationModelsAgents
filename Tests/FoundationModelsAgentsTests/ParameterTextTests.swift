import Operations
import Testing

@testable import FoundationModelsAgents

/// The texts that the `agents` tool gives for a parameter that more than one
/// operation declares.
@Suite("Parameter texts")
struct ParameterTextTests {
    /// Each parameter whose text differs between operations, with the reason
    /// for the difference. It is empty: each shared parameter has one text of
    /// `AgentsToolGuides` that is true for each of its operations.
    private static let reasons: [String: String] = [:]

    @Test("only the parameters with a reason have different texts in the operations")
    func onlyTheParametersWithAReasonDiffer() async throws {
        let harness = try await AgentsToolHarness.make()
        defer { try? harness.delete() }

        let differences = harness.tool.operationTool.parameterTextDifferences

        #expect(Set(differences.map(\.parameter)) == Set(Self.reasons.keys), "\(differences)")
    }
}
