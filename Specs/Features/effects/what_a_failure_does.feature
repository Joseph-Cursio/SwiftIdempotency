Feature: What a failed check does to the other tests

  A failed check should cost one test. Some of these checks stop the whole run instead: the process that runs the
  tests ends, and the tests in it that hadn't finished give no result. The tests here run one after the other, so that it
  is plain which those are.

  Rule: A failed #assertIdempotent fails its own test only

    # Today it stops the run: makesANumber() is the last thing that happens, and runsAfterwards() never runs. The docs say
    # that it does.
    # https://github.com/Joseph-Cursio/SwiftIdempotency/issues/44
    @wip
    Scenario: The test after a failed #assertIdempotent still runs
      Given the Swift file:
        """swift
        @Suite(.serialized) struct Checks {
            @Test func makesANumber() { _ = #assertIdempotent { UUID() } }
            @Test func runsAfterwards() {}
        }
        """
      When its tests are run
      Then the results are:
        | test             | result |
        | makesANumber()   | failed |
        | runsAfterwards() | passed |

    # The reference says that this works. Today it stops the run as if withKnownIssue weren't there.
    # https://github.com/Joseph-Cursio/SwiftIdempotency/issues/44
    @wip
    Scenario: A failed #assertIdempotent inside withKnownIssue doesn't fail the test
      Given the Swift file:
        """swift
        @Suite(.serialized) struct Checks {
            @Test func isKnownToFail() {
                withKnownIssue { _ = #assertIdempotent { UUID() } }
            }
            @Test func runsAfterwards() {}
        }
        """
      When its tests are run
      Then the results are:
        | test             | result |
        | isKnownToFail()  | passed |
        | runsAfterwards() | passed |

  Rule: A failed assertIdempotentEffects stops the run, unless the test asks it to record an issue

    Scenario: By default the run stops, and the last thing it says is which recorder changed
      Given the Swift file:
        """swift
        final class Mail: IdempotentEffectRecorder { var effectCount = 0 }

        @Suite(.serialized) struct Checks {
            @Test func sendsEachTime() async {
                let mail = Mail()
                await assertIdempotentEffects(recorders: [mail]) { mail.effectCount += 1 }
            }
            @Test func runsAfterwards() {}
        }
        """
      When its tests are run
      Then the results are:
        | test             | result          |
        | sendsEachTime()  | stopped the run |
        | runsAfterwards() | never ran       |
      And the run stops, and says:
        """
        Recorder Mail snapshot changed across the second invocation.
            baseline (pre-body):        0
            after first invocation:     1
            after second invocation:    2
        """

    Scenario: With .issueRecord only its own test fails
      Given the Swift file:
        """swift
        final class Mail: IdempotentEffectRecorder { var effectCount = 0 }

        @Suite(.serialized) struct Checks {
            @Test func sendsEachTime() async {
                let mail = Mail()
                await assertIdempotentEffects(recorders: [mail], failureMode: .issueRecord) { mail.effectCount += 1 }
            }
            @Test func runsAfterwards() {}
        }
        """
      When its tests are run
      Then the results are:
        | test             | result |
        | sendsEachTime()  | failed |
        | runsAfterwards() | passed |
