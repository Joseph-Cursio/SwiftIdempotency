Feature: Marking what happens when a function is called again

  Seven attributes say what calling a function again does. @Idempotent, for example, says that a second call changes
  nothing more. They are notes: people read them, and so do tools such as SwiftProjectLint, a separate program. What the
  tools do with them is described in their own projects. @Idempotent is also read by @IdempotencyTests, which has a
  feature of its own.

  Rule: An attribute changes nothing about the function it is on

    Scenario: Functions with each of the seven attributes compile and still do what they did
      Given the Swift file:
        """swift
        @Idempotent func setPaid() { print("paid") }
        @NonIdempotent func sendEmail() { print("sent") }
        @Observational func log() { print("logged") }
        @Pure func double(_ number: Int) -> Int { number * 2 }
        @ExternallyIdempotent(by: "key") func charge(key: String) { print("charged", key) }
        @EffectUnknown func settle() { print("settled") }
        @ClockDeterministic func refresh() async { print("refreshed") }

        setPaid()
        sendEmail()
        log()
        print(double(4))
        charge(key: "evt_1")
        settle()
        await refresh()
        """
      When it is run
      Then it prints:
        """
        paid
        sent
        logged
        8
        charged evt_1
        settled
        refreshed
        """

    # Saying it wrongly isn't noticed here. It takes a tool that reads the code of sendEmail.
    Scenario: A function that isn't safe to repeat can be marked as if it were
      Given the Swift file:
        """swift
        @NonIdempotent func sendEmail() {}

        @Idempotent func welcome() { sendEmail() }
        """
      When it is compiled
      Then it compiles without a warning

  Rule: An attribute goes on a declaration, so a route's closure needs a function of its own

    Scenario: An attribute on a closure is refused
      Given the Swift file:
        """swift
        func post(_ path: String, _ handler: () -> Void) {}

        func routes() {
            post("charge") { @Idempotent in }
        }
        """
      When it is compiled
      Then it doesn't compile, with these errors:
        | at                                | mentions                                            |
        | post("charge") { @Idempotent in } | attribute @Idempotent is not supported on a closure |

    Scenario: The same attribute on a function that the closure calls is accepted
      Given the Swift file:
        """swift
        func post(_ path: String, _ handler: () -> Void) {}

        @Idempotent func charge() {}

        func routes() {
            post("charge") { charge() }
        }
        """
      When it is compiled
      Then it compiles without a warning
