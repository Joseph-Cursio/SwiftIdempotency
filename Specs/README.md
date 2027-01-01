# Specs: living documentation

What SwiftIdempotency does, written as Gherkin scenarios that run as tests, so the documentation can't quietly become wrong. Most scenarios give a piece of Swift code that someone who uses the package could write, and say what the compiler or the tests make of it. Where the package falls short of its own documentation, the scenario says what should happen and is tagged `@wip`, with a link to its issue.

[OUTCOMES.md](OUTCOMES.md) groups the features by what they let a developer do, and says what is missing. Start there to choose what to work on.

## Running them

The specs are a package of their own, so `swift test` at the top of the repository doesn't run them. From there:

```
swift test --package-path Specs
```

It needs a Mac with Xcode, because the steps compile the code in the features with the installed Swift compiler. They were written with Swift 6.4.4, and older versions weren't tried. The first build fetches the packages and takes about half a minute. After that a run takes a few seconds and needs no network.

Each scenario is a test case, named by its file, line and name. A failure says which step failed and why, and points at the step's line in the `.feature` file. A run that passes reports some known issues: those are the `@wip` scenarios.

Some scenarios show a check that stops the whole test run. They run their code in a process of its own, so this run goes on.

## Layout

```
Specs/
  README.md     this file
  OUTCOMES.md   what developers should be able to do, the features behind each outcome, and what is missing
  STEPS.md      the step vocabulary: every phrase a feature may use, and what it means
  Package.swift
  Features/
    keys/
      idempotency_key.feature           what can be used as a retry key
      fluent_key.feature                keys for Fluent models
      swiftdata_key.feature             keys for SwiftData models
    macros/
      markers.feature                   the seven attributes, such as @Idempotent
      externally_idempotent_by.feature  naming the parameter that carries the key
      idempotency_tests.feature         the tests that @IdempotencyTests writes
      assert_idempotent.feature         comparing the results of two runs
    effects/
      assert_idempotent_effects.feature counting what a handler does
      what_a_failure_does.feature       what a failed check does to the other tests
      what_a_pass_misses.feature        what a passing check doesn't tell you
    properties/
      generated_inputs.feature          many inputs, and the smallest that fails
  IdempotencySpecs/                     the step definitions, and the tests that run every feature
```

The features are read and run by [SwiftGherkin](https://github.com/Joseph-Cursio/SwiftGherkin). It knows English keywords only.

## Reading a feature

- A `Rule:` groups the scenarios that show one rule.
- The code after `Given the Swift file:` leaves out its imports. [STEPS.md](STEPS.md#a-swift-file) lists them.
- `@wip` marks a scenario that isn't expected to pass yet. Once it passes, its test fails and says to take the tag off.
- `@undecided` marks a scenario that states what happens today, which may not be what should happen. Its comment says what the question is. It runs like any other.

Every `@wip` and `@undecided` scenario has the link to its issue on the line above the tag. To list them:

```
grep -rn -B1 -A1 -E '@(wip|undecided)$' Specs/Features
```

## The tests that keep this true

- `OutcomesPageTests` fails if OUTCOMES.md leaves a feature out, or links to one that isn't there.
- `OpenScenarioTests` fails if a `@wip` or `@undecided` scenario has no link to an issue.
- `StepsDocumentTests` fails if STEPS.md and the step definitions differ.
- `TutorialTests` takes the finished handler out of TUTORIAL.md, and fails if it charges twice when two deliveries overlap.
- `FalseStatementTests` gives each kind of check something false, and fails if the check lets it pass.

## Why a package of its own

The library says that it works from Swift 5.10, and SwiftGherkin needs 6.1. In a package of their own, the specs leave the library's `Package.swift` and `Package.resolved` as they are, and nobody who depends on SwiftIdempotency gets another dependency.

## What has no scenario

- **The advice for Vapor, Hummingbird and AWS Lambda.** It would need those packages.
- **What SwiftProjectLint does with the attributes.** That program has specs in its own repository.
- **The exact text of the compiler's messages.** A scenario names the part that tells you what is wrong.
- **Platforms other than macOS.**
