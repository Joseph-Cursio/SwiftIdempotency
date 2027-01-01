import FluentKit
import Foundation
import Gherkin
import SwiftIdempotency
import SwiftIdempotencyFluent

/// The steps about a Fluent model, which call the library directly: compiling a file against Fluent needs more of its
/// build than the steps can find.
extension IdempotencySteps {
    static func defineFluent(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("a Fluent model that was saved with the id {string}") { world, context in
            guard case let .string(text) = context.arguments[0], let id = UUID(uuidString: text) else {
                throw StepFailure("The id has to be a UUID.")
            }
            let model = Acronym()
            model.id = id
            world.model = model
        }
        try registry.define("a Fluent model that hasn't been saved") { world, _ in
            world.model = Acronym()
        }
        try registry.define("a key is made from the model") { world, _ in
            let model = try world.needed(world.model, from: "Given a Fluent model that …")
            world.key = Result { try IdempotencyKey(fromFluentModel: model) }
        }
        try registry.define("the key is {string}") { world, context in
            guard case let .string(text) = context.arguments[0] else {
                throw StepFailure("{string} gives a string.")
            }
            let key = try world.needed(world.key, from: "When a key is made from the model").get()
            try expectEqual(key.rawValue, text, what: "The key")
        }
        try registry.define("no key is made, as the model has no id") { world, _ in
            switch try world.needed(world.key, from: "When a key is made from the model") {
            case let .success(key):
                throw StepFailure("A key was made: \(key)")

            case let .failure(error):
                guard case FluentError.idRequired = error else {
                    throw StepFailure("It threw another error: \(error)")
                }
            }
        }
    }
}
