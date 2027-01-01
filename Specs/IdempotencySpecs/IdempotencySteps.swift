import Foundation
import Gherkin

/// The step definitions, which Specs/STEPS.md lists. This file has the steps about a Swift file that is compiled or
/// run. The others are in the extensions.
enum IdempotencySteps {
    /// Every step a feature may use.
    static func registry() throws -> StepRegistry<SpecWorld> {
        var registry = StepRegistry<SpecWorld>()
        try defineCode(in: &registry)
        try defineTests(in: &registry)
        try defineFluent(in: &registry)
        return registry
    }

    private static func defineCode(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the Swift file:") { world, context in
            world.code = UserCode(source: try context.docString().content)
        }
        try registry.define("it is compiled") { world, _ in
            world.diagnostics = try await world.needed(world.code, from: "Given the Swift file:").diagnostics()
        }
        try registry.define("it is run") { world, _ in
            world.output = try await world.needed(world.code, from: "Given the Swift file:").output()
        }
        try registry.define("it compiles without a warning") { world, _ in
            let found = try world.needed(world.diagnostics, from: "When it is compiled")
            try expect(found.isEmpty, "The compiler said:\n" + found.map { "  \($0.severity): \($0.message)" }
                .joined(separator: "\n"))
        }
        try registry.define("it doesn't compile, with these errors:") { world, context in
            try compare("error", in: world, with: context.dataTable())
        }
        try registry.define("it compiles, with these warnings:") { world, context in
            let found = try world.needed(world.diagnostics, from: "When it is compiled")
            let errors = found.filter { $0.severity == "error" }.map(\.message)
            try expect(errors.isEmpty, "It doesn't compile:\n" + errors.joined(separator: "\n"))
            try compare("warning", in: world, with: context.dataTable())
        }
        try registry.define("it prints:") { world, context in
            let output = try world.needed(world.output, from: "When it is run")
            try expectEqual(
                output.trimmingCharacters(in: .newlines),
                try context.docString().content,
                what: "What it prints"
            )
        }
    }

    /// Checks every error, or every warning, against a table with the columns `at` and `mentions`: each needs a row of
    /// its own, whose text is part of its message, and each row needs one.
    private static func compare(_ severity: String, in world: SpecWorld, with table: DataTable) throws {
        try expectEqual(table.header ?? [], ["at", "mentions"], what: "The table's columns")
        let code = try world.needed(world.code, from: "Given the Swift file:")
        var found = try world.needed(world.diagnostics, from: "When it is compiled").filter { $0.severity == severity }
        for row in try table.hashes() {
            let line = row["at"] ?? ""
            let text = row["mentions"] ?? ""
            let match = found.firstIndex { code.line($0.line) == line && $0.message.contains(text) }
            guard let index = match else {
                throw StepFailure("There is no \(severity) at \"\(line)\" that mentions \"\(text)\". There is:\n"
                    + describe(found, in: code))
            }
            found.remove(at: index)
        }
        try expect(found.isEmpty, "The feature leaves out:\n" + describe(found, in: code))
    }

    private static func describe(_ diagnostics: [Diagnostic], in code: UserCode) -> String {
        guard !diagnostics.isEmpty else {
            return "  none"
        }
        return diagnostics
            .map { "  \($0.severity) at \"\(code.line($0.line))\": \($0.message)" }
            .joined(separator: "\n")
    }
}
