import Gherkin
import SwiftIdempotency

/// What one scenario has given and seen so far. Each scenario gets a new one, so they can run in parallel.
final class SpecWorld {
    /// The Swift file in the feature.
    var code: UserCode?
    /// What the compiler said about it.
    var diagnostics: [Diagnostic]?
    /// What it printed.
    var output: String?
    /// How its tests went.
    var report: TestReport?
    /// The Fluent model a key is made from.
    var model: Acronym?
    /// What making the key gave: a key, or the error it threw.
    var key: Result<IdempotencyKey, any Error>?

    /// `value`, which an earlier step should have set. `step` is that step, for the failure.
    func needed<Value>(_ value: Value?, from step: String) throws -> Value {
        guard let value else {
            throw StepFailure("This step needs \"\(step)\" before it.")
        }
        return value
    }
}
