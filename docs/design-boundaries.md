# Design boundaries

**What this package does:**
- Compile-time type enforcement via `IdempotencyKey`
- Recognisable attribute names for hand-written and linter-consumed
  annotations
- Test-time scaffolding via `@IdempotencyTests` extension-macro
  expansion (`@Idempotent` members callable with no arguments),
  `#assertIdempotent` expression macro (sync + async overloads), and
  `assertIdempotentEffects` + `IdempotentEffectRecorder` for effect
  observation

**What this package does NOT do:**
- **Production-runtime instrumentation.** Macros cannot inject into every
  call site silently. Runtime safety is covered by compile-time (types),
  test-time (generated / explicit tests), and lint-time (SwiftProjectLint
  rules) — not production AOP.
- **Auto-generated mocks or dependency injection.** The test that
  `@IdempotencyTests` generates calls the function
  literally twice. If your function touches the filesystem or a real
  database, you're responsible for test isolation.
- **Parameterised `@IdempotencyTests` expansion.** Only `@Idempotent`
  members callable with no arguments get auto-generated tests. Parameterised
  functions use `assertIdempotentProperty` from
  `SwiftIdempotencyPropertyBased` (v0.4.0) over a generator of their
  arguments (see [§5](tiers.md#5-property-based-idempotence-testing-via-swiftidempotencypropertybased-v040)),
  or `#assertIdempotent` at test sites. An `@IdempotencyTests(inputs:)`
  mode is deferred: the macro can't invent a generator for an arbitrary
  parameter type, so the adopter would still have to supply one.
- **Dynamic equivalence checking inside `@IdempotencyTests`
  auto-generation.** The auto-generated tests use Option C semantics
  — same return value + no throw on second call — and do not inject
  mocks. Side-effect equivalence (Option B) ships as a separate
  opt-in helper, `assertIdempotentEffects` + `IdempotentEffectRecorder`
  (see [§"Effect-observation testing"](tiers.md#4-effect-observation-testing-via-idempotenteffectrecorder)), but adopters wire it up
  manually at test sites; the macro-generated path doesn't reach for
  it. The same goes for `#assertIdempotent`: its built-in semantics are
  return-equality, so handlers without instrumented mocks still pass it
  even when their side effects diverge.
