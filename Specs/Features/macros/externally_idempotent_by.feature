Feature: Naming the parameter that carries the key

  Writing @ExternallyIdempotent(by: "key") says that a function is safe to call again only if the caller passes the same key, and
  which parameter the key is. A tool that checks the callers relies on that name, so a wrong one would leave them
  unchecked without a word. The compiler therefore refuses a name that can't be right.

  Rule: The name is the label of a parameter, as a caller writes it

    Scenario Outline: by: "<by>" is accepted on charge(<parameters>)
      Given the Swift file:
        """swift
        @ExternallyIdempotent(by: "<by>")
        func charge(<parameters>) {}
        """
      When it is compiled
      Then it compiles without a warning

      Examples:
        | by  | parameters               |
        | key | amount: Int, key: String |
        | for | amount: Int, for key: String |

    Scenario Outline: by: "<by>" is refused on charge(<parameters>), as no caller writes that label
      Given the Swift file:
        """swift
        @ExternallyIdempotent(by: "<by>")
        func charge(<parameters>) {}
        """
      When it is compiled
      Then it doesn't compile, with these errors:
        | at                                | mentions                                            |
        | @ExternallyIdempotent(by: "<by>") | no parameter labelled "<by>" on this function — <labels> |

      Examples: A label that isn't there, and the labels that the message offers instead
        | by  | parameters                   | labels                                                    |
        | kye | amount: Int, key: String     | available parameter labels: "amount", "key"               |
        | key | amount: Int, for key: String | available parameter labels: "amount", "for"               |
        | key | _ key: String                | the annotated function has no externally-labelled parameters |

  Rule: The name can't reach inside a parameter, so a key inside an event has to become a parameter

    Scenario: by: "event.id" is refused
      Given the Swift file:
        """swift
        struct Event { let id: String }

        @ExternallyIdempotent(by: "event.id")
        func handle(event: Event) {}
        """
      When it is compiled
      Then it doesn't compile, with these errors:
        | at                                    | mentions                                           |
        | @ExternallyIdempotent(by: "event.id") | contains a dotted key path, which is not supported |

  Rule: The name is written out in quotes, so that a tool can read it

    Scenario Outline: by: <name> is refused
      Given the Swift file:
        """swift
        let label = "key"

        @ExternallyIdempotent(by: <name>)
        func charge(key: String) {}
        """
      When it is compiled
      Then it doesn't compile, with these errors:
        | at                                | mentions                  |
        | @ExternallyIdempotent(by: <name>) | requires a string literal |

      Examples: A constant, and a string that holds one
        | name       |
        | label      |
        | "\(label)" |

  Rule: A caller can't leave the key out

    # A default can only be one value for every call, or a new value for each. With the first, the second order looks like
    # a retry of the first. With the second, a retry looks like a new order.
    Scenario Outline: A key that is declared as <parameter> is refused, as a caller may leave it out
      Given the Swift file:
        """swift
        @ExternallyIdempotent(by: "key")
        func charge(amount: Int, <parameter>) {}
        """
      When it is compiled
      Then it doesn't compile, with these errors:
        | at                                       | mentions |
        | func charge(amount: Int, <parameter>) {} | <reason> |

      Examples:
        | parameter            | reason                                  |
        | key: String = "once" | has a default value                     |
        | key: String...       | is variadic, and so may be passed nothing |

    Scenario: Another parameter may have a default
      Given the Swift file:
        """swift
        @ExternallyIdempotent(by: "key")
        func charge(amount: Int = 1, key: String) {}
        """
      When it is compiled
      Then it compiles without a warning

  Rule: Without a name, nothing is checked

    Scenario: The attribute can be written without naming the key
      Given the Swift file:
        """swift
        @ExternallyIdempotent
        func charge(key: String = "once") {}

        @ExternallyIdempotent(by: "")
        func refund(key: String = "once") {}
        """
      When it is compiled
      Then it compiles without a warning

  Rule: The name is checked only on a function

    # The reference says that the name must be that of a real parameter, and the check looks only at functions. Should it
    # look at an init and a subscript too?
    # https://github.com/Joseph-Cursio/SwiftIdempotency/issues/49
    @undecided
    Scenario: A wrong name on an init is accepted
      Given the Swift file:
        """swift
        final class Charge {
            @ExternallyIdempotent(by: "kye")
            init(key: String) {}
        }
        """
      When it is compiled
      Then it compiles without a warning
