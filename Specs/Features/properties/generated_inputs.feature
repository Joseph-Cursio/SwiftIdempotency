Feature: Checking many inputs, and finding the smallest that fails

  A function can be safe to repeat for the input in its test and not for another. The SwiftIdempotencyPropertyBased
  product tries many inputs, which a generator from the swift-property-based package makes up. When one fails, it looks
  for a smaller one that fails too, because that is easier to understand.

  Rule: Each input is given to the function twice, for 100 inputs unless you say otherwise

    Scenario: A hundred inputs make two hundred calls, and ten make twenty
      Given the Swift file:
        """swift
        @Test func counts() async {
            var calls = 0
            await assertIdempotentProperty(over: Gen<Int>.int(in: 0 ... 1_000)) { number in
                calls += 1
                return number
            }
            print("> calls: \(calls)")
            calls = 0
            await assertIdempotentProperty(over: Gen<Int>.int(in: 0 ... 1_000), count: 10) { number in
                calls += 1
                return number
            }
            print("> calls: \(calls)")
        }
        """
      When its tests are run
      Then the results are:
        | test     | result |
        | counts() | passed |
      And the tests print:
        """
        > calls: 200
        > calls: 20
        """

  Rule: A failure fails its own test, and names the smallest input that fails

    Scenario: A function that goes wrong above 100 is reported with 101, which one input chosen by hand can miss
      Given the Swift file:
        """swift
        @Suite(.serialized) struct Checks {
            func handle(_ amount: Int) -> String {
                amount > 100 ? "receipt \(UUID())" : "no receipt needed"
            }
            @Test func oneAmount() {
                _ = #assertIdempotent { handle(50) }
            }
            @Test func manyAmounts() async {
                await assertIdempotentProperty(over: Gen<Int>.int(in: 0 ... 1_000)) { handle($0) }
            }
            @Test func runsAfterwards() {}
        }
        """
      When its tests are run
      Then the results are:
        | test             | result |
        | oneAmount()      | passed |
        | manyAmounts()    | failed |
        | runsAfterwards() | passed |
      And the report of "manyAmounts()" mentions "with input 101."

    Scenario: An error fails the test, and is reported with the smallest input that gives it
      Given the Swift file:
        """swift
        struct TooMuch: Error {}

        @Test func charge() async {
            await assertIdempotentProperty(over: Gen<Int>.int(in: 0 ... 1_000)) { amount in
                if amount > 100 { throw TooMuch() }
                return amount
            }
        }
        """
      When its tests are run
      Then the results are:
        | test     | result |
        | charge() | failed |
      And the report of "charge()" mentions "TooMuch"
      And the report of "charge()" mentions "with input 101."

  Rule: A failure can be run again from the seed in its report

    Scenario: The report says which seed to add to the test
      Given the Swift file:
        """swift
        @Test func manyAmounts() async {
            await assertIdempotentProperty(over: Gen<Int>.int(in: 0 ... 1_000)) { _ in UUID() }
        }
        """
      When its tests are run
      Then the results are:
        | test          | result |
        | manyAmounts() | failed |
      And the report of "manyAmounts()" mentions "Add `.fixedSeed("

    Scenario: A failing test with that seed starts from the same input each time, and another seed gives another
      Given the Swift file:
        """swift
        @Suite(.serialized) final class Checks {
            nonisolated(unsafe) static var firstInputs: [Int] = []

            func check() async {
                var inputs: [Int] = []
                await assertIdempotentProperty(over: Gen<Int>.int(in: 0 ... 1_000_000)) { number in
                    inputs.append(number)
                    return UUID()
                }
                Self.firstInputs.append(inputs[0])
            }
            @Test(.fixedSeed("om0xlkb+dl7HpPp9VGwyDaJLu+Kgj1UBYZZVB8GVsMo="))
            func once() async { await check() }

            @Test(.fixedSeed("om0xlkb+dl7HpPp9VGwyDaJLu+Kgj1UBYZZVB8GVsMo="))
            func again() async { await check() }

            @Test(.fixedSeed("UjDzhVB8zAPv1EwdKNj87goNLYvbsZyBv6kxbqOG+Tc="))
            func withAnotherSeed() async { await check() }

            @Test func compareThem() {
                print("> again: \(Self.firstInputs[0] == Self.firstInputs[1])")
                print("> with another seed: \(Self.firstInputs[0] == Self.firstInputs[2])")
            }
        }
        """
      When its tests are run
      Then the results are:
        | test              | result |
        | once()            | failed |
        | again()           | failed |
        | withAnotherSeed() | failed |
        | compareThem()     | passed |
      And the tests print:
        """
        > again: true
        > with another seed: false
        """

  Rule: A list of actions can be tried too, and the report gives the shortest list that fails

    Scenario: A handler that forgets one customer is reported with that customer alone
      Given the Swift file:
        """swift
        final class Users: IdempotentEffectRecorder {
            var ids: [Int] = []
            var effectCount: Int { ids.count }
        }

        @Test func addUsers() async {
            await assertIdempotentEffectsProperty(over: Gen<Int>.int(in: 0 ... 5).array(of: 0 ... 8)) {
                let users = Users()
                return (recorders: [users], apply: { id in
                    if id == 3 || !users.ids.contains(id) { users.ids.append(id) }
                })
            }
        }
        @Test func addUsersOnce() async {
            await assertIdempotentEffectsProperty(over: Gen<Int>.int(in: 0 ... 5).array(of: 0 ... 8)) {
                let users = Users()
                return (recorders: [users], apply: { id in
                    if !users.ids.contains(id) { users.ids.append(id) }
                })
            }
        }
        """
      When its tests are run
      Then the results are:
        | test           | result |
        | addUsers()     | failed |
        | addUsersOnce() | passed |
      And the report of "addUsers()" mentions "with input [3]."
