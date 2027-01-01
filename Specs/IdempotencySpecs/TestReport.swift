import Foundation
import Gherkin

/// How each test of a scenario's file went, read from the record of events that Swift Testing writes as it runs them.
struct TestReport: Sendable {
    /// How a test went, in the words the features use.
    enum Result: String, Sendable {
        case failed
        case neverRan = "never ran"
        case passed
        case stoppedTheRun = "stopped the run"
    }

    /// The names of the tests, with their parentheses, in the order Swift Testing lists them.
    private(set) var names: [String] = []
    /// How each went.
    private(set) var results: [String: Result] = [:]
    /// Every failure each reported, one string for each. A known issue isn't a failure.
    private(set) var issues: [String: [String]] = [:]
    /// What the run wrote to its standard error, where a crash says why.
    let errors: String
    /// What the tests printed.
    let output: String
    /// Whether the process ended before the run did.
    let stopped: Bool

    /// Reads `events`, one JSON object to a line, of a run that ended as `program` did.
    init(events: String, program: ProgramResult) throws {
        errors = program.errors
        output = program.output
        var nameOfTest: [String: String] = [:]
        var hasEnded = false
        for line in events.split(separator: "\n") {
            let record = try JSONDecoder().decode(EventRecord.self, from: Data(line.utf8)).payload
            if record.kind == "function", let id = record.id, let name = record.name {
                nameOfTest[id] = name
                names.append(name)
                results[name] = .neverRan
            }
            hasEnded = hasEnded || record.kind == "runEnded"
            guard let name = record.testID.flatMap({ nameOfTest[$0] }) else { continue }
            switch record.kind {
            case "testStarted":
                results[name] = .stoppedTheRun

            case "issueRecorded" where record.issue?.isKnown != true:
                issues[name, default: []].append((record.messages ?? []).map(\.text).joined(separator: "\n"))

            case "testEnded":
                results[name] = issues[name] == nil ? .passed : .failed

            default:
                break
            }
        }
        stopped = !hasEnded
        try expect(!names.isEmpty, "Swift Testing found no test in the file.\n\(program.errors)")
    }
}
