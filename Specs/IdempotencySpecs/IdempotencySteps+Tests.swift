import Gherkin

/// The steps about the tests in a Swift file.
extension IdempotencySteps {
    static func defineTests(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("its tests are run") { world, _ in
            world.report = try await world.needed(world.code, from: "Given the Swift file:").testReport()
        }
        try registry.define("the results are:") { world, context in
            let report = try world.needed(world.report, from: "When its tests are run")
            let table = try context.dataTable()
            try expectEqual(table.header ?? [], ["test", "result"], what: "The table's columns")
            let expected = Array(table.rows.dropFirst())
            // In the feature's order, as Swift Testing runs tests in any order. A test the feature leaves out is last.
            let places = Dictionary(expected.enumerated().map { ($1[0], $0) }) { first, _ in first }
            let actual = report.names
                .sorted { (places[$0] ?? .max, $0) < (places[$1] ?? .max, $1) }
                .map { [$0, report.results[$0]?.rawValue ?? ""] }
            try expectEqual(rows: actual, expected, what: "How the tests went", header: table.header)
        }
        try registry.define("the report of {string} mentions {string}") { world, context in
            let report = try world.needed(world.report, from: "When its tests are run")
            guard case let .string(test) = context.arguments[0], case let .string(text) = context.arguments[1] else {
                throw StepFailure("{string} gives a string.")
            }
            try expect(report.names.contains(test), "There is no test \(test). There is: \(report.names)")
            let issues = report.issues[test] ?? []
            try expect(
                issues.contains { $0.contains(text) },
                "No issue of \(test) mentions \"\(text)\". Its issues:\n\(issues.joined(separator: "\n"))"
            )
        }
        try registry.define("{string} reports {int} issue") { world, context in
            let report = try world.needed(world.report, from: "When its tests are run")
            guard case let .string(test) = context.arguments[0], case let .int(count) = context.arguments[1] else {
                throw StepFailure("{string} gives a string, and {int} a number.")
            }
            try expectEqual(report.issues[test]?.count ?? 0, count, what: "The number of issues of \(test)")
        }
        try registry.define("the run stops, and says:") { world, context in
            let report = try world.needed(world.report, from: "When its tests are run")
            let text = try context.docString().content
            try expect(report.stopped, "The run didn't stop: every test had its turn.")
            try expect(report.errors.contains(text), "The run stopped, but said:\n\(report.errors)")
        }
        try registry.define("the tests print:") { world, context in
            let report = try world.needed(world.report, from: "When its tests are run")
            let expected = try context.docString().content
            // Swift Testing writes its own lines too, each with a sign in front. Those the tests print start with "> ".
            let printed = report.output.split(separator: "\n").filter { $0.hasPrefix("> ") }.joined(separator: "\n")
            try expectEqual(printed, expected, what: "What the tests print")
        }
    }
}
