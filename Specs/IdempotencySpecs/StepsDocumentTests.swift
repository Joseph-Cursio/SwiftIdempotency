import Foundation
import Testing

/// Specs/STEPS.md is what someone reads before writing a scenario, so it has to list the steps there are.
struct StepsDocumentTests {
    /// The phrase of each row, which starts with its keyword and is in backticks.
    private static func phrases(in document: String) -> [String] {
        document.split(separator: "\n").compactMap { line in
            line.firstMatch(of: #/^\| `(?:Given|When|Then) (.+?)` /#).map { String($0.output.1) }
        }
    }

    @Test
    func itListsEveryStepOnceAndNoOther() throws {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("STEPS.md")
        let listed = try Self.phrases(in: String(contentsOf: file, encoding: .utf8))
        let defined = try IdempotencySteps.registry().definitions.map(\.expression.source)
        #expect(listed.count == Set(listed).count)
        let unlisted = Set(defined).subtracting(listed)
        #expect(unlisted.isEmpty, "Defined, but not in STEPS.md")
        let undefined = Set(listed).subtracting(defined)
        #expect(undefined.isEmpty, "In STEPS.md, but not defined")
    }
}
