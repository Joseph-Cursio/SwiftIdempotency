# SwiftIdempotency User Guide

A task-oriented guide to using SwiftIdempotency in real codebases. If you
want a step-by-step walkthrough that builds one thing end-to-end, read
[TUTORIAL.md](TUTORIAL.md) first. If you want signature-by-signature
documentation of every public symbol, see [REFERENCE.md](REFERENCE.md).
This guide sits between those two — it explains *when* to reach for
each tool and how the pieces compose.

## Contents

- [Idempotency in everyday life](#idempotency-in-everyday-life)
- [The four-level enforcement strategy](#the-four-level-enforcement-strategy)
- [Foundational concepts](#foundational-concepts)
- [Mental model: five tiers of safety](#mental-model-five-tiers-of-safety)
- [Choosing the right tier](#choosing-the-right-tier)
- [Tier 1: `IdempotencyKey` for compile-time enforcement](#tier-1-idempotencykey-for-compile-time-enforcement)
- [Tier 2: Annotation attributes for the linter](#tier-2-annotation-attributes-for-the-linter)
- [Tier 3: Test scaffolding for return-equality checks](#tier-3-test-scaffolding-for-return-equality-checks)
- [Tier 4: Effect observation for trivial-return handlers](#tier-4-effect-observation-for-trivial-return-handlers)
- [Tier 5: Property-based checks over generated inputs](#tier-5-property-based-checks-over-generated-inputs)
- [Integrating with Fluent ORM](#integrating-with-fluent-orm)
- [Integrating with SwiftData](#integrating-with-swiftdata)
- [Integrating with Vapor and Hummingbird](#integrating-with-vapor-and-hummingbird)
- [Integrating with AWS Lambda](#integrating-with-aws-lambda)
- [Migrating inline-closure handlers](#migrating-inline-closure-handlers)
- [Coordination with SwiftProjectLint](#coordination-with-swiftprojectlint)
- [Design boundaries](#design-boundaries)

## Idempotency in everyday life

Before the lattice and the macros, the intuition. Idempotent systems
are designed around a *desired end state*, not a *state transition*.
Three examples from outside software make the distinction concrete.

### Car door lock (idempotent)

A car remote locks the doors — even when they're already locked. The
button means "ensure locked," not "toggle lock." Pressing it a second
time is mechanically a no-op: nothing moves, nothing changes. The
driver gains confirmation without consequence — they don't have to
remember whether they already locked the car.

### Elevator button (idempotent request)

Pressing an already-lit elevator button does not summon the elevator
faster, despite a widely-held folk belief in "ele-acceleration." The
system interprets repeated presses as the same intent, not as
additional work. Repeating the action is safe and changes nothing.

### Classroom light switches (non-idempotent)

A classroom with multiple entrances and multiple switches: flipping a
switch might turn lights on, or off, depending on current state. The
caller has to remember or infer that state to predict the outcome.
Repeating the action is not safe — the same gesture produces opposite
results depending on history.

| Property | Car Lock | Elevator Button | Light Switch |
|----------|----------|------------------|--------------|
| Requires memory | ❌ No | ❌ No | ✅ Yes |
| Safe to repeat | ✅ Yes | ✅ Yes | ❌ No |
| Outcome predictable | ✅ Yes | ✅ Yes | ❌ No |
| Mental model | Ensure state ("locked") | Ensure request is registered | Toggle state |
| Repeated action effect | No additional effect | No additional effect | Reverses or changes state |
| Undo available | Not needed | Not needed | Sometimes (flip again) |
| User confidence | High | High | Low |

In simple local systems, a toggle's mistakes can often be undone by
flipping again. In distributed systems, actions are often irreversible,
delayed, or have side effects that can't be cleanly undone — sending
an email, charging a credit card, publishing to a queue. That's where
"ensure state" operations become much more valuable than toggles. The
five tiers of this package exist to make Swift code behave more like
the car lock or elevator button, and less like the classroom light
switches.

## The four-level enforcement strategy

Swift has no first-class support for idempotency as a language or
static-analysis concept. Functions that must be safe to call multiple
times — event handlers, retry-wrapped network calls, upsert
operations — carry that contract only in documentation or team
convention. Violations are silent and often expensive.

SwiftIdempotency, together with
[SwiftProjectLint](https://github.com/Joseph-Cursio/SwiftProjectLint),
implements a four-level enforcement strategy. Each level is
independently valuable and can be adopted incrementally.

### Level 1: Annotation (intent declaration)

The first level isn't trying to prove anything — it's stating intent.
Annotating a function as idempotent (or not) makes an explicit claim
about how it should behave when called multiple times. This shifts
idempotency from an implicit assumption — buried in comments or tribal
knowledge — into something visible, reviewable, and enforceable. The
level establishes a shared language: developers, reviewers, and tools
align on what a piece of code is meant to guarantee before worrying
about whether the guarantee actually holds.

### Level 2: Static analysis (reasoning about code)

Once intent is declared, the next step is to reason about whether the
code appears to honor it. Static analysis examines function bodies,
call graphs, and known effects to detect obvious violations or
inconsistencies — purely at compile time. It can't be perfect, but it
provides early feedback by catching mismatches between declared intent
and observable structure. The system acts like a skeptical reviewer:
"Given what we can see, does this claim of idempotency make sense?"

### Level 3: Runtime validation (behavioural probing)

Static reasoning has limits, especially when behaviour depends on
runtime state, external systems, or timing. Runtime validation
complements static analysis by observing how code actually behaves
when executed. Rather than proving correctness, these checks act as
probes — running functions multiple times under varying conditions to
detect obvious idempotency violations. The level bridges the gap
between theory and reality, offering empirical signals that something
may be wrong even when static analysis can't detect it.

### Level 4: Type system & composition (guarantees by construction)

The final level moves from checking behaviour to structuring code so
that correct behaviour is easier to achieve and maintain. Encoding
idempotency into types and abstractions enables the compiler — and
the design itself — to enforce constraints through composition.
Instead of repeatedly verifying that individual functions behave
correctly, you build systems where idempotency naturally emerges from
how components are combined. The most powerful level, but also the
most demanding — it requires careful API and type design so that
guarantees aren't just asserted or checked, but built into the
architecture itself.

### How the levels map to this package

The strategy spans both SwiftIdempotency and SwiftProjectLint. The
next section ("Mental model: five tiers of safety") describes what
*this package* delivers; the table below maps strategy levels to
package surface:

| Strategy level | What this package provides |
|---|---|
| Level 1: Annotation | `@Idempotent` / `@NonIdempotent` / `@Observational` / `@ExternallyIdempotent(by:)` |
| Level 2: Static analysis | Delegated to [SwiftProjectLint](https://github.com/Joseph-Cursio/SwiftProjectLint), which reads the same annotations |
| Level 3: Runtime validation | `#assertIdempotent`, `@IdempotencyTests`, `assertIdempotentEffects`, `assertIdempotentProperty`, `assertIdempotentEffectsProperty` |
| Level 4: Type system | `IdempotencyKey` |

Most codebases shouldn't start with the full model. The minimum-
viable adoption path is Levels 1 and 4 on a few high-value call
sites — annotate the obvious idempotent and non-idempotent functions,
migrate the dedup-key parameters to `IdempotencyKey`, and let Levels
2 and 3 follow when concrete bugs surface that those layers would
have caught.

## Foundational concepts

Three conceptual pieces underpin everything that follows. Skim them
once; they recur throughout the integration sections and the linter
rule names.

### Idempotency is not purity

The two properties are often conflated, but the model treats them as
distinct.

- **Purity**: no side effects; same inputs always produce the same
  outputs. `f(x) == f(x)` for any `x`.
- **Idempotency**: calling multiple times produces the same *effect*
  as calling once. `f(f(x)) == f(x)`.

These overlap but are not equivalent:

```swift
// Pure but NOT idempotent
func append(to list: [Int], value: Int) -> [Int] {
    list + [value]  // deterministic, but f(f(x)) ≠ f(x)
}

// Idempotent but NOT pure
func setFlag(in db: Database, key: String) {
    db.set(key, true)  // has a side effect, but calling twice = calling once
}

// Neither
func chargeCard(amount: Int) { /* ... */ }

// Both
func compute(x: Int) -> Int { x * 2 }
```

The package — and the linter that consumes its annotations — reasons
about *effects on external state*, not about local non-determinism.
A function that uses `UUID()` internally for a log trace is not
necessarily non-idempotent; what matters is whether the
non-deterministic value escapes the function boundary.

### Observable equivalence: what "same effect" means

"Idempotent" means "calling twice produces the same effect as calling
once." That phrase only has teeth if *effect* and *same* are pinned
down.

**Working definition:**

> A function `f` is idempotent with respect to an observer `O` if, for
> any input `x`, the sequence `f(x); f(x)` leaves `O` in a state
> indistinguishable from the sequence `f(x)` alone.

Three parameters must be made concrete for any given function:

- **Observable state.** The surface the observer can inspect. For most
  business logic this is persistent storage (database rows,
  filesystem, object storage) plus outbound messages (emails,
  webhooks, queue publishes). It explicitly *excludes* internal trace
  IDs, debug logs, cache warmth, and wall-clock timestamps in audit
  rows that are present for forensics rather than semantics.
- **Equivalence relation.** Usually structural equality on the
  observable surface. Weaker relations are legitimate when documented
  — e.g., "equal modulo the `updated_at` column," "equal modulo log
  line ordering." The relation is part of the contract, not a
  universal constant.
- **Observer scope.** Who is watching. End users and downstream
  services are in scope; an internal APM agent counting function
  invocations is not.

There is no single global definition of equivalence. Each
`@Idempotent` annotation should be *reviewable* against this frame: a
reader should be able to ask "what's the observable state, what's the
equivalence relation, who's the observer?" and get a defensible
answer. When the answer is non-obvious, document it in the function's
doc comment.

For the externally-idempotent tier (`@ExternallyIdempotent(by:)`),
the observer is typically the external system's deduplication layer,
and the equivalence relation is "the provider treats these calls as
the same operation" — a claim grounded in the provider's contract,
not in the function body.

### Partial failure and the retry contract

Idempotency is frequently discussed as a property of *successful*
calls — if `f(x); f(x)` both complete, they produce the same effect
as `f(x)` alone. In production, the execution paths that matter most
are the ones that *don't* complete. A function that begins, mutates
external state, then throws leaves the observer in an intermediate
state the retry has to reconcile.

The canonical failure mode:

```swift
// ❌ Each individual call is idempotent in isolation.
//    The composite is not — partial completion leaves state inconsistent.
func processPayment(id: PaymentID) async throws {
    try await chargeCard(id)               // succeeds, card is charged
    try await updateOrderStatus(id, .paid) // throws — network blip
}
```

On retry, `chargeCard` with the same key is deduplicated server-side,
`updateOrderStatus` retries and succeeds. OK — but only because
`chargeCard` is externally idempotent on its key. If `chargeCard` were
non-idempotent, the retry would double-charge.

Distinguish two contracts:

- **Unconditional idempotency**: the function is idempotent on *every*
  execution path, including paths that throw partway through. The
  observable state after any prefix of the function's execution is
  either the pre-call state or the post-call state — never an
  intermediate state that makes retry unsafe.
- **Atomic idempotency**: the function is idempotent *only* when its
  side effects commit atomically — typically because they're wrapped
  in a database transaction, a filesystem rename, or a single-message
  queue publish. If the atomic boundary is absent or broken, the
  function degrades to non-idempotent.

Compensating actions (manually rolling back a pre-failure write when
atomicity isn't available) are the mechanism teams reach for in the
gap between the two contracts. Document the compensating story
explicitly — a `reason:` clause on the doc-comment form
(`/// @lint.effect idempotent reason: "compensates on throw"`) makes
the claim reviewable.

The default expectation is unconditional: every `@Idempotent`
declaration is read as a claim that holds on *every* execution path
through the function, including early-throw paths. A function that
is idempotent only on the happy path needs either a transaction
boundary, a compensating-action story, or `@NonIdempotent`.

## Mental model: five tiers of safety

SwiftIdempotency offers five tiers, ordered by how early they catch
mistakes:

1. **[Compile time](docs/tiers.md#1-compile-time-enforcement-via-idempotencykey)** — `IdempotencyKey` makes "passing a fresh UUID where
   a stable key is required" a *type error*, not a runtime mistake.
2. **[Lint time](docs/tiers.md#2-annotation-attributes-the-linter-reads)** — the `@Idempotent` / `@NonIdempotent` / `@Observational`
   / `@ExternallyIdempotent` attributes are read by SwiftProjectLint to
   enforce call-graph rules statically.
3. **[Test time, return equality](docs/tiers.md#3-test-scaffolding-via-idempotencytests-and-assertidempotent)** — `#assertIdempotent` and
   `@IdempotencyTests` invoke a function twice and compare return values
   via `Equatable`. Catches non-idempotency that surfaces in the return.
4. **[Test time, effect observation](docs/tiers.md#4-effect-observation-testing-via-idempotenteffectrecorder)** — `IdempotentEffectRecorder` and
   `assertIdempotentEffects` watch what a handler *does* (writes, sends,
   publishes) rather than what it returns. Catches non-idempotency that
   the return value hides.
5. **[Test time, generated inputs](docs/tiers.md#5-property-based-idempotence-testing-via-swiftidempotencypropertybased-v040)** — `assertIdempotentProperty`
   and `assertIdempotentEffectsProperty`, in the opt-in
   `SwiftIdempotencyPropertyBased` library, run the tier 3 and tier 4
   checks over generated inputs and shrink a failure to the smallest
   counterexample. Catches non-idempotency that only some inputs trigger.

The tiers compose. They're additive, not alternatives. A handler that
takes `IdempotencyKey`, is annotated `@ExternallyIdempotent(by:)`, and
has both `#assertIdempotent` and `assertIdempotentEffects` tests gets
all four kinds of coverage.

## Choosing the right tier

Start with the tier that matches the *risk* you're carrying:

| Risk | Tier |
|---|---|
| A caller might pass `UUID()` where a stable key is required | [Tier 1](docs/tiers.md#1-compile-time-enforcement-via-idempotencykey): `IdempotencyKey` |
| A reader can't tell which functions are idempotent and which aren't | [Tier 2](docs/tiers.md#2-annotation-attributes-the-linter-reads): annotations |
| A function looks idempotent but isn't, and its return value would expose the bug | [Tier 3](docs/tiers.md#3-test-scaffolding-via-idempotencytests-and-assertidempotent): `#assertIdempotent` |
| A function looks idempotent but isn't, and its return value *won't* expose the bug | [Tier 4](docs/tiers.md#4-effect-observation-testing-via-idempotenteffectrecorder): `assertIdempotentEffects` |
| A function is idempotent for the inputs you tried, but maybe not for others | [Tier 5](docs/tiers.md#5-property-based-idempotence-testing-via-swiftidempotencypropertybased-v040): `assertIdempotentProperty` |

The recommended adoption shape:

1. Migrate one or two high-value call sites to `IdempotencyKey`. Payment
   charges, email delivery, webhook processing, and message-queue
   producers are the common targets.
2. Sprinkle `#assertIdempotent { ... }` inside existing `@Test` methods
   for handlers whose returns reflect their side effects.
3. Add `assertIdempotentEffects` for handlers whose returns *don't*
   reflect their side effects (`HTTPStatus.ok`, `Void`, `Bool`).
4. Add the `@Idempotent` / `@ExternallyIdempotent(by:)` attributes when
   you want self-documenting contracts, or when you adopt SwiftProjectLint
   and want its rules to fire.

You don't have to do all four. The package is designed so each tier
delivers value on its own.

## Tier 1: `IdempotencyKey` for compile-time enforcement

`IdempotencyKey` turns the most common idempotency-key bug, passing a
per-invocation value like `UUID()` or `Date()` where a stable identifier
is required, into a compile error. Reach for it on any function that
forwards a deduplication key to an external service such as a payment,
email or messaging API. Construct keys with `init(fromEntity:)` from a
stable entity, or with `init(fromAuditedString:)` when you have audited a
string as stable. Neither the compiler nor the linter checks that this
string stays the same on a retry. The label is there so that a reviewer
looks. See [When the linter still
helps](docs/tiers.md#when-the-linter-still-helps). The construction rules,
conformances and examples are in [Compile-time enforcement via
`IdempotencyKey`](docs/tiers.md#1-compile-time-enforcement-via-idempotencykey).

## Tier 2: Annotation attributes for the linter

Attribute macros such as `@Idempotent`, `@NonIdempotent` and
`@ExternallyIdempotent(by:)` declare a function's effect for
SwiftProjectLint, as an alternative to the `/// @lint.effect` doc-comment
form. Reach for them when the linter is in your loop and you want its
retry-context rules to check call sites against the declared effects;
without it they are mostly documentation (see [Without the
linter](docs/tiers.md#without-the-linter)). The list of attributes, what
each one means and the [`by:`
constraints](docs/tiers.md#externallyidempotentby-constraints) are in
[Tier 2: annotation
attributes](docs/tiers.md#2-annotation-attributes-the-linter-reads).

## Tier 3: Test scaffolding for return-equality checks

Two macros generate or assert idempotency at test time:
`@IdempotencyTests` emits one `@Test` for each `@Idempotent` member of a
`@Suite`, if the member can be called with no arguments, and
`#assertIdempotent` runs any call site twice and compares the results via
`Equatable`. Reach for this tier when a handler's return value reflects
its side effect; for trivial-return handlers, reach for Tier 4 instead.
The full text, including how to compare structured responses and what
return-equality cannot detect, is in [Tier 3 in
docs/tiers.md](docs/tiers.md#3-test-scaffolding-via-idempotencytests-and-assertidempotent).

## Tier 4: Effect observation for trivial-return handlers

When the return value can't tell you whether a handler is idempotent,
watch what it *does*: conform your test doubles to
`IdempotentEffectRecorder` and let `assertIdempotentEffects` run the body
twice. Reach for it when a handler returns `Void`, `HTTPStatus.ok` or
another trivial type, or writes and sends things its return value doesn't
show. Handlers that throw on a retry by design need one extra step,
covered under [Throw-on-retry
handlers](docs/tiers.md#throw-on-retry-handlers). The full text is in
[Tier 4: effect
observation](docs/tiers.md#4-effect-observation-testing-via-idempotenteffectrecorder).

## Tier 5: Property-based checks over generated inputs

Tiers 3 and 4 check one fixed input. The opt-in
`SwiftIdempotencyPropertyBased` library runs the same checks across
generated inputs: `assertIdempotentProperty` for return values, and
`assertIdempotentEffectsProperty` for sequences of actions against your
recorders. A failure is shrunk to the smallest counterexample. Reach for
it when a function might be idempotent for the inputs you thought of but
not for others, and for parameterised `@Idempotent` functions, which
`@IdempotencyTests` doesn't cover. The full text is in
[Tier 5: property-based idempotence testing](docs/tiers.md#5-property-based-idempotence-testing-via-swiftidempotencypropertybased-v040).

## Integrating with Fluent ORM

Vapor's Fluent ORM has three rough edges; all have known workarounds:
header-sourced keys for create handlers, `init(fromFluentModel:)` for
saved models, and an `Equatable` projection for `#assertIdempotent` on a
`Model` return. All three, with worked code, are on
[Using with Fluent ORM](docs/fluent.md).

## Integrating with SwiftData

SwiftData's `@Model` inherits `Identifiable`, so `SwiftIdempotencyFluent`
isn't needed. The integration turns on one question: does your `@Model`
expose a stable identifier named `id`, or something else? Both paths, and
the projection `#assertIdempotent` needs on a `@Model` return, are on
[Using with SwiftData](docs/swiftdata.md).

## Integrating with Vapor and Hummingbird

The main wrinkle is that route handlers in both frameworks are
idiomatically written as inline trailing closures. Attribute macros
attach to declarations, not expressions — see
[Migrating inline-closure handlers](docs/inline-closure-handlers.md)
for the extraction pattern.

### Vapor + Swift Testing

Import `VaporTesting`, not `XCTVapor`. `XCTVapor`'s `app.test(...)`
silently drops failures when invoked from a Swift Testing `@Suite`
(Vapor itself warns at runtime). `VaporTesting` is the Swift
Testing-native counterpart with the same API shape.

### Hummingbird

Standard `@Idempotent` / `@ExternallyIdempotent(by:)` annotations work
on extracted handler functions. The Hummingbird adopter trial under
`docs/hummingbird-examples/` covers the integration shape end-to-end.

#### Tier 4 presupposes a protocol-injected repository

`assertIdempotentEffects` (Tier 4) requires a recorder mock standing
in for whatever the handler writes to. Production Hummingbird codebases
that already use service-oriented dependency injection — a
`UserRepositoryProtocol` injected into `UserController`, a
`MailerProtocol` injected into the auth flow — get Option B for free:
the existing test seam is exactly the shape `IdempotentEffectRecorder`
expects.

Codebases written in the example-style idiom — `User.query(on: db)`
called directly inside the controller method, with the controller
holding a concrete `Fluent` instance — need to extract a repository
protocol *before* Tier 4 can drop in. Concretely, on a Fluent-backed
create handler:

```swift
// Before — example-shape, no test seam.
func create(_ request: Request, context: Context) async throws -> User {
    let payload = try await request.decode(as: UserPayload.self, context: context)
    if try await User.query(on: fluent.db()).filter(\.$name == payload.name).first() != nil {
        throw HTTPError(.conflict)
    }
    let user = User(name: payload.name, passwordHash: hash(payload.password))
    try await user.save(on: fluent.db())
    return user
}

// After — repository extracted, Tier 4 can mock against the protocol.
protocol UserRepositoryProtocol: AnyObject, Sendable {
    func findByName(_ name: String) async throws -> User?
    func save(_ user: User) async throws
}

func create(
    _ request: Request,
    context: Context,
    repo: UserRepositoryProtocol
) async throws -> User {
    let payload = try await request.decode(as: UserPayload.self, context: context)
    if try await repo.findByName(payload.name) != nil {
        throw HTTPError(.conflict)
    }
    let user = User(name: payload.name, passwordHash: hash(payload.password))
    try await repo.save(user)
    return user
}
```

The refactor cost on the auth-jwt example was ~30–40 LOC: protocol
declaration (~5), `FluentUserRepository` adapter (~15), controller
field swap and body rewrite (~10), `Application+build` wire-up (~3).
On a production Hummingbird codebase that's already DI-shaped, the
delta drops to ~15–25 LOC per handler — only the protocol declaration
plus the test-side mock conforming to both the new protocol and
`IdempotentEffectRecorder`.

This is a structural property of Fluent's idiomatic static-method
shape (`Model.query(on:)`, `model.save(on:)`), not a SwiftIdempotency
limitation. Tiers 1–3 don't depend on the seam — `IdempotencyKey`,
the annotation attributes, and `#assertIdempotent` all work directly
on the example-shape handler. Only Tier 4 forces the question.

Worked Option B integration with the full mock + handler + test in
[`docs/hummingbird-auth-jwt-package-trial/`](docs/hummingbird-auth-jwt-package-trial/).

## Integrating with AWS Lambda

`swift-aws-lambda-events` event types (`SQSEvent.Message`,
`SNSEvent.Record`, etc.) are `Decodable`-only. They expose no public
memberwise initialiser, so tests can't synthesise synthetic events
via struct initialisation.

Factor your per-event business logic into functions that take the
specific primitive fields they need (`messageId: String, body: String,
...`), then unwrap the event envelope at the framework boundary:

```swift
// At the framework boundary — unwrap the envelope.
@main
struct MyHandler: SimpleLambdaHandler {
    func handle(_ event: SQSEvent, context: LambdaContext) async throws {
        for record in event.records {
            try await processMessage(
                messageId: record.messageId,
                body: record.body
            )
        }
    }
}

// Business logic — takes primitives, testable in isolation.
@ExternallyIdempotent(by: "messageId")
func processMessage(messageId: String, body: String) async throws {
    let key = IdempotencyKey(fromAuditedString: messageId)
    // ...
}
```

That shape also lets `@ExternallyIdempotent(by: "messageId")` point at
a real top-level parameter — the dotted-path form
`by: "envelope.messageId"` is rejected at macro expansion.

Every Lambda invocation runs in an objectively replayable retry context
by the runtime's at-least-once contract, so
`/// @lint.context replayable` on the handler entry point is unambiguous
without judgement calls about what the context should be.

## Migrating inline-closure handlers

The attribute macros attach to **declarations**, not to expressions like
the inline trailing closures Vapor and Hummingbird use for route
registration. The fix is to extract each handler body into a named
function and keep a thin decode-and-delegate closure; the pattern, its
cost, and why context annotations don't need it are on
[Migrating inline-closure handlers](docs/inline-closure-handlers.md).

## Coordination with SwiftProjectLint

If your project already uses SwiftProjectLint, adding this package is
additive: the doc-comment and attribute forms coexist, the linter reads
both, and the compile-time key check catches what it can before the
linter's rules run. The details, including what happens when the two forms
disagree, are in the README's
[Coordination with SwiftProjectLint](README.md#coordination-with-swiftprojectlint)
section.

## Design boundaries

What the package does, and what it deliberately leaves out (production-runtime
instrumentation, auto-generated mocks, parameterised `@IdempotencyTests`
expansion, and dynamic equivalence checking by default), is on its own page:
[Design boundaries](docs/design-boundaries.md).
