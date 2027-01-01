Feature: Tests that are written for you

  The attribute @IdempotencyTests goes on a group of tests, next to @Suite. For each function in it that is marked @Idempotent, it
  writes a test that calls the function twice and compares the two results. The name of the test is the function's, after
  testIdempotencyOf.

  Rule: Each @Idempotent function that can be called with no arguments gets a test

    Scenario: The functions marked @Idempotent get a test each, and one marked @NonIdempotent or not at all gets none
      Given the Swift file:
        """swift
        @Suite @IdempotencyTests
        struct Checks {
            @Idempotent func status() -> Int { 200 }
            @Idempotent func fetch() async throws -> String { "ready" }
            @NonIdempotent func send() -> Int { 1 }
            func unmarked() -> Int { 1 }
        }
        """
      When its tests are run
      Then the results are:
        | test                        | result |
        | testIdempotencyOfStatus()   | passed |
        | testIdempotencyOfFetch()    | passed |

    Scenario: A function whose parameters can all be left out gets a test
      Given the Swift file:
        """swift
        @Suite @IdempotencyTests
        struct Checks {
            @Idempotent func status(verbose: Bool = false) -> Int { 200 }
            @Idempotent func total(_ amounts: Int...) -> Int { amounts.reduce(0, +) }
        }
        """
      When its tests are run
      Then the results are:
        | test                      | result |
        | testIdempotencyOfStatus() | passed |
        | testIdempotencyOfTotal()  | passed |

  Rule: A function that gives another result the second time fails its own test, and no other

    Scenario: The test of a counter fails, whether or not the counter is async, and the test beside them passes
      Given the Swift file:
        """swift
        @Suite @IdempotencyTests
        final class Checks {
            var count = 0
            @Idempotent func next() -> Int { count += 1; return count }
            @Idempotent func nextAsync() async -> Int { count += 1; return count }
            @Idempotent func status() -> Int { 200 }
        }
        """
      When its tests are run
      Then the results are:
        | test                         | result |
        | testIdempotencyOfNext()      | failed |
        | testIdempotencyOfNextAsync() | failed |
        | testIdempotencyOfStatus()    | passed |

    Scenario: The test of a function that throws the second time fails with that error
      Given the Swift file:
        """swift
        struct AlreadyDone: Error {}

        @Suite @IdempotencyTests
        final class Checks {
            var isDone = false
            @Idempotent func finish() throws -> Bool {
                if isDone { throw AlreadyDone() }
                isDone = true
                return true
            }
        }
        """
      When its tests are run
      Then the results are:
        | test                      | result |
        | testIdempotencyOfFinish() | failed |
      And the report of "testIdempotencyOfFinish()" mentions "AlreadyDone"

  Rule: A function that needs an argument gets no test, and the compiler says so

    Scenario: The warning is at the function that needs an argument, and there is none for the function beside it
      Given the Swift file:
        """swift
        @Suite @IdempotencyTests
        struct Checks {
            @Idempotent func status() -> Int { 200 }
            @Idempotent func charge(amount: Int) -> Int { amount }
        }
        """
      When it is compiled
      Then it compiles, with these warnings:
        | at                                                     | mentions                       |
        | @Idempotent func charge(amount: Int) -> Int { amount } | generated no test for `charge` |

    Scenario: A function that needs an argument gets no test, and the function beside it still gets one
      Given the Swift file:
        """swift
        @Suite @IdempotencyTests
        struct Checks {
            @Idempotent func status() -> Int { 200 }
            @Idempotent func charge(amount: Int) -> Int { amount }
        }
        """
      When its tests are run
      Then the results are:
        | test                      | result |
        | testIdempotencyOfStatus() | passed |

    Scenario: A group with no @Idempotent function gets a warning
      Given the Swift file:
        """swift
        @Suite @IdempotencyTests
        struct Checks {
            func status() -> Int { 200 }
        }
        """
      When it is compiled
      Then it compiles, with these warnings:
        | at                       | mentions                                                            |
        | @Suite @IdempotencyTests | generated no tests: this type has no @Idempotent functions |

  Rule: @Idempotent counts however it is written

    # `@SwiftIdempotency.Idempotent` is the same attribute, with its module in front. Today only status gets a test, and
    # nothing says so.
    # https://github.com/Joseph-Cursio/SwiftIdempotency/issues/40
    @wip
    Scenario: A function marked @SwiftIdempotency.Idempotent gets a test
      Given the Swift file:
        """swift
        @Suite @IdempotencyTests
        struct Checks {
            @Idempotent func status() -> Int { 200 }
            @SwiftIdempotency.Idempotent func version() -> Int { 1 }
        }
        """
      When its tests are run
      Then the results are:
        | test                       | result |
        | testIdempotencyOfStatus()  | passed |
        | testIdempotencyOfVersion() | passed |

  Rule: A function inside #if gets no test

    # The macro sees `#if` as one piece and doesn't look inside. Should it write a test for what is there?
    # https://github.com/Joseph-Cursio/SwiftIdempotency/issues/47
    @undecided
    Scenario: A function inside #if gets no test, and the one beside it does
      Given the Swift file:
        """swift
        @Suite @IdempotencyTests
        struct Checks {
            @Idempotent func status() -> Int { 200 }
            #if os(macOS)
            @Idempotent func version() -> Int { 1 }
            #endif
        }
        """
      When its tests are run
      Then the results are:
        | test                      | result |
        | testIdempotencyOfStatus() | passed |

    # Someone who reads the code would think that version() is tested. If it gets no test, should a warning say so?
    # https://github.com/Joseph-Cursio/SwiftIdempotency/issues/47
    @undecided
    Scenario: Nothing says that a function inside #if was left out
      Given the Swift file:
        """swift
        @Suite @IdempotencyTests
        struct Checks {
            @Idempotent func status() -> Int { 200 }
            #if os(macOS)
            @Idempotent func version() -> Int { 1 }
            #endif
        }
        """
      When it is compiled
      Then it compiles without a warning

  Rule: A function that returns nothing, is static or is on the main actor gets a test that compiles

    # The reference shows flushCaches() as an example, and it returns nothing. Today the test that is written for it
    # compares two results that can't be compared, so none of the file's tests can run.
    # https://github.com/Joseph-Cursio/SwiftIdempotency/issues/45
    @wip
    Scenario: A function that returns nothing gets a test, which passes if the second call doesn't throw
      Given the Swift file:
        """swift
        @Suite @IdempotencyTests
        struct Checks {
            @Idempotent func flushCaches() async throws {}
        }
        """
      When its tests are run
      Then the results are:
        | test                           | result |
        | testIdempotencyOfFlushCaches() | passed |

    # Today the test calls `version()` as if it weren't static, and `refresh()` from outside the main actor. Neither
    # compiles, so none of the file's tests can run.
    # https://github.com/Joseph-Cursio/SwiftIdempotency/issues/46
    @wip
    Scenario Outline: A function declared as <declaration> gets a test, which passes
      Given the Swift file:
        """swift
        @Suite @IdempotencyTests
        struct Checks {
            @Idempotent <declaration> -> Int { 1 }
        }
        """
      When its tests are run
      Then the results are:
        | test   | result |
        | <test> | passed |

      Examples:
        | declaration               | test                       |
        | static func version()     | testIdempotencyOfVersion() |
        | @MainActor func refresh() | testIdempotencyOfRefresh() |
