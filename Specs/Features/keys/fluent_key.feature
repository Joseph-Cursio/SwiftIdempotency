Feature: Keys for Fluent models

  Fluent is the database library of the Vapor web framework. Its models can't be used with the ordinary way to make a
  key, because a model has no id until it is saved. The SwiftIdempotencyFluent product adds a way that says so.

  Rule: A key can be made from a model that has been saved, and from no other

    Scenario: The key of a saved model is its id
      Given a Fluent model that was saved with the id "6F1C1F0E-0000-4000-8000-000000000001"
      When a key is made from the model
      Then the key is "6F1C1F0E-0000-4000-8000-000000000001"

    Scenario: A model that hasn't been saved gives Fluent's own error, and no key
      Given a Fluent model that hasn't been saved
      When a key is made from the model
      Then no key is made, as the model has no id
