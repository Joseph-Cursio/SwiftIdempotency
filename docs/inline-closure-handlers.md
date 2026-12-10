# Migrating inline-closure handlers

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
