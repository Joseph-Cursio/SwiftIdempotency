# Step vocabulary

The phrases that the features in `Features/` may use, and what each one means. There are few, because most of a scenario is Swift code that a reader can copy and try. Add a phrase only when none of these can say it. `StepsDocumentTests` fails if this list and the step definitions, in `IdempotencySpecs/IdempotencySteps.swift` and its extensions, differ.

A phrase is literal text with two kinds of parameter: `{int}` is a whole number, and `{string}` is text in double or single quotes.

## A Swift file

The code is what someone who uses the package would write. It is compiled by the Mac's own Swift compiler, in Swift 6 mode, against the library that was built with the specs. Each scenario has a folder of its own, which is deleted afterwards.

These imports are added above the code, so that the features don't repeat them: `Foundation`, `Testing`, `PropertyBased`, `SwiftIdempotency`, `SwiftIdempotencyTestSupport` and `SwiftIdempotencyPropertyBased`.

| Phrase | Means |
|---|---|
| `Given the Swift file:` and a doc string | The code of the scenario. |
| `When it is compiled` | The compiler checks the file, and it isn't run. |
| `When it is run` | The file is compiled and run as a program. One that doesn't compile, crashes or exits with an error fails the step. |
| `When its tests are run` | The file is compiled, and its tests are run as `swift test` runs them, in a process of their own. One that doesn't compile fails the step. |

## What the compiler says

| Phrase | Means |
|---|---|
| `Then it compiles without a warning` | No error and no warning. |
| `Then it doesn't compile, with these errors:` and a table with the columns `at` and `mentions` | Every error, each in a row of its own: the whole line of code it is at, and part of its message. An error that isn't in the table fails the step. If the error is in code that a macro wrote, the line is the macro's. |
| `Then it compiles, with these warnings:` and a table with the same columns | The same for every warning. An error fails the step. |

## What happened

| Phrase | Means |
|---|---|
| `Then it prints:` and a doc string | Everything the program printed. |
| `Then the results are:` and a table with the columns `test` and `result` | Every test of the file, the ones that a macro wrote too, in any order. `passed` and `failed` are what Swift Testing says, so a test whose only issues are inside `withKnownIssue` has passed. `stopped the run` is a test that had started when the process ended, and `never ran` is one that hadn't. |
| `Then {string} reports {int} issue` | How many failures that test recorded. Those inside `withKnownIssue` don't count. |
| `Then the report of {string} mentions {string}` | Part of what one of that test's failures says. |
| `Then the run stops, and says:` and a doc string | The process ended before all tests had their turn, and this is part of its last words. |
| `Then the tests print:` and a doc string | Every line that the tests printed and that starts with `> `, which keeps them apart from Swift Testing's own. |

## Fluent models

These call the library directly, from the specs' own code.

| Phrase | Means |
|---|---|
| `Given a Fluent model that was saved with the id {string}` | A model that has this id, a UUID. Saving is what gives a model its id, and the scenarios have no database, so the id is put in. |
| `Given a Fluent model that hasn't been saved` | A model with no id. |
| `When a key is made from the model` | `IdempotencyKey(fromFluentModel:)`. |
| `Then the key is {string}` | The whole text of the key. |
| `Then no key is made, as the model has no id` | It threw Fluent's `idRequired` error. Any other error fails the step. |
