import Foundation
import Testing

/// A `@wip` or `@undecided` tag says that something is open, so the issue that will close it has to be one click away.
struct OpenScenarioTests {
    @Test
    func everyOpenScenarioLinksToItsIssue() throws {
        let features = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Features")
        let files = try FileManager.default.subpathsOfDirectory(atPath: features.path)
            .filter { $0.hasSuffix(".feature") }
        #expect(!files.isEmpty, "No features found in \(features.path)")

        for file in files {
            let text = try String(contentsOf: features.appendingPathComponent(file), encoding: .utf8)
            // The tags and comments since the last line that is neither.
            var above: [String] = []
            // What closes the doc string being read. An attribute in the code of one isn't a tag.
            var docStringEnd: String?
            for (index, rawLine) in text.components(separatedBy: "\n").enumerated() {
                let line = rawLine.trimmingCharacters(in: .whitespaces)
                if let end = docStringEnd {
                    docStringEnd = line == end ? nil : end
                    continue
                }
                docStringEnd = ["\"\"\"", "```"].first { line.hasPrefix($0) }
                guard line.hasPrefix("#") || line.hasPrefix("@") else {
                    above = []
                    continue
                }
                above.append(line)
                let tags = line.hasPrefix("@") ? line.components(separatedBy: " ") : []
                guard tags.contains("@wip") || tags.contains("@undecided") else { continue }
                let hasLink = above.contains { $0.contains("/issues/") }
                #expect(hasLink, "\(file):\(index + 1) has no issue link above its tag")
            }
        }
    }
}
