Feature: Counting what a handler does

  Many handlers return nothing useful, so their result can't show that they sent an email twice. assertIdempotentEffects
  watches what they do instead. You write a stand-in for the mail server or the database, called a recorder, which counts
  each thing the handler does to it. The handler then runs twice, and the second run must add nothing.

  The tests here ask for .issueRecord, so that a failure fails only its own test. What happens without it is in
  what_a_failure_does.feature.

  Rule: What the first run does is fine, and anything the second run adds is a failure

    Scenario: A handler that checks before it sends passes, and one that always sends fails
      Given the Swift file:
        """swift
        final class Mail: IdempotentEffectRecorder {
            var sent: [String] = []
            var effectCount: Int { sent.count }
        }

        struct Checks {
            let mail = Mail()

            @Test func sendsOnce() async {
                await assertIdempotentEffects(recorders: [mail], failureMode: .issueRecord) {
                    if !mail.sent.contains("order 1") { mail.sent.append("order 1") }
                }
            }
            @Test func sendsEachTime() async {
                await assertIdempotentEffects(recorders: [mail], failureMode: .issueRecord) {
                    mail.sent.append("order 1")
                }
            }
        }
        """
      When its tests are run
      Then the results are:
        | test            | result |
        | sendsOnce()     | passed |
        | sendsEachTime() | failed |

    Scenario: What was there before the handler ran doesn't count
      Given the Swift file:
        """swift
        final class Mail: IdempotentEffectRecorder {
            var effectCount = 0
        }

        @Test func mailWasSentEarlier() async {
            let mail = Mail()
            mail.effectCount = 7
            await assertIdempotentEffects(recorders: [mail], failureMode: .issueRecord) {
                mail.effectCount = 8
            }
        }
        """
      When its tests are run
      Then the results are:
        | test                 | result |
        | mailWasSentEarlier() | passed |

  Rule: Every recorder is compared, and the report names the one that changed and its counts

    Scenario: A handler that saves once, sends twice and logs twice is reported for the mail and the log
      Given the Swift file:
        """swift
        final class Orders: IdempotentEffectRecorder { var effectCount = 0 }
        final class Mail: IdempotentEffectRecorder { var effectCount = 0 }
        final class Log: IdempotentEffectRecorder { var effectCount = 0 }

        @Test func placeOrder() async {
            let mail = Mail()
            let orders = Orders()
            let log = Log()
            await assertIdempotentEffects(recorders: [mail, orders, log], failureMode: .issueRecord) {
                orders.effectCount = 1
                mail.effectCount += 1
                log.effectCount += 1
            }
        }
        """
      When its tests are run
      Then the results are:
        | test         | result |
        | placeOrder() | failed |
      And "placeOrder()" reports 2 issue
      And the report of "placeOrder()" mentions "Recorder Mail snapshot changed across the second invocation"
      And the report of "placeOrder()" mentions "Recorder Log snapshot changed across the second invocation"
      And the report of "placeOrder()" mentions "after first invocation:     1"
      And the report of "placeOrder()" mentions "after second invocation:    2"

  Rule: A recorder can compare more than a count

    # Deleting a row and writing it again leaves one row, so a count sees no difference. Someone who watches the table does.
    Scenario: A retry that deletes a row and writes it again passes by count, and fails by the list of calls
      Given the Swift file:
        """swift
        class Table {
            var rows: Set<String> = []
            var calls: [String] = []
            var effectCount: Int { rows.count }

            func replace(_ row: String) {
                rows.remove(row)
                rows.insert(row)
                calls += ["delete \(row)", "insert \(row)"]
            }
        }
        final class CountedTable: Table, IdempotentEffectRecorder {}
        final class LoggedTable: Table, IdempotentEffectRecorder {
            func snapshot() -> [String] { calls }
        }

        @Test func byCount() async {
            let table = CountedTable()
            await assertIdempotentEffects(recorders: [table], failureMode: .issueRecord) { table.replace("order 1") }
        }
        @Test func byCalls() async {
            let table = LoggedTable()
            await assertIdempotentEffects(recorders: [table], failureMode: .issueRecord) { table.replace("order 1") }
        }
        """
      When its tests are run
      Then the results are:
        | test      | result |
        | byCount() | passed |
        | byCalls() | failed |

  Rule: An error in the second run fails the test, so a test of a handler that refuses a repeat has to catch it

    Scenario: A handler that throws the second time fails, and passes once the test catches the error
      Given the Swift file:
        """swift
        struct Duplicate: Error {}

        final class Users: IdempotentEffectRecorder {
            var names: [String] = []
            var effectCount: Int { names.count }
            func add(_ name: String) throws {
                if names.contains(name) { throw Duplicate() }
                names.append(name)
            }
        }

        @Test func notCaught() async throws {
            let users = Users()
            try await assertIdempotentEffects(recorders: [users], failureMode: .issueRecord) {
                try users.add("alice")
            }
        }
        @Test func caught() async {
            let users = Users()
            await assertIdempotentEffects(recorders: [users], failureMode: .issueRecord) {
                do { try users.add("alice") } catch {}
            }
        }
        """
      When its tests are run
      Then the results are:
        | test        | result |
        | notCaught() | failed |
        | caught()    | passed |
      And the report of "notCaught()" mentions "Duplicate"
