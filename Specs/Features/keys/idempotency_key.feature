Feature: What can be used as a retry key

  A service that takes payments or sends email often accepts a key with each request. Two requests with the same key
  count as one, so a retry is safe. That only works if the retry sends the same key. The common mistake is to make a
  new value for each request, such as UUID(). IdempotencyKey is a type for these keys that can't be made that way.

  Keys for Fluent and SwiftData models are in features of their own.

  Rule: A key is made from something that has an id, or from a string that you say you have checked

    Scenario: A key can be made from an order with an id, and from a string labelled as audited
      Given the Swift file:
        """swift
        struct Order: Identifiable { let id: Int }
        func charge(idempotencyKey: IdempotencyKey) {}

        func chargeTwice(_ order: Order) {
            charge(idempotencyKey: IdempotencyKey(fromEntity: order))
            charge(idempotencyKey: IdempotencyKey(fromAuditedString: "stripe-charge-2026-q2"))
        }
        """
      When it is compiled
      Then it compiles without a warning

    Scenario Outline: Passing <value> as the key doesn't compile
      Given the Swift file:
        """swift
        func charge(idempotencyKey: IdempotencyKey) {}

        func chargeOnce() {
            charge(idempotencyKey: <value>)
        }
        """
      When it is compiled
      Then it doesn't compile, with these errors:
        | at                              | mentions                                                          |
        | charge(idempotencyKey: <value>) | '<type>' to expected argument type 'IdempotencyKey' |

      Examples: Values that are new each time
        | value             | type   |
        | UUID()            | UUID   |
        | Date()            | Date   |
        | UUID().uuidString | String |

      Examples: A string that nobody has said is the same on a retry
        | value     | type   |
        | "key-123" | String |

    Scenario: A key can't be made from nothing
      Given the Swift file:
        """swift
        let key = IdempotencyKey()
        """
      When it is compiled
      Then it doesn't compile, with these errors:
        | at                         | mentions                                      |
        | let key = IdempotencyKey() | missing argument for parameter 'fromAuditedString' |

  Rule: The id has to be something that can be written as text

    Scenario: The key of an order is its id, written as text
      Given the Swift file:
        """swift
        struct Order: Identifiable { let id: Int }
        struct Event: Identifiable { let id: String }
        struct Payment: Identifiable { let id: UUID }

        print(IdempotencyKey(fromEntity: Order(id: 42)))
        print(IdempotencyKey(fromEntity: Event(id: "evt_abc123")))
        let id = UUID(uuidString: "6F1C1F0E-0000-4000-8000-000000000001")!
        print(IdempotencyKey(fromEntity: Payment(id: id)))
        """
      When it is run
      Then it prints:
        """
        42
        evt_abc123
        6F1C1F0E-0000-4000-8000-000000000001
        """

    # Swift gives a class that doesn't name an id one made from its place in memory, which another run doesn't have.
    Scenario: A class that has no id of its own can't be made into a key
      Given the Swift file:
        """swift
        final class Order: Identifiable {}
        let key = IdempotencyKey(fromEntity: Order())
        """
      When it is compiled
      Then it doesn't compile, with these errors:
        | at                                            | mentions                                                  |
        | let key = IdempotencyKey(fromEntity: Order()) | 'ObjectIdentifier' conform to 'CustomStringConvertible' |

    Scenario: An order whose id may be missing can't be made into a key
      Given the Swift file:
        """swift
        struct Order: Identifiable { let id: UUID? }
        let key = IdempotencyKey(fromEntity: Order(id: nil))
        """
      When it is compiled
      Then it doesn't compile, with these errors:
        | at                                                   | mentions                                     |
        | let key = IdempotencyKey(fromEntity: Order(id: nil)) | 'UUID?' conform to 'CustomStringConvertible' |

  Rule: A key is only as steady as what it is made from, and nothing checks that

    Scenario: A request that makes a new id each time it is created gives a new key each time
      Given the Swift file:
        """swift
        struct Request: Identifiable { let id = UUID(); let amount: Int }
        struct Order: Identifiable { let id: Int }

        print(IdempotencyKey(fromEntity: Request(amount: 5)) == IdempotencyKey(fromEntity: Request(amount: 5)))
        print(IdempotencyKey(fromEntity: Order(id: 42)) == IdempotencyKey(fromEntity: Order(id: 42)))
        """
      When it is run
      Then it prints:
        """
        false
        true
        """

    Scenario: A new random value is accepted once it is labelled as audited
      Given the Swift file:
        """swift
        let key = IdempotencyKey(fromAuditedString: UUID().uuidString)
        """
      When it is compiled
      Then it compiles without a warning

    # A key holds the id and not what it is the id of. A charge for order 1 and a refund with the number 1 then look like
    # the same request to a service that gets both. REFERENCE.md says that a key must not be used for two different
    # operations, but not that fromEntity can do that. Should the key say what it was made from, or should the docs warn?
    # https://github.com/Joseph-Cursio/SwiftIdempotency/issues/48
    @undecided
    Scenario: An order and a refund with the same id get the same key
      Given the Swift file:
        """swift
        struct Order: Identifiable { let id: Int }
        struct Refund: Identifiable { let id: Int }

        print(IdempotencyKey(fromEntity: Order(id: 1)) == IdempotencyKey(fromEntity: Refund(id: 1)))
        """
      When it is run
      Then it prints:
        """
        true
        """

  Rule: A key is stored and sent as a plain string

    Scenario: In JSON, a key is its text, and the same key comes back
      Given the Swift file:
        """swift
        struct Job: Codable { let key: IdempotencyKey }

        let job = Job(key: IdempotencyKey(fromAuditedString: "evt_abc123"))
        let json = try JSONEncoder().encode(job)
        print(String(decoding: json, as: UTF8.self))
        print(try JSONDecoder().decode(Job.self, from: json).key == job.key)
        """
      When it is run
      Then it prints:
        """
        {"key":"evt_abc123"}
        true
        """
