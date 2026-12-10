# SwiftIdempotency

Compile-time type enforcement and test scaffolding for idempotent operations
in Swift. Complements the static analysis rules in
[SwiftProjectLint](https://github.com/Joseph-Cursio/SwiftProjectLint) — this
package raises the ceiling on what can be enforced without running the
code.

## Documentation

This README is a broad overview. Three companion documents go deeper:

- **[TUTORIAL.md](TUTORIAL.md)** — build a payment-webhook handler from
  zero, layering on all four tiers in order. Start here if you're new
  to the package and want one coherent walkthrough.
- **[USER_GUIDE.md](USER_GUIDE.md)** — task-oriented reference: when to
  reach for which tier, integrating with Fluent / SwiftData / Vapor /
  Hummingbird / AWS Lambda, the inline-closure refactor, design
  boundaries, and coordination with SwiftProjectLint.
- **[REFERENCE.md](REFERENCE.md)** — symbol-by-symbol API reference for
  every public macro, type, initializer, and helper, organised by
  library product.

The reference text that doesn't belong on a front page has its own pages
in `docs/`:

- **[The five tiers in full](docs/tiers.md)** — every tier with its worked
  example: comparing structured responses, what `#assertIdempotent` can't
  detect, failure modes, and richer recorder snapshots.

## Two kinds of idempotency

"Idempotent" names two unrelated things in Swift, and this package is about
the second — so it's worth drawing the line before the API tour.

- **Value idempotence** — `f(f(x)) == f(x)` for a *pure* function.
  Normalising a path, clamping a number, canonicalising a URL: applying it a
  second time changes nothing about the result. This is an algebraic property
  of a return value, and it's what tools like SwiftInferProperties'
  `IdempotenceTemplate` already discover. `#assertIdempotent` and
  `@IdempotencyTests` over pure functions cover it here, but it is not the
  hard problem.

- **Replay idempotence** — a *side-effecting* handler is safe to run twice.
  A webhook redelivered by Stripe, a retried order insert, a resumed upload:
  the function may return different values on the second call (`true` then
  `false`), but its **observable effects happen once**. The safety comes not
  from the return value but from a mechanism in the body — a dedup gate, a
  stable `IdempotencyKey`, a fetch-before-insert. This is the retry-safety
  problem, and it's what the rest of this package exists for:
  `IdempotencyKey`, `@ExternallyIdempotent(by:)`, and
  `assertIdempotentEffects`.

The confusion between the two is real — same word, unrelated meanings — so
the effect lattice keeps them apart as tiers (`pure` < `observational` <
`idempotent` < `externallyIdempotent` < `nonIdempotent`), and the assertions
split by which one you're checking: return-equality for value idempotence,
effect-equality for replay idempotence.

If you're trying to recognise the replay shape in your own code, the
**[replay-idempotency shape catalog](docs/replay-idempotency-shape-catalog.md)**
names the four canonical handler shapes — key-from-entity, dedup-gate,
fetch-or-insert, route-through-key — and, for each, the refutable property it
admits and the twin that breaks it.

## What it provides

Five tiers of safety, strongest first. Each one has a worked example on
[the five tiers in full](docs/tiers.md).

1. **[Compile-time enforcement via `IdempotencyKey`](docs/tiers.md#1-compile-time-enforcement-via-idempotencykey)**
   — a key type with no `init()` and no way in from a `UUID` or a string
   literal, so passing `UUID()` or `Date()` as a retry key is a type error.
2. **[Annotation attributes the linter reads](docs/tiers.md#2-annotation-attributes-the-linter-reads)**
   — `@Idempotent`, `@NonIdempotent`, `@Observational`, `@Pure`,
   `@ExternallyIdempotent(by:)` and `@ClockDeterministic`, the attribute form
   of the `/// @lint.effect` (and `@lint.determinism`) doc comments that
   SwiftProjectLint and its sibling tools read.
3. **[Test scaffolding via `@IdempotencyTests` and `#assertIdempotent`](docs/tiers.md#3-test-scaffolding-via-idempotencytests-and-assertidempotent)**
   — generated tests for zero-argument `@Idempotent` members, and an
   assertion that runs a closure twice and compares the results. It checks
   return values only, so it can't see a side effect the return value hides.
4. **[Effect-observation testing via `IdempotentEffectRecorder`](docs/tiers.md#4-effect-observation-testing-via-idempotenteffectrecorder)**
   — conform your test doubles to the recorder, and `assertIdempotentEffects`
   checks that a second run adds no new effects. For handlers whose return
   value says nothing (v0.3.0).
5. **[Property-based idempotence testing via `SwiftIdempotencyPropertyBased`](docs/tiers.md#5-property-based-idempotence-testing-via-swiftidempotencypropertybased-v040)**
   — an opt-in library that checks idempotence over generated inputs and
   action sequences, and shrinks a failure to the smallest counterexample
   (v0.4.0).

## Installation

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/Joseph-Cursio/SwiftIdempotency.git", from: "0.4.0"),
],
targets: [
    .target(
        name: "YourApp",
        dependencies: [
            .product(name: "SwiftIdempotency", package: "SwiftIdempotency"),
        ]
    ),
    .testTarget(
        name: "YourAppTests",
        dependencies: [
            .product(name: "SwiftIdempotency", package: "SwiftIdempotency"),
            // Only add when using assertIdempotentEffects (Option B).
            // #assertIdempotent's runtime helpers live in the main
            // SwiftIdempotency library; test targets using only that
            // macro don't need this product.
            .product(name: "SwiftIdempotencyTestSupport", package: "SwiftIdempotency"),
            // Only add when using assertIdempotentProperty /
            // assertIdempotentEffectsProperty (section 5). Pulls in
            // swift-property-based; omit if you don't write property-based
            // idempotence tests.
            .product(name: "SwiftIdempotencyPropertyBased", package: "SwiftIdempotency"),
        ]
    ),
]
```

Swift 5.10+; requires Swift Testing for `@Test`-based peer expansion
and for the `.issueRecord` failure mode of `assertIdempotentEffects`.

**Vapor adopters using Swift Testing**: import `VaporTesting` rather
than `XCTVapor`. XCTVapor's `app.test(...)` silently drops failures
when invoked from a Swift Testing `@Suite` — Vapor itself warns at
runtime if you try — and `VaporTesting` is the Swift Testing-native
counterpart exposing the same API shape.

**AWS Lambda adopters**: `swift-aws-lambda-events` event types
(`SQSEvent.Message`, `SNSEvent.Record`, etc.) are `Decodable`-only —
they expose no public memberwise initialiser, so tests can't
synthesise synthetic events via struct initialisation. Factor your
per-event business logic into functions that take the specific
primitive fields they need (`messageId: String, body: String, ...`)
and unwrap the event envelope at the framework boundary. That shape
also lets `@ExternallyIdempotent(by: "messageId")` point at a real
parameter label — the dotted-path form `by: "message.messageId"` is
rejected at macro-expansion time.

## Migrating inline-closure handlers

The attribute macros (`@Idempotent`, `@NonIdempotent`, `@Observational`,
`@ExternallyIdempotent`) attach to **declarations** — `func`, `var`,
`struct`, etc. They do not attach to expressions like inline trailing
closures, which is the idiomatic route-registration shape in both
Vapor and Hummingbird:

```swift
// ❌ Attribute macros can't attach to an inline closure.
app.post("charge") { req async throws -> Response in
    let body = try req.content.decode(ChargeRequest.self)
    // handler body
}
```

To add `@ExternallyIdempotent(by:)` et al. to a handler in this shape,
extract the body into a named function and call it from the closure:

```swift
// ✅ Named decl — attribute macros attach cleanly.
@ExternallyIdempotent(by: "idempotencyKey")
func charge(
    req: Request,
    body: ChargeRequest,
    idempotencyKey: IdempotencyKey
) async throws -> Response {
    // handler body
}

// Registration becomes a thin decode-and-delegate.
app.post("charge") { req async throws -> Response in
    let body = try req.content.decode(ChargeRequest.self)
    return try await charge(req: req, body: body, idempotencyKey: body.idempotencyKey)
}
```

The refactor is mechanical but invasive on codebases that use inline
closures heavily — expect one new file per handler and a two-to-three-
line registration delegate replacing each body. Worked example with
full diff: [luka-vapor package-integration trial](https://github.com/Joseph-Cursio/swiftIdempotency/tree/main/docs/luka-vapor-package-trial).

The same-named doc-comment form (`/// @lint.effect externally_idempotent(by: "idempotencyKey")`)
has the identical constraint: doc comments attach to declarations,
not to closure expressions. This is a Swift-attribute-and-doc-comment
constraint, not a macro-specific one.

> **Context annotations are different.** `/// @lint.context replayable`
> on an **enclosing** function (e.g., `func routes(_ app:)`) walks into
> inline trailing closures registered inside it — so the retry-context
> linter rule reaches closure bodies without this refactor. Only the
> per-handler effect declarations (`@ExternallyIdempotent(by:)` etc.)
> require the extraction.

## Using with Fluent ORM

Vapor's Fluent ORM is the biggest persistence library in the Vapor
ecosystem. Integrating SwiftIdempotency with Fluent adopters hits
three rough edges worth calling out up front — all have known
workarounds, and the idiomatic integration path sidesteps the first
two entirely.

### Header-sourced keys are the idiomatic path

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

### Post-save keys: `init(fromFluentModel:)` (v0.2.0+)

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

### Pre-v0.2.0 fallback: `init(fromEntity:)` via an adapter struct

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

### `#assertIdempotent` on Model returns needs an Equatable projection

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
[`examples/swiftdata-sample/`](examples/swiftdata-sample/) for a
fully-compiling example of this pattern against a SwiftData
`@Model` type; the shape is identical across Fluent `Model`,
SwiftData `@Model`, and any other non-Equatable reference return.

### Full worked migration

These patterns are drawn from a fully-compiling adopter trial with
passing tests — see
[`docs/hellovapor-package-trial/`](docs/hellovapor-package-trial/)
for the complete migration diff and the findings that motivated each
pattern. The earlier
[`docs/luka-vapor-package-trial/`](docs/luka-vapor-package-trial/)
covers the first adopter-integration round (non-Fluent Vapor, same
inline-closure refactor shape).

## Using with SwiftData

SwiftData is Apple's first-party persistence layer on iOS 17+ /
macOS 14+. Unlike Fluent, SwiftData's `@Model` macro emits
`PersistentModel` conformance with an inherited `Identifiable`
conformance — so the `SwiftIdempotencyFluent` product isn't
needed here. The integration turns on a single question: does
the adopter's `@Model` type expose a stable identifier named
`id`, or something else?

### Clean path: `@Model` with `id: UUID` or `id: String`

When the adopter names their identifier `id`, `fromEntity:`
works out of the box. The user's declared `id` satisfies
`Identifiable.id`; SwiftData's synthesized
`persistentModelID: PersistentIdentifier` sits alongside as a
separate property.

```swift
import SwiftData
import SwiftIdempotency

@Model
final class OfflineAlbum {
    @Attribute(.unique) var id: String
    var name: String
    var favorite: Bool

    init(id: String, name: String, favorite: Bool) {
        self.id = id
        self.name = name
        self.favorite = favorite
    }
}

let album = OfflineAlbum(id: "album-42", name: "Kind of Blue", favorite: true)
let key = IdempotencyKey(fromEntity: album)
// key.rawValue == "album-42"
```

`@Attribute(.unique)` on `id` is recommended — it makes the
persistence layer the final dedup gate, which pairs naturally
with the idempotency-key flow at the handler layer.
`String`, `UUID`, `Int`, and typed wrappers over those all
satisfy `CustomStringConvertible` and work with `fromEntity:`.

### Business-named-UUID path: `annotationId` / `uuid` / `pk` / etc.

Real iOS codebases often name their stable identifier
something other than `id` — `annotationId`, `uuid`, `pk`,
domain-specific names. `fromEntity:` does **not** reach these
types: Swift's `Identifiable` synthesis requires a member named
`id` (or an explicit `typealias ID = …`), and absent both,
SwiftData falls through to `id: PersistentIdentifier`, which
isn't `CustomStringConvertible`:

```
error: initializer 'init(fromEntity:)' requires that
'PersistentIdentifier' conform to 'CustomStringConvertible'
```

Two workarounds — pick based on how much adopter-side
boilerplate is acceptable.

**Option A — `fromAuditedString:` over the stringified UUID
(canonical, zero boilerplate):**

```swift
@Model
final class AnnotationNote {
    @Attribute(.unique) var annotationId: UUID
    var content: String
    // ... no id property
}

let annotation = AnnotationNote(annotationId: UUID(), content: "...")
let key = IdempotencyKey(fromAuditedString: annotation.annotationId.uuidString)
```

This is the path the `lllyys/vreader` package-adoption trial
uses. Zero per-Model boilerplate; the `fromAuditedString:`
label flags the construction as a deliberate audit moment
in code review.

**Option B — opt in to `fromEntity:` via typealias + computed
`id` (three lines per Model):**

```swift
@Model
final class AnnotationNote: Identifiable {
    @Attribute(.unique) var annotationId: UUID
    var content: String

    // Opt in to IdempotencyKey(fromEntity:):
    typealias ID = UUID
    var id: UUID { annotationId }
}

let key = IdempotencyKey(fromEntity: annotation)
```

The typealias pins `Identifiable.ID` to the unwrapped `UUID`
(not the synthesized `PersistentIdentifier`), and the computed
`id` satisfies the protocol requirement. Cost: three lines per
`@Model` type the adopter keys on. Use when the team prefers
the `fromEntity:` ergonomics over per-call-site
`fromAuditedString: .uuidString` ceremony.

### `#assertIdempotent` on SwiftData Model returns

Same guidance as Fluent: `@Model` classes are non-Equatable
reference types, so you cannot return one directly from a
`#assertIdempotent` closure. Use a dedicated Equatable `struct`
projection:

```swift
struct AnnotationProjection: Equatable {
    let annotationId: UUID
    let content: String
}

let projection = try #assertIdempotent {
    let note = AnnotationNote(annotationId: fixedID, content: "...")
    return AnnotationProjection(
        annotationId: note.annotationId,
        content: note.content
    )
}
```

Tuples do not work here for the same reason they don't work on
Fluent Models — synthesized `==` is not `Equatable` protocol
conformance, and `#assertIdempotent`'s `<Result: Equatable>`
constraint rejects tuples at compile time. See the
[`#assertIdempotent on Model returns needs an Equatable
projection`](#assertidempotent-on-model-returns-needs-an-equatable-projection)
subsection above for the full rationale.

### SwiftData trials reference

These patterns are drawn from two fully-compiling trials with
passing tests:

- [`docs/synthetic-swiftdata-package-trial/`](docs/synthetic-swiftdata-package-trial/)
  — the Clean-path pattern against a synthetic `@Model` with
  `id: String`. See `examples/swiftdata-sample/` for a
  consumer sample exercising the same code.
- [`docs/vreader-package-trial/`](docs/vreader-package-trial/)
  — the Business-named-UUID pattern against real adopter-
  authored code (`lllyys/vreader`'s `AnnotationNote`).
  Test-target-only integration via xcodebuild + iOS
  simulator. Documents the `typealias ID`-opt-in and the
  `fromAuditedString:` canonical-path trade-off above.

## Design boundaries

**What this package does:**
- Compile-time type enforcement via `IdempotencyKey`
- Recognisable attribute names for hand-written and linter-consumed
  annotations
- Test-time scaffolding via `@IdempotencyTests` extension-macro
  expansion (zero-arg `@Idempotent`-marked members) and
  `#assertIdempotent` expression macro (sync + async overloads)

**What this package does NOT do:**
- **Production-runtime instrumentation.** Macros cannot inject into every
  call site silently. Runtime safety is covered by compile-time (types),
  test-time (generated / explicit tests), and lint-time (SwiftProjectLint
  rules) — not production AOP.
- **Auto-generated mocks or dependency injection.** The test that
  `@IdempotencyTests` generates for a zero-arg function calls it
  literally twice. If your function touches the filesystem or a real
  database, you're responsible for test isolation.
- **Parameterised `@IdempotencyTests` expansion.** Only zero-argument
  `@Idempotent`-marked members get auto-generated tests. Parameterised
  functions can either use `#assertIdempotent` at test sites, or wait
  for a future slice that introduces an `IdempotencyTestArgs` protocol.
- **Dynamic equivalence checking inside `@IdempotencyTests`
  auto-generation.** The auto-generated tests use Option C semantics
  — same return value + no throw on second call — and do not inject
  mocks. Side-effect equivalence (Option B) ships as a separate
  opt-in helper, `assertIdempotentEffects` + `IdempotentEffectRecorder`
  (see §"Effect-observation testing" above), but adopters wire it up
  manually at test sites; the macro-generated path doesn't reach for
  it.

## Using without SwiftProjectLint

The package has standalone value — two of the three tiers work independently, no linter required.

**Standalone — full value:**

- **`IdempotencyKey`** — compile-time type enforcement. `UUID()` / `Date()` at call sites become type errors, rejected by the compiler before any external tool runs.
- **`#assertIdempotent` and `@IdempotencyTests`** — compile-time macro expansion into ordinary Swift Testing calls. Tests run at `swift test` time, no external tooling in the loop.

**Needs the linter to pay off:**

- **`@Idempotent` / `@NonIdempotent` / `@Observational` / `@ExternallyIdempotent(by:)`** — marker attributes that carry no runtime semantics on their own. Without a linter reading them, they're documentation; a `/// @lint.effect idempotent` doc comment is informationally equivalent. Still safe to add (unread markers are silent), just not load-bearing without the tool.

**Recommended standalone adoption shape:**

1. Migrate one or two high-value call sites to take `IdempotencyKey` instead of `String` or `UUID`. Payment charges, email delivery, webhook processing, and message-queue producers are the common targets.
2. Sprinkle `#assertIdempotent { ... }` inside existing `@Test` methods where handlers should be retry-safe. The macro is effect-polymorphic — sync, async, throwing, non-throwing — and picks the right overload based on the closure's effects.
3. Skip the attribute macros until you either add SwiftProjectLint or want self-documenting contracts for future tooling.

What you give up without the linter: no verification that a function claiming `@Idempotent` is actually idempotent in its body; no retry-context reasoning; no framework-primitive recognition (Fluent ORM verbs, routing DSL, HTTP primitives). Those are linter-side guarantees. The package and the linter compose additively — same annotations, both read them — but the standalone proposition stands on its own two tiers.

## Coordination with SwiftProjectLint

If your project already uses SwiftProjectLint, adding this package is
additive:

- **Annotation forms coexist.** Existing `/// @lint.effect idempotent`
  doc comments keep working. Attribute form can be added alongside or
  used instead.
- **Linter reads both.** The linter's `EffectAnnotationParser` scans
  attribute lists for `@Idempotent` et al., same as it scans doc
  comments. The two signals feed the same rule pipeline.
- **Conflict semantics.** If the same declaration has both forms and
  they disagree (e.g. `/// @lint.effect idempotent` + `@NonIdempotent`),
  the linter withdraws the entry (collision policy) — matching how two
  conflicting `@lint.effect` declarations across files are handled.
- **The tiers layer, they don't overlap wastefully.** Once a callee
  takes `IdempotencyKey` directly, the compile-time type check rejects
  `UUID()` / `Date()` at call sites *before* the linter's
  `MissingIdempotencyKey` rule would have flagged them. That rule's
  value concentrates on un-migrated call sites where the key is still
  typed as `String`. Both tiers carry their weight: the type catches
  what it can earliest; the linter catches the string-typed remainder.

If your project doesn't use SwiftProjectLint yet, this package is still
useful on its own — `IdempotencyKey` and the generated tests provide
value independent of static analysis.

## Status

Early release. Annotation attributes (`@Idempotent`, `@NonIdempotent`,
`@Observational`, `@ExternallyIdempotent`), `IdempotencyKey`, zero-arg
`@IdempotencyTests` extension expansion, and `#assertIdempotent` (sync +
async) are implemented and tested. v0.2.0 added a dedicated
`SwiftIdempotencyFluent` product with
`IdempotencyKey.init(fromFluentModel:)` for Fluent `Model` adopters —
see §"Using with Fluent ORM" above. v0.3.0 added Option B
effect-observation testing via `IdempotentEffectRecorder` and
`assertIdempotentEffects` — see §"Effect-observation testing" above.
v0.4.0 added the opt-in `SwiftIdempotencyPropertyBased` product —
`assertIdempotentProperty` (value-level) and
`assertIdempotentEffectsProperty` (action-sequence, effect-level):
generated-input, **shrinking** retry-idempotence checks that compose with
`swift-property-based`'s shrinker. See §5 "Property-based idempotence
testing" above.

For a consolidated inventory of what the original PRD proposed but
isn't in the package today (or shipped in a different shape), see
[REFERENCE.md §Deferred and not-shipped features](REFERENCE.md#deferred-and-not-shipped-features).
The headline gaps:

- Parameterised `@IdempotencyTests` expansion — the macro auto-generates
  tests only for zero-arg `@Idempotent`-marked members. **For parameterised
  members, use `assertIdempotentProperty` from `SwiftIdempotencyPropertyBased`
  (v0.4.0, §5)** over a generator of the arguments — that's the supported
  parameterised path. An `@IdempotencyTests(inputs:)` macro that synthesised
  the wiring would still need the adopter to supply each member's generator
  (the macro can't invent one for an arbitrary parameter type), so it's
  deferred pending a concrete arg-provision design.
- Auto-injection of effect recorders into the `@IdempotencyTests`
  auto-generated path. `IdempotentEffectRecorder` itself ships;
  the auto-generated tests just don't wire it up. Adopters add
  `assertIdempotentEffects` at explicit test sites.
- Additional framework-specific integrations beyond Fluent (Hummingbird,
  SwiftNIO, and others would follow the `SwiftIdempotencyFluent` opt-in
  product pattern).

See the design document in
[swiftIdempotency/docs](https://github.com/Joseph-Cursio/swiftIdempotency/tree/main/docs)
for the full roadmap and the
[claude_phase_5_macros_plan.md](https://github.com/Joseph-Cursio/swiftIdempotency/blob/main/docs/claude_phase_5_macros_plan.md)
for this package's specific scope.

## License

Apache License 2.0. See [LICENSE](LICENSE).
