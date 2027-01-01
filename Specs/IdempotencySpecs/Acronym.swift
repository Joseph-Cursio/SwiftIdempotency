import FluentKit
import Foundation

/// A Fluent model like the one in docs/fluent.md. It has no id until it is saved, which here means: until it is given.
final class Acronym: Model, @unchecked Sendable {
    static let schema = "acronyms"

    @ID(key: .id)
    var id: UUID?

    @Field(key: "short")
    var short: String

    init() {
        // Fluent makes an empty model and fills it in.
    }
}
