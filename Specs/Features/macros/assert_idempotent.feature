Feature: Comparing the results of two runs

  #assertIdempotent { ... } goes inside a test. It runs the code between the braces twice, and the test carries on if both
  runs give equal results. It sees the result and nothing else: what it misses is in a feature of its own, and so is what
  happens to the other tests when it fails.

  Rule: The code runs twice, and the test gets the first result

    Scenario: The result is the one that the first run gave
      Given the Swift file:
        """swift
        struct Answer: Equatable {
            let status: Int
            let run: Int
            static func == (one: Answer, other: Answer) -> Bool { one.status == other.status }
        }

        var runs = 0
        let answer = #assertIdempotent { () -> Answer in
            runs += 1
            return Answer(status: 200, run: runs)
        }
        print("run \(answer.run) of \(runs)")
        """
      When it is run
      Then it prints:
        """
        run 1 of 2
        """

    Scenario: Code that waits, code that throws, and code that does neither can all be checked
      Given the Swift file:
        """swift
        func status() -> Int { 200 }
        func parse() throws -> Int { 201 }
        func fetch() async -> Int { 202 }
        func charge() async throws -> Int { 203 }

        print(#assertIdempotent { status() })
        print(try #assertIdempotent { try parse() })
        print(await #assertIdempotent { await fetch() })
        print(try await #assertIdempotent { try await charge() })
        """
      When it is run
      Then it prints:
        """
        200
        201
        202
        203
        """

  Rule: The two results are compared with ==, so they need one

    # A failed check stops the run today. It should fail only its own test, and then the last row here and in the next
    # scenario says failed.
    # https://github.com/Joseph-Cursio/SwiftIdempotency/issues/44
    Scenario: A handler that gives a new receipt number each time is caught, and one that keeps it isn't
      Given the Swift file:
        """swift
        struct Receipt: Equatable { let number: UUID }

        @Suite(.serialized) struct Checks {
            let number = UUID()

            @Test func keepsItsNumber() {
                _ = #assertIdempotent { Receipt(number: number) }
            }
            @Test func makesANewNumber() {
                _ = #assertIdempotent { Receipt(number: UUID()) }
            }
        }
        """
      When its tests are run
      Then the results are:
        | test              | result          |
        | keepsItsNumber()  | passed          |
        | makesANewNumber() | stopped the run |

    Scenario: A handler that waits, and then gives a new receipt number each time, is caught, and one that keeps it isn't
      Given the Swift file:
        """swift
        struct Receipt: Equatable { let number: UUID }

        @Suite(.serialized) struct Checks {
            let number = UUID()

            func charge(_ number: UUID) async -> Receipt {
                await Task.yield() // as it would for a payment service
                return Receipt(number: number)
            }
            @Test func keepsItsNumber() async {
                _ = await #assertIdempotent { await charge(number) }
            }
            @Test func makesANewNumber() async {
                _ = await #assertIdempotent { await charge(UUID()) }
            }
        }
        """
      When its tests are run
      Then the results are:
        | test              | result          |
        | keepsItsNumber()  | passed          |
        | makesANewNumber() | stopped the run |

    Scenario Outline: Code that returns <what> doesn't compile
      Given the Swift file:
        """swift
        func handle() -> <type> { <value> }

        func check() {
            _ = #assertIdempotent { handle() }
        }
        """
      When it is compiled
      Then it doesn't compile, with these errors:
        | at                                 | mentions                                     |
        | _ = #assertIdempotent { handle() } | type '<type>' cannot conform to 'Equatable' |

      Examples: Nothing, and a pair, which Swift can compare but doesn't count as a type with ==
        | what    | type       | value    |
        | nothing | ()         | ()       |
        | a pair  | (Int, Int) | (200, 1) |

  Rule: An error in the second run fails the test, though the first run went well

    Scenario: A handler that refuses the second call fails the test with its own error
      Given the Swift file:
        """swift
        struct AlreadyCharged: Error {}

        @Test func charge() throws {
            var isCharged = false
            _ = try #assertIdempotent { () throws -> Bool in
                if isCharged { throw AlreadyCharged() }
                isCharged = true
                return true
            }
        }
        """
      When its tests are run
      Then the results are:
        | test     | result |
        | charge() | failed |
      And the report of "charge()" mentions "AlreadyCharged"

  Rule: The code is written in braces at the call

    Scenario: A closure that was stored first is refused
      Given the Swift file:
        """swift
        func check() {
            let handler = { 200 }
            _ = #assertIdempotent(handler)
        }
        """
      When it is compiled
      Then it doesn't compile, with these errors:
        | at                             | mentions                                        |
        | _ = #assertIdempotent(handler) | #assertIdempotent requires a closure literal argument |
        | _ = #assertIdempotent(handler) | cannot convert value of type 'Never'            |
