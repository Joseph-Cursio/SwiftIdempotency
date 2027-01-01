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
- **[USER_GUIDE.md](USER_GUIDE.md)** — task-oriented reference: the
  concepts behind idempotency, when to reach for which tier, and
  integrating with Vapor, Hummingbird and AWS Lambda.
- **[REFERENCE.md](REFERENCE.md)** — symbol-by-symbol API reference for
  every public macro, type, initializer, and helper, organised by
  library product.

The reference text that doesn't belong on a front page has its own pages
in `docs/`:

- **[The five tiers in full](docs/tiers.md)** — every tier with its worked
  example: comparing structured responses, what `#assertIdempotent` can't
  detect, failure modes, and richer recorder snapshots.
- **[Migrating inline-closure handlers](docs/inline-closure-handlers.md)**
  — moving a Vapor or Hummingbird route's inline closure into a named
  function, so the attribute macros have a declaration to attach to.
- **[Using with Fluent ORM](docs/fluent.md)** — header-sourced keys for
  create handlers, `init(fromFluentModel:)` for saved models, and the
  `Equatable` projection `#assertIdempotent` needs on a `Model` return.
- **[Using with SwiftData](docs/swiftdata.md)** — keys for `@Model` types,
  whether their identifier is named `id` or something else, and the same
  projection for `#assertIdempotent`.
- **[Design boundaries](docs/design-boundaries.md)** — what the package
  does, and what it deliberately leaves out.

What the package does is also written as scenarios that run as tests:

- **[Desired outcomes](Specs/OUTCOMES.md)** — what you should be able to do
  with the package, the scenarios that show it, and what is missing.
- **[Specs](Specs/README.md)** — how to read the scenarios and run them.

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
   `@ExternallyIdempotent(by:)`, `@EffectUnknown` and `@ClockDeterministic`,
   the attribute form of the `/// @lint.effect` (and `@lint.determinism`)
   doc comments that SwiftProjectLint and its sibling tools read.
3. **[Test scaffolding via `@IdempotencyTests` and `#assertIdempotent`](docs/tiers.md#3-test-scaffolding-via-idempotencytests-and-assertidempotent)**
   — generated tests for `@Idempotent` members callable with no
   arguments, and an assertion that runs a closure twice and compares the
   results. It checks return values only, so it can't see a side effect
   the return value hides.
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

## Using without SwiftProjectLint

The package has standalone value — four of the five tiers work independently, no linter required.

**Standalone — full value:**

- **`IdempotencyKey`** — compile-time type enforcement. `UUID()` / `Date()` at call sites become type errors, rejected by the compiler before any external tool runs.
- **`#assertIdempotent` and `@IdempotencyTests`** — compile-time macro expansion into ordinary Swift Testing calls. Tests run at `swift test` time, no external tooling in the loop.
- **`assertIdempotentEffects` and `assertIdempotentProperty`** — ordinary functions that you call in a test.

**Needs the linter to pay off:**

- **`@Idempotent` / `@NonIdempotent` / `@Observational` / `@ExternallyIdempotent(by:)`** — marker attributes that carry no runtime semantics on their own. Without a linter reading them, they're documentation; a `/// @lint.effect idempotent` doc comment is informationally equivalent. Still safe to add (unread markers are silent), just not load-bearing without the tool.

**Recommended standalone adoption shape:**

1. Migrate one or two high-value call sites to take `IdempotencyKey` instead of `String` or `UUID`. Payment charges, email delivery, webhook processing, and message-queue producers are the common targets.
2. Sprinkle `#assertIdempotent { ... }` inside existing `@Test` methods where handlers should be retry-safe. The macro is effect-polymorphic — sync, async, throwing, non-throwing — and picks the right overload based on the closure's effects.
3. Skip the attribute macros until you either add SwiftProjectLint or want self-documenting contracts for future tooling.

What you give up without the linter: no verification that a function claiming `@Idempotent` is actually idempotent in its body; no retry-context reasoning; no framework-primitive recognition (Fluent ORM verbs, routing DSL, HTTP primitives). Those are linter-side guarantees. The package and the linter compose additively — same annotations, both read them — but the standalone proposition stands on its own four tiers.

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
  typed as `String`, where it reports a generator passed directly.
  Neither of them checks that the string given to `fromAuditedString`
  stays the same on a retry. The label is there [so that a reviewer
  looks](docs/tiers.md#when-the-linter-still-helps).

If your project doesn't use SwiftProjectLint yet, this package is still
useful on its own — `IdempotencyKey` and the generated tests provide
value independent of static analysis.

## Status

Early release. Annotation attributes (`@Idempotent`, `@NonIdempotent`,
`@Observational`, `@ExternallyIdempotent`), `IdempotencyKey`,
`@IdempotencyTests` extension expansion for members callable with no
arguments, and `#assertIdempotent` (sync + async) are implemented and
tested. v0.2.0 added a dedicated
`SwiftIdempotencyFluent` product with
`IdempotencyKey.init(fromFluentModel:)` for Fluent `Model` adopters —
see [§"Using with Fluent ORM"](docs/fluent.md). v0.3.0 added Option B
effect-observation testing via `IdempotentEffectRecorder` and
`assertIdempotentEffects` — see [§"Effect-observation testing"](docs/tiers.md#4-effect-observation-testing-via-idempotenteffectrecorder).
v0.4.0 added the opt-in `SwiftIdempotencyPropertyBased` product —
`assertIdempotentProperty` (value-level) and
`assertIdempotentEffectsProperty` (action-sequence, effect-level):
generated-input, **shrinking** retry-idempotence checks that compose with
`swift-property-based`'s shrinker. See [§5 "Property-based idempotence
testing"](docs/tiers.md#5-property-based-idempotence-testing-via-swiftidempotencypropertybased-v040).

For a consolidated inventory of what the original PRD proposed but
isn't in the package today (or shipped in a different shape), see
[REFERENCE.md §Deferred and not-shipped features](REFERENCE.md#deferred-and-not-shipped-features).
The headline gaps:

- Parameterised `@IdempotencyTests` expansion — the macro auto-generates
  tests only for `@Idempotent` members callable with no arguments. **For
  parameterised members, use `assertIdempotentProperty` from
  `SwiftIdempotencyPropertyBased` (v0.4.0, §5)** over a generator of the
  arguments — that's the supported parameterised path. An
  `@IdempotencyTests(inputs:)` macro that synthesised the wiring would
  still need the adopter to supply each member's generator (the macro
  can't invent one for an arbitrary parameter type), so it's deferred
  pending a concrete arg-provision design.
- Auto-injection of effect recorders into the `@IdempotencyTests`
  auto-generated path. `IdempotentEffectRecorder` itself ships;
  the auto-generated tests just don't wire it up. Adopters add
  `assertIdempotentEffects` at explicit test sites.
- Additional framework-specific integrations beyond Fluent (Hummingbird,
  SwiftNIO, and others would follow the `SwiftIdempotencyFluent` opt-in
  product pattern).

See the design document in
[swiftIdempotency/docs](https://github.com/Joseph-Cursio/swiftIdempotency/tree/main/docs)
for the full roadmap and the proposal's
[Scope: What Belongs in This Repo](docs/idempotency-macros-analysis%20PRD.md#scope-what-belongs-in-this-repo)
section for this package's specific scope.

## License

Apache License 2.0. See [LICENSE](LICENSE).
