# What it provides

Five tiers of safety. Strongest first.

## 1. Compile-time enforcement via `IdempotencyKey`

The single most common idempotency-key bug is passing a per-invocation
generator (`UUID()`, `Date()`, `arc4random()`) where a stable identifier
is required. Each retry sees a new "identity," and the external service
treats every retry as a distinct request — defeating the key entirely.

```swift
import SwiftIdempotency

func chargeCard(amount: Int, idempotencyKey: IdempotencyKey) async throws { ... }

// ❌ Compile error: cannot convert UUID to IdempotencyKey
chargeCard(amount: 100, idempotencyKey: UUID())

// ❌ Compile error: cannot convert String to IdempotencyKey.
chargeCard(amount: 100, idempotencyKey: "key-123")

// ✅ Works: key derived from a stable webhook event id
chargeCard(amount: 100, idempotencyKey: IdempotencyKey(fromEntity: webhookEvent))

// ✅ Works but auditable: explicit label signals "I checked this"
chargeCard(amount: 100, idempotencyKey: IdempotencyKey(fromAuditedString: "stripe-charge-2026-q2"))
```

`IdempotencyKey` is a struct with deliberately limited initialisers.
The type has **no `init()`**, no `init(_ uuid: UUID)`, no
`ExpressibleByStringLiteral`. Apart from decoding a stored key, and
`init(fromFluentModel:)` in the opt-in `SwiftIdempotencyFluent` product,
the only construction paths are:

- `init(fromEntity:)` — takes any `Identifiable` whose `id` is
  `CustomStringConvertible`. Use this when you have a stable entity
  (a webhook event, a database row, an upstream request).
- `init(fromAuditedString:)` — takes a string the caller has *audited*
  as stable. The label is deliberately explicit so reviewers can flag
  implausible audits (`UUID().uuidString`, `"\(Date())"`).

Using `UUID()` or `Date()` as a key becomes a type error — not a runtime
mistake, not a lint finding, a compile-time failure.

`IdempotencyKey` conforms to `Hashable`, `Sendable`, `Codable`, and
`CustomStringConvertible`. It serialises as its raw string value — no
JSON wrapper.

### When the linter still helps

SwiftProjectLint's `missingIdempotencyKey` rule is for keys passed as
plain values. Where a function marked `@ExternallyIdempotent(by:)` takes
its key as a `String` or a `UUID`, the rule reports a call that passes
`UUID().uuidString` or `UUID()` directly. It doesn't follow a variable, so
it misses `let key = UUID().uuidString` on the line before. It also misses
calls inside a `Task { }`, an `init` or a computed property. So no report
doesn't mean that the key is right.

The rule doesn't look inside an `IdempotencyKey`, and the compiler accepts
`IdempotencyKey(fromAuditedString: UUID().uuidString)`. So neither the
compiler nor the linter checks that the string you give
`fromAuditedString` stays the same on a retry. The label is there so that
a reviewer looks. (Another of the linter's rules warns about `UUID()` and
`Date()` in general, because they are hard to test. It says nothing about
retries.)

To find every place to look at, search for the label:

```bash
git grep -n fromAuditedString -- '*.swift'
```

Where the string is just the `id` of an entity, `init(fromEntity:)` is the
better choice. There is no string to check then, only whether the entity
has the same `id` on a retry. Neither the compiler nor the linter checks
that either: an entity that makes a new `id` each time it is created gives
a new key each time.

## 2. Annotation attributes the linter reads

```swift
import SwiftIdempotency

@Idempotent
func upsertUser(id: UserID, data: UserData) throws { ... }

@NonIdempotent
func sendWelcomeEmail(to user: User) async throws { ... }

@Observational
func logAudit(_ event: AuditEvent) { ... }

@Pure
func normalize(_ path: String) -> String { ... }  // lattice bottom: no effects, deterministic, total, synchronous

@ExternallyIdempotent(by: "idempotencyKey")
func chargeCard(amount: Int, idempotencyKey: IdempotencyKey) async throws { ... }

@ClockDeterministic
func refresh() async { ... }  // deterministic given its injected Clock

@EffectUnknown
func settle(_ order: Order) -> Order { ... }  // calls an un-annotated third-party API
```

Equivalent to the doc-comment form `/// @lint.effect idempotent` etc.
(`@ClockDeterministic` is the one non-effect marker: it declares the
orthogonal `/// @lint.determinism clock_deterministic` claim — an async
function deterministic given an injected `Clock` — consumed by
SwiftEffectInference/SwiftInferProperties to admit the function to
async property verification; see pbt-book Ch22 §22.6.)
SwiftProjectLint's idempotency rules (through its `EffectAnnotationParser`)
recognise both forms — pick the
idiom that fits your codebase, or mix and match. Linter's
`idempotencyViolation` and `nonIdempotentInRetryContext` rules fire
identically for either form.

What `@Idempotent`, `@NonIdempotent`, `@Observational`,
`@ExternallyIdempotent(by:)` and `@EffectUnknown` mean:

| Attribute | Meaning |
|---|---|
| `@Idempotent` | Re-invoking with the same arguments produces the same observable result and no additional effects. |
| `@NonIdempotent` | Re-invoking produces additional observable effects (sending email, inserting rows, publishing events). |
| `@Observational` | Only side effects are observation primitives (logger calls, metrics, span creation) that are retry-safe by convention. |
| `@ExternallyIdempotent(by: "paramName")` | Idempotent *only* when routed through a caller-supplied dedup key, named by the parameter label. |
| `@EffectUnknown` | The effect could not be determined, usually because the body calls code the analysis cannot see. Doc-comment form: `/// @lint.effect unknown`. |

`@EffectUnknown` is not the same as leaving a function unannotated. No
annotation says nobody looked; `@EffectUnknown` says someone looked and
could not decide. It is also weaker than `@NonIdempotent`, which claims
that re-invoking *does* produce more effects. Reach for it when the honest
answer is "I can't guarantee it". It sits outside the ordered tiers: the
[effect lattice](../REFERENCE.md#effect-lattice) places `unknown` as
incomparable to `non_idempotent`. SwiftEffectInference's annotation parser
recognises both forms, and SwiftInferProperties reads the marker through
it to attach a caveat, not a veto, to idempotence suggestions.
SwiftProjectLint's rules don't act on it yet.

### Without the linter

The attributes carry no runtime semantics on their own. Without
SwiftProjectLint reading them, they're documentation. Adding them is
still safe (unread markers are silent) and they remain useful for human
readers, but the lint-time enforcement only fires when the linter is
in the loop.

### `@ExternallyIdempotent(by:)` constraints

The `by:` argument is the *external* parameter label as written in the
function signature. Dotted-path forms (`by: "envelope.messageId"`) are
rejected at macro-expansion time — point at a real top-level parameter
on the function. If you need to key off a nested field, factor your
business logic into a function that takes the primitive directly:

```swift
// ❌ Rejected at macro expansion.
@ExternallyIdempotent(by: "event.id")
func handle(event: WebhookEvent) async throws { /* ... */ }

// ✅ Take the primitive directly; unwrap at the framework boundary.
@ExternallyIdempotent(by: "messageId")
func handle(messageId: String, body: String) async throws { /* ... */ }
```

## 3. Test scaffolding via `@IdempotencyTests` and `#assertIdempotent`

For **functions callable with no arguments**, attach `@IdempotencyTests`
to the enclosing `@Suite` type. That means no parameters, or only
parameters with defaults and variadics. For each such `@Idempotent`-marked
member, the macro emits one `@Test` method in a generated extension:

```swift
@Suite
@IdempotencyTests
struct MaintenanceChecks {
    @Idempotent
    func currentSystemStatus() -> Int { 200 }

    @Idempotent
    func flushCaches() async throws -> Bool { ... }
}

// Macro-generated, simplified:
// extension MaintenanceChecks {
//     @Test func testIdempotencyOfCurrentSystemStatus() async throws {
//         let (first, second) = await SwiftIdempotency.__idempotencyInvokeTwice {
//             currentSystemStatus()
//         }
//         #expect(first == second)
//     }
//     @Test func testIdempotencyOfFlushCaches() async throws {
//         let (first, second) = try await SwiftIdempotency.__idempotencyInvokeTwice {
//             try await flushCaches()
//         }
//         #expect(first == second)
//     }
// }
```

The expansion is effect-aware — `try` and `await` appear only when the
target's signature requires them, so non-throwing targets don't
produce spurious `"no calls to throwing functions occur within 'try'
expression"` warnings.

For parameterised functions, use the freestanding `#assertIdempotent`
expression macro at a specific call site. The macro has sync and async
overloads; Swift's overload resolution picks the right one based on the
closure's effects, so callers just write what their closure needs:

```swift
// Sync — no `await` in the body, compiles without it at the call site.
@Test func chargeIsIdempotent() throws {
    let event = StripeEvent(id: "evt_abc123")
    let result = try #assertIdempotent {
        try processPayment(for: event)
    }
    #expect(result.status == .succeeded)
}

// Async — `await` in the body forces the async overload.
@Test func webhookIsIdempotent() async throws {
    let payload = WebhookPayload(eventId: "evt_abc123", amount: 250)
    let result = try await #assertIdempotent {
        try await handleWebhook(payload: payload, store: store)
    }
    #expect(result.status == "succeeded")
}
```

Both overloads invoke the closure twice, compare return values via
`Equatable`, abort via `precondition` on mismatch, and return the first
result.

### Comparing structured responses

`#assertIdempotent` compares return values via `Equatable`, so its
answer is only as sharp as the type's `==`. For primitives and typed
models with synthesised `Equatable`, that's exactly right. For **raw
response bytes** — `Data` buffers of JSON, encoded protobufs, etc. —
`Equatable` is on the byte sequence, and that's not guaranteed stable:
`JSONEncoder` key ordering and most framework response encoders are
non-deterministic, so two semantically-identical responses can diverge
on the wire.

**Decode before comparing:**

```swift
@Test func webhookReplaySafe() async throws {
    try await app.test(.router) { client in
        let result = try await #assertIdempotent {
            try await client.execute(
                uri: "/webhook",
                method: .post,
                headers: [.contentType: "application/json"],
                body: ByteBuffer(data: requestBody)
            ) { response -> ChargeResult in
                try JSONDecoder().decode(
                    ChargeResult.self,
                    from: Data(buffer: response.body)
                )
            }
        }
        #expect(result.status == "succeeded")
    }
}
```

The closure returns the *decoded* `ChargeResult`, whose synthesised
`Equatable` compares field-by-field. The assertion is stable regardless
of the encoder's key ordering. The same caveat and fix apply to the
`@IdempotencyTests` auto-generated tests — prefer a typed return over
raw bytes in the target function.

### What `#assertIdempotent` cannot detect

`#assertIdempotent` compares return values. It does **not** observe
side effects that don't appear in the return type. A handler that
mutates a database, emits a notification, or publishes to a queue —
and returns `HTTPStatus.ok` (or `Bool`, or `.created`)
regardless — will silently pass `#assertIdempotent` even when it's
demonstrably non-idempotent at the observable-state level.

```swift
// Non-idempotent: double-writes to Redis, returns .ok either way.
func startLiveActivity(req: Request, /* ... */) async throws -> HTTPStatus {
    _ = try await req.redis.hset("data", to: json, in: key).get()
    _ = try await req.redis.zadd(element, to: scheduleKey).get()
    return .ok
}

// #assertIdempotent "passes" — both calls returned .ok.
// Redis state now has duplicate entries. Assertion is silent.
try await #assertIdempotent { try await startLiveActivity(...) }
```

The macro is sharpest on handlers whose return value reflects the
side effect — a `create → Entity` handler, an `increment → Int`, a
`fetch → [Row]`. On handlers with trivial returns, pair the macro
with explicit state inspection:

```swift
@Test func startActivityIsIdempotent() async throws {
    let redis = try await makeEphemeralRedis()
    let key = IdempotencyKey(fromAuditedString: "test-key-001")
    let body = StartLiveActivityRequest(/* ... */, idempotencyKey: key)

    _ = try await #assertIdempotent {
        try await startLiveActivity(req: req, body: body, idempotencyKey: key)
    }
    let sessionCount = try await redis.hlen("data").get()
    #expect(sessionCount == 1)  // catches what Option C cannot
}
```

Treat return-equality as a **necessary but not sufficient** check
on any handler whose return type doesn't reflect the side effect.
Pair `#assertIdempotent` with effect-observation testing (see the
next section) for handlers where the return type is trivial.
SwiftProjectLint's `nonIdempotentInRetryContext` rule fills part
of the gap statically — it flags handlers that call known-non-
idempotent operations inside a `@lint.context replayable` or
`@ExternallyIdempotent(by:)` body — but static analysis has its
own shape of limitation. Neither layer is complete on its own.

**Two things get past `#assertIdempotent`, `assertIdempotentEffects` and
the generated-input checks alike:**

- **Overlapping calls.** The second run starts after the first has
  ended. A handler that looks first and records later can pass, and still
  do its work twice when two deliveries overlap. Look and record in one
  step, such as an insert with a unique constraint, and overlap two calls
  in a test of your own. The [tutorial](../TUTORIAL.md#when-two-deliveries-overlap)
  shows both.
- **Work that is started and not waited for**, such as a `Task { }` that
  sends an email. The check can end before the email is sent, so it may
  not be counted. Wait for the work in the handler. If you can't, run the
  handler twice in a test, wait until the work is done, and then count.

## 4. Effect-observation testing via `IdempotentEffectRecorder`

When the return value can't tell you whether a handler is idempotent,
watch what the handler *does* instead. v0.3.0 ships
`IdempotentEffectRecorder` — a protocol you conform test doubles to —
and `assertIdempotentEffects(recorders:body:)` — a helper that runs a
body twice and asserts no recorder observed new side effects on the
second call.

```swift
import SwiftIdempotency
import SwiftIdempotencyTestSupport
import Testing

// Test double — increments on every observable mutation/write/send.
final class MockCoinRepo: IdempotentEffectRecorder {
    private(set) var effectCount = 0
    private(set) var puts: [CoinEntry] = []

    func putItem(_ entry: CoinEntry) async throws {
        puts.append(entry)
        effectCount += 1
    }
}

@Test("addUser is idempotent when keyed on the request id")
func addUserIsIdempotent() async throws {
    let coinRepo = MockCoinRepo()
    let handler = UsersHandler(coinRepo: coinRepo)
    let request = UserRequest(id: "req-42", amount: 10)

    try await assertIdempotentEffects(recorders: [coinRepo]) {
        _ = try await handler.handleAddUser(entry: request)
    }
    // Passes iff the second invocation's snapshot equals the first —
    // i.e. coinRepo saw zero new puts on retry.
}
```

Reads should NOT count. The point of Option B is to detect
*observable-state-changing* retries; a handler that reads a row
twice is idempotent, a handler that writes twice is not. Increment
`effectCount` only on writes / sends / publishes, never on reads.

Overlapping calls, and work that the handler doesn't wait for, [aren't
seen](#what-assertidempotent-cannot-detect).

### When to reach for Option B vs `#assertIdempotent`

| Your handler… | Use |
|---|---|
| Returns a typed model with meaningful `Equatable` | `#assertIdempotent` |
| Returns `Void` / `HTTPStatus.ok` / `Bool` / other trivial type | `assertIdempotentEffects` |
| Writes to a DB / sends a message / publishes to a queue and returns a status | `assertIdempotentEffects` (add both if the return type is also meaningful) |
| Returns a non-`Equatable` reference type | `assertIdempotentEffects`, or project to a struct |

The two layers compose — use both when the handler has both a
meaningful return value *and* observable side effects.

### Throw-on-retry handlers

A common dedup-by-construction shape is "check existence, throw on
collision, otherwise write":

```swift
@Idempotent
func dedupGuardedCreate(name: String, repo: UserRepositoryProtocol)
    async throws -> User
{
    if try await repo.findByName(name) != nil {
        throw HTTPError(.conflict)   // ← second invocation lands here
    }
    let user = User(name: name)
    try await repo.save(user)
    return user
}
```

Called again after the first call has ended, the handler *is*
idempotent on observable effect — the second call never reaches `save`,
so the recorder's `effectCount` stays at one. (Two calls that overlap can
both find nothing and both save. A unique constraint on the name prevents
that.) But the second invocation throws, and `assertIdempotentEffects`
rethrows from its body closure. Calling the helper directly fails
the test with the *thrown error*, not with a clear non-idempotency
diagnostic.

Wrap the body in a swallow-conflict catch so the helper sees a
non-throwing closure on both invocations, then assert `effectCount`
explicitly afterwards as a sanity check:

```swift
@Test("create handler is idempotent under throw-on-retry dedup")
func createIsIdempotent() async {
    let repo = MockUserRepo()
    await assertIdempotentEffects(recorders: [repo]) {
        do {
            _ = try await dedupGuardedCreate(name: "alice", repo: repo)
        } catch {
            // Expected on the second invocation; the handler's
            // dedup contract is "throw on collision".
        }
    }
    #expect(repo.effectCount == 1)
}
```

Pair this with a *separate* return-divergence test that asserts the
second call's throwing behaviour explicitly — the two tests are
complementary, not alternatives:

```swift
@Test("create handler throws on duplicate name")
func createThrowsOnDuplicate() async throws {
    let repo = MockUserRepo()
    _ = try await dedupGuardedCreate(name: "alice", repo: repo)
    await #expect(throws: HTTPError.self) {
        try await dedupGuardedCreate(name: "alice", repo: repo)
    }
}
```

This is the concrete shape of the *atomic vs unconditional*
distinction from
[Foundational concepts §Partial failure](../USER_GUIDE.md#partial-failure-and-the-retry-contract).
Throw-on-retry handlers are unconditionally idempotent on observable
effect (no intermediate state survives a thrown second call), but
their *return contract* diverges deliberately. Tier 4 is the right
tool for the effect side; the explicit throw test covers the return
side.

Variants of this shape appear across frameworks: Fluent's
`Acronym.find(...) != nil` precondition, GORM-style
`upsert-or-throw`, message-queue consumers that throw on
already-seen-message-id. The recipe is the same: swallow the
expected throw inside the helper body, assert `effectCount`
separately, write a sibling test for the throwing return contract.
The property wrappers (`assertIdempotentProperty`,
`assertIdempotentEffectsProperty`) follow the same rule: an error the
operation or `apply` throws fails the property, so catch the expected
collision inside the closure there too.

### Failure mode: `preconditionFailure` (default) vs `issueRecord`

```swift
// Default: aborts the process via Swift.preconditionFailure on a
// non-idempotent body. Matches #assertIdempotent's failure mode.
try await assertIdempotentEffects(recorders: [mockDB]) {
    try await handler.run()
}

// Swift Testing path: reports via Testing.Issue.record without
// aborting. Useful for failure-path tests wrapped in withKnownIssue.
await withKnownIssue {
    await assertIdempotentEffects(
        recorders: [mockDB],
        failureMode: .issueRecord
    ) {
        await nonIdempotentHandler.run()
    }
}
```

### Richer snapshots via the `Snapshot` associatedtype

`IdempotentEffectRecorder` has an associated `Snapshot: Equatable`
that defaults to `Int` (backed by `effectCount`). Conform and you
get count-based comparison for free. Override with any `Equatable`
type — an ordered call log, a dictionary of per-operation counters,
whatever captures the state you care about — to detect non-
idempotency invisible to counts alone (e.g. retries that undo-then-
redo, leaving count unchanged but call order diverged).

```swift
final class DetailedMock: IdempotentEffectRecorder {
    typealias Snapshot = [String]          // ordered call log

    private(set) var callLog: [String] = []
    var effectCount: Int { callLog.count }

    func snapshot() -> [String] { callLog }

    func putItem(_ id: String) { callLog.append("put(\(id))") }
    func deleteItem(_ id: String) { callLog.append("del(\(id))") }
}
```

The protocol lives in the main `SwiftIdempotency` target (not
`SwiftIdempotencyTestSupport`) so production mocks — observability
shims, retry instrumentation — can conform without pulling in the
test-support dependency. The `assertIdempotentEffects` helper lives
in `SwiftIdempotencyTestSupport` because it imports `Testing` for
the `.issueRecord` failure mode.

The shape was validated end-to-end in the Penny bot
package-integration trial against an adopter-realistic coin-double-
grant bug — see [`docs/penny-package-trial/`](penny-package-trial/)
for the full trial artifacts (scope, findings, retrospective).

## 5. Property-based idempotence testing via `SwiftIdempotencyPropertyBased` (v0.4.0)

`#assertIdempotent` and `@IdempotencyTests` check **one fixed input**.
`SwiftIdempotencyPropertyBased` (an opt-in library — add it only if you want
it; it pulls in [`swift-property-based`](https://github.com/x-sheep/swift-property-based))
checks idempotence across **generated inputs**, and — crucially — **shrinks a
failure to the minimal counterexample**. `#assertIdempotent` fails via
`precondition`, which terminates the process before a shrinker can run; these
helpers record a `Testing` issue instead, so they compose with
`swift-property-based`'s shrinker.

**Value-level** (`assertIdempotentProperty`) — for each generated input, runs
the operation twice and asserts the results match (retry-stability):

```swift
import SwiftIdempotencyPropertyBased
import PropertyBased

@Test func upsertIsRetryIdempotent() async {
    let service = UserService()
    await assertIdempotentProperty(over: Gen<Int>.int(in: 0 ... 1_000)) { id in
        await service.upsert(id)   // run twice per id; results must match
    }
}
```

This is also the answer for **parameterised** `@Idempotent` functions:
`@IdempotencyTests` only generates tests for members it can call with *no
arguments*, and warns about the rest; cover functions that need arguments
with `assertIdempotentProperty` over a generator of those arguments.

**Effect-level** (`assertIdempotentEffectsProperty`) — generates *sequences* of
actions, applies each sequence twice against a fresh system, and asserts the
retry adds **no new effects** (the [`IdempotentEffectRecorder`](#4-effect-observation-testing-via-idempotenteffectrecorder)
snapshots match). On failure the action sequence is shrunk to the minimal one
that breaks retry-safety — the seed of model-based testing:

```swift
@Test func handlerIsEffectIdempotentAcrossSequences() async {
    await assertIdempotentEffectsProperty(
        over: Gen<Int>.int(in: 0 ... 5).array(of: 0 ... 8)
    ) {
        let repo = MockRepo()                          // fresh per trial
        let handler = Handler(repo: repo)
        return (recorders: [repo], apply: { id in await handler.upsert(id) })
    }
}
```

To **replay** a failing property from its reported seed, use
`swift-property-based`'s own trait: `@Test(.fixedSeed("…")) func …`.
