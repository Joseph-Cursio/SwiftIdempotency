import Gherkin
import Testing

/// Each step that checks something has to be able to fail, or a feature could say anything.
struct FalseStatementTests {
    @Test(arguments: FalseStatement.all)
    func itFailsAtItsLastStep(_ statement: FalseStatement) async throws {
        let feature = "Feature: False\n  Scenario: False\n" + statement.steps
        let pickles = PickleCompiler.compile(try GherkinParser.parse(feature, uri: "false.feature"))
        let pickle = try #require(pickles.first)
        let result = await ScenarioRunner(registry: try IdempotencySteps.registry()) { SpecWorld() }.run(pickle)
        #expect(result.failure?.step == pickle.steps.last)
        guard case let .failed(message) = result.failure?.status else {
            Issue.record("It didn't fail: \(result)")
            return
        }
        #expect(message.contains(statement.answer), "It said: \(message)")
    }
}
