# Using with Fluent ORM

Vapor's Fluent ORM is the biggest persistence library in the Vapor
ecosystem. Integrating SwiftIdempotency with Fluent adopters hits
three rough edges worth calling out up front — all have known
workarounds, and the idiomatic integration path sidesteps the first
two entirely.

## Header-sourced keys are the idiomatic path

Route through `init(fromAuditedString:)` with an HTTP header, falling
back to a natural business-key field when the header is absent:

```swift
app.post("api", "acronym") { req async throws -> Acronym in
    let acronym = try req.content.decode(Acronym.self)
    let keyString = req.headers.first(name: "Idempotency-Key") ?? acronym.short
    let key = IdempotencyKey(fromAuditedString: keyString)
    return try await createAcronym(req: req, acronym: acronym, idempotencyKey: key)
}

@ExternallyIdempotent(by: "idempotencyKey")
func createAcronym(
    req: Request,
    acronym: Acronym,
    idempotencyKey: IdempotencyKey
) async throws -> Acronym {
    try await acronym.save(on: req.db)
    return acronym
}
```

Stripe-convention-aligned, integrates with `Request.headers` without
adapter code, and the fallback to the business key gives clients that
don't supply the header deterministic dedup via the adopter's own
data.

Create handlers have a bootstrap problem that rules out
`init(fromEntity:)` anyway — a Fluent Model being created has no
`id` until after save, so the entity can't be the source of its own
pre-save dedup key. `init(fromEntity:)` is a post-save-read-or-lookup
tool, not a create-handler tool.

## Post-save keys: `init(fromFluentModel:)` (v0.2.0+)

For post-save handlers that want to key from the saved entity,
add the `SwiftIdempotencyFluent` product to your adopter
Package.swift alongside `SwiftIdempotency`:

```swift
// Package.swift
.package(url: "https://github.com/Joseph-Cursio/SwiftIdempotency.git",
         from: "0.2.0"),
// ...
.product(name: "SwiftIdempotency", package: "SwiftIdempotency"),
.product(name: "SwiftIdempotencyFluent", package: "SwiftIdempotency"),
```

Then construct the key directly from the Fluent Model:

```swift
import SwiftIdempotency
import SwiftIdempotencyFluent

// Post-save handler:
let key = try IdempotencyKey(fromFluentModel: savedAcronym)
// → key.rawValue == savedAcronym.requireID().uuidString
```

The initializer throws `FluentError.idRequired` if the Model's
`id` is nil (pre-save) — the same error `model.requireID()`
throws. For pre-save create handlers, route through the header-
sourced path above instead.

Zero adopter-side boilerplate: no `Identifiable` adapter struct,
no force-unwrap. The bare Fluent `Model` works directly, and the
throwing init surfaces the pre-save state as a clean Swift error
rather than a runtime crash.

**Supported `IDValue` types:** any that conform to
`CustomStringConvertible` — `UUID`, `Int`, `String`, and typed
wrappers around those satisfy this. Models using `@CompositeID`
have a custom struct `IDValue` and are rejected at compile time;
route those through `init(fromAuditedString:)` on a manually-
composed string.

## Pre-v0.2.0 fallback: `init(fromEntity:)` via an adapter struct

If you're pinned to SwiftIdempotency `< 0.2.0` and can't add the
`SwiftIdempotencyFluent` product, the original adapter-struct
pattern still works:

```swift
struct IdentifiableAcronym: Identifiable {
    let acronym: Acronym
    var id: UUID { acronym.id! } // safe only post-save
    init(_ acronym: Acronym) { self.acronym = acronym }
}

let key = IdempotencyKey(fromEntity: IdentifiableAcronym(savedAcronym))
```

One adapter per Model type the adopter keys on, force-unwrap on
the Optional id. Third-party Model types defined outside the
adopter's module may not be retroactively conformable this way;
fall back to `init(fromAuditedString:)` on a stable business key
for those. Upgrading to v0.2.0+ and switching to
`init(fromFluentModel:)` is recommended.

## `#assertIdempotent` on Model returns needs an Equatable projection

Fluent `Model` is `final class` without explicit `Equatable`
conformance. `#assertIdempotent` requires an `Equatable` return —
handing a Model-returning closure directly produces a compile
error. **Use a dedicated Equatable `struct`** to project the
fields the assertion cares about.

Tuples do NOT work here, despite Swift synthesising `==` for
tuples whose elements are `Equatable`. The synthesised `==` is
not the same as `Equatable` *protocol* conformance, and
`#assertIdempotent`'s generic `<Result: Equatable>` constraint
rejects tuples at type-check time with

```
error: type '(UUID?, String, String)' cannot conform to 'Equatable'
note: only concrete types such as structs, enums and classes can
      conform to protocols
note: required by macro 'assertIdempotent' where
      'Result' = '(UUID?, String, String)'
```

Only named types can satisfy protocol constraints. The correct
pattern:

```swift
struct AcronymProjection: Equatable {
    let id: UUID?
    let short: String
    let long: String
}

// ❌ Acronym is a final class; Equatable not synthesized.
_ = try #assertIdempotent {
    try await Acronym.find(id, on: db)
}

// ❌ Tuple return — does not satisfy the macro's Equatable constraint.
_ = try #assertIdempotent {
    let a = try await Acronym.find(id, on: db)!
    return (a.id, a.short, a.long)
}

// ✅ Dedicated Equatable struct.
_ = try #assertIdempotent {
    let a = try await Acronym.find(id, on: db)!
    return AcronymProjection(id: a.id, short: a.short, long: a.long)
}
```

Size the projection struct to whichever fields matter for the
operation being asserted. For create handlers, include the
mutable `id: UUID?`: a non-idempotent create produces distinct
UUIDs across the two invocations, the projections compare
unequal, and the precondition fires.

See
[`examples/swiftdata-sample/`](../examples/swiftdata-sample/) for a
fully-compiling example of this pattern against a SwiftData
`@Model` type; the shape is identical across Fluent `Model`,
SwiftData `@Model`, and any other non-Equatable reference return.

## Full worked migration

These patterns are drawn from a fully-compiling adopter trial with
passing tests — see
[`docs/hellovapor-package-trial/`](hellovapor-package-trial/)
for the complete migration diff and the findings that motivated each
pattern. The earlier
[`docs/luka-vapor-package-trial/`](luka-vapor-package-trial/)
covers the first adopter-integration round (non-Fluent Vapor, same
inline-closure refactor shape).
