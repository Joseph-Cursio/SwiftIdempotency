Feature: What a passing check doesn't tell you

  Each check looks at one thing, and a handler can repeat its work where that check doesn't look. These scenarios show
  handlers that do something twice and pass, so that nobody relies on a check for more than it does.

  Rule: #assertIdempotent and the tests that are written for you see only what a function returns

    Scenario: A handler that sends two emails and returns true both times passes, until its emails are counted
      Given the Swift file:
        """swift
        final class Mail: IdempotentEffectRecorder { var effectCount = 0 }

        @Suite @IdempotencyTests
        struct Checks {
            let mail = Mail()

            @Idempotent func welcome() -> Bool {
                mail.effectCount += 1
                return true
            }
            @Test func byResult() {
                _ = #assertIdempotent { welcome() }
            }
            @Test func byEmails() async {
                await assertIdempotentEffects(recorders: [mail], failureMode: .issueRecord) { _ = welcome() }
            }
        }
        """
      When its tests are run
      Then the results are:
        | test                       | result |
        | testIdempotencyOfWelcome() | passed |
        | byResult()                 | passed |
        | byEmails()                 | failed |

  Rule: #assertIdempotent compares which SwiftData model comes back, and not what is in it

    # The page about SwiftData says that a model can't be returned here, and that you copy what matters into a struct.
    # It can be returned, and then a change in it goes unseen. Should the docs say so, or should a model be refused?
    # https://github.com/Joseph-Cursio/SwiftIdempotency/issues/51
    @undecided
    Scenario: A handler that adds a play to a song each time and returns the song passes
      Given the Swift file:
        """swift
        import SwiftData

        @Model
        final class Song {
            var plays = 0
            init() {}
        }

        @Test func play() {
            let song = Song()
            _ = #assertIdempotent { () -> Song in
                song.plays += 1
                return song
            }
            print("> plays: \(song.plays)")
        }
        """
      When its tests are run
      Then the results are:
        | test   | result |
        | play() | passed |
      And the tests print:
        """
        > plays: 2
        """

  Rule: assertIdempotentEffects sees only what its recorders count

    Scenario: A handler that sends two emails passes if only its orders are counted, or nothing is
      Given the Swift file:
        """swift
        final class Mail: IdempotentEffectRecorder { var effectCount = 0 }
        final class Orders: IdempotentEffectRecorder { var effectCount = 0 }

        struct Checks {
            let mail = Mail()
            let orders = Orders()

            func placeOrder() {
                orders.effectCount = 1
                mail.effectCount += 1
            }
            @Test func countsOrders() async {
                await assertIdempotentEffects(recorders: [orders], failureMode: .issueRecord) { placeOrder() }
            }
            @Test func countsNothing() async {
                await assertIdempotentEffects(recorders: [], failureMode: .issueRecord) { placeOrder() }
            }
            @Test func countsBoth() async {
                await assertIdempotentEffects(recorders: [orders, mail], failureMode: .issueRecord) { placeOrder() }
            }
        }
        """
      When its tests are run
      Then the results are:
        | test            | result |
        | countsOrders()  | passed |
        | countsNothing() | passed |
        | countsBoth()    | failed |

  Rule: The second run starts after the first has ended, and is compared as soon as it ends

    # A webhook can be delivered again while the first delivery is still being handled. Both then look whether the order
    # was charged, both see that it wasn't, and both charge it. REFERENCE.md says that the checks don't look for this.
    # The tutorial doesn't, and the handler it ends with has this fault.
    # https://github.com/Joseph-Cursio/SwiftIdempotency/issues/43
    Scenario: A handler that charges twice when two deliveries overlap passes, as the check never overlaps them
      Given the Swift file:
        """swift
        actor Payments {
            let charges = Charges()

            func handle(_ event: String) async {
                let isCharged = charges.events.contains(event)
                try? await Task.sleep(for: .milliseconds(300)) // the time a database takes to answer
                if !isCharged { charges.events.append(event) }
            }
        }
        final class Charges: IdempotentEffectRecorder, @unchecked Sendable {
            var events: [String] = []
            var effectCount: Int { events.count }
        }

        @Test func oneAfterTheOther() async {
            let payments = Payments()
            await assertIdempotentEffects(recorders: [payments.charges], failureMode: .issueRecord) {
                await payments.handle("evt_1")
            }
        }
        @Test func bothAtOnce() async {
            let payments = Payments()
            async let first: Void = payments.handle("evt_1")
            async let second: Void = payments.handle("evt_1")
            _ = await (first, second)
            #expect(payments.charges.events == ["evt_1"])
        }
        """
      When its tests are run
      Then the results are:
        | test               | result |
        | oneAfterTheOther() | passed |
        | bothAtOnce()       | failed |
      And the report of "bothAtOnce()" mentions '["evt_1", "evt_1"]'

    Scenario: A handler that starts sending an email and doesn't wait for it passes, and two emails are sent
      Given the Swift file:
        """swift
        final class Mail: IdempotentEffectRecorder, @unchecked Sendable {
            let lock = NSLock()
            var count = 0
            var effectCount: Int { lock.withLock { count } }
            func send() { lock.withLock { count += 1 } }
        }

        @Test func welcome() async throws {
            let mail = Mail()
            await assertIdempotentEffects(recorders: [mail], failureMode: .issueRecord) {
                Task {
                    try await Task.sleep(for: .milliseconds(300)) // the time a mail server takes to answer
                    mail.send()
                }
            }
            try await Task.sleep(for: .seconds(1))
            print("> emails: \(mail.effectCount)")
        }
        """
      When its tests are run
      Then the results are:
        | test      | result |
        | welcome() | passed |
      And the tests print:
        """
        > emails: 2
        """
