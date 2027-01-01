import Foundation
import Testing

/// People copy the handler that TUTORIAL.md ends with, so its code is taken out of the page and run.
struct TutorialTests {
    /// A test that overlaps two deliveries. Its repository passes every call on to the tutorial's own, and answers
    /// late, as a database does. It also has the two steps of a handler that looks first and records later, so that
    /// such a handler fails here every time. The extension stands in for the steps that the tutorial's repository
    /// doesn't have. It can't be sure to notice a repository that looks and records under two locks with no wait
    /// between them.
    private static let overlap = """
        extension ChargeRepository {
            func chargeExists(chargeId: String) async throws -> Bool { fatalError("not in the tutorial") }
            func recordCharge(_ record: ChargeRecord) async throws { fatalError("not in the tutorial") }
            func recordChargeIfNew(_ record: ChargeRecord) async throws -> Bool { fatalError("not in the tutorial") }
        }
        final class SlowRepo: ChargeRepository {
            let repo = InMemoryChargeRepo()

            func chargeExists(chargeId: String) async throws -> Bool {
                let answer = try await repo.chargeExists(chargeId: chargeId)
                try await Task.sleep(for: .milliseconds(300))
                return answer
            }
            func recordCharge(_ record: ChargeRecord) async throws {
                try await repo.recordCharge(record)
            }
            func recordChargeIfNew(_ record: ChargeRecord) async throws -> Bool {
                let answer = try await repo.recordChargeIfNew(record)
                try await Task.sleep(for: .milliseconds(300))
                return answer
            }
        }
        @Test func overlappingDeliveries() async throws {
            let slow = SlowRepo()
            let handler = PaymentHandler(repo: slow)
            let event = PaymentIntent(id: "evt_1", amount: 250, customerId: "cus_1")
            let key = IdempotencyKey(fromAuditedString: event.id)
            async let first = handler.handle(event: event, idempotencyKey: key)
            async let second = handler.handle(event: event, idempotencyKey: key)
            _ = try await (first, second)
            #expect(slow.repo.charges.count == 1)
        }
        """

    @Test
    func theFinishedHandlerRecordsOneChargeWhenDeliveriesOverlap() async throws {
        let page = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("TUTORIAL.md"),
            encoding: .utf8
        )
        let parts = page.components(separatedBy: "### Fix the handler\n")
        try #require(parts.count == 2, "TUTORIAL.md has no section \"Fix the handler\"")
        let finished = Self.swiftBlocks(in: parts[1])
        // Step 1 has the types, which stay as they are, and then a first repository and handler, which don't.
        let types = try #require(Self.swiftBlocks(in: parts[0]).first { $0.contains("struct PaymentIntent") })
            .components(separatedBy: "// The repository we record into.")[0]
        let handler = try #require(finished.first { $0.contains("actor PaymentHandler") })
        let repo = try #require(finished.first { $0.contains("class InMemoryChargeRepo") })
        let tests = finished.filter { $0.hasPrefix("@Test") }

        // The tutorial's package is in Swift 5 mode.
        let source = ([types, handler, repo] + tests + [Self.overlap]).joined(separator: "\n")
        let report = try await UserCode(source: source, languageMode: "5").testReport()
        #expect(report.names.count == tests.count + 1)
        for name in report.names {
            #expect(report.results[name] == .passed, "\(name): \(report.issues[name] ?? [])")
        }
    }

    private static func swiftBlocks(in text: String) -> [String] {
        text.components(separatedBy: "```swift\n").dropFirst().map { $0.components(separatedBy: "\n```")[0] }
    }
}
