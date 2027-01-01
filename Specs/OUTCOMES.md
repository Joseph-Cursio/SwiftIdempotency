# Desired outcomes

What developers should be able to do with SwiftIdempotency, the features that serve each outcome, and what is missing. **Eight of the nine outcomes have features. The one without is adding the package and keeping it up to date.** The checks find what the docs say they find. What falls short is mostly around them: a failed check can end the whole test run, some tests that are written for you don't compile, and the docs promise too much in several places. To choose what to do, start with [What to work on next](#what-to-work-on-next).

SwiftIdempotency is for Swift developers whose code can be run twice for one event, such as a webhook that is sent again, a retried order or a queue message. They want to be sure that nobody is charged or emailed twice. Code that is safe to run twice is called *idempotent*. A *retry key* is a value sent with a request, so that the receiver can tell a repeat from a new request.

Outcomes 1 to 8 need nothing but this package. Outcome 9 is mostly for people who also use [SwiftProjectLint](https://github.com/Joseph-Cursio/SwiftProjectLint), a separate program that reads code and warns about it. This page calls it the linter.

A *feature* here is a file of *scenarios*, examples that [run as tests](README.md#running-them). Each is listed once, under the outcome it mainly serves. What falls short has one of these names:

- A **gap** is something the docs promise that no scenario shows. It may work, and may have unit tests.
- A **mismatch** is something the docs promise that the package doesn't do.
- **Not met** is where the package does what its docs say, and that isn't enough.
- An **open question** is one that nobody has decided yet.

**How far to trust this page.** The gaps were found by reading the README and the user docs, and by trying what they say, on 31 December 2026 and 1 January 2027, with Swift 6.4.4 on a Mac. Where something comes only from reading, the entry says so. It is about `main`. The latest release, 0.4.3, has the same code apart from comments.

## What to work on next

The most serious first, as judged from this page on 1 January 2027. The order is a suggestion. The first two can lead to a second charge without anyone noticing. People do notice the other three.

1. **The tutorial ends with a handler that can charge twice.** If the same event arrives again while the first one is still being handled, both can charge. The tutorial calls the handler idempotent, and its tests pass. *Docs, small: a warning in the tutorial, and a line where the docs say what the checks can't detect.* [Issue 43](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/43), [outcome 6](#6-i-know-what-a-passing-check-doesnt-tell-me).
2. **The docs say that the linter catches a random key in disguise, and it doesn't.** Someone who reads that `IdempotencyKey(fromAuditedString: UUID().uuidString)` is caught may not look for it in review. *Decision first:* should the linter learn it, or should the docs stop saying so? *The docs are small: three places.* [Issue 42](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/42), [outcome 1](#1-i-cant-use-a-new-random-value-as-a-retry-key-by-mistake).
3. **A failed `#assertIdempotent` ends the whole test run.** The tests that hadn't finished give no result, and the way round it in the reference doesn't work. *Fix, already decided below. Medium: the library would have to report through Swift Testing, which its main product doesn't use today.* [Issue 44](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/44), [outcome 3](#3-when-a-check-fails-i-see-what-was-done-twice-and-my-other-tests-still-run).
4. **`@IdempotencyTests` can stop all the tests from building.** It does so for a function that returns nothing, which is the reference's own example, and for a static one, among others. *Fix, medium: one function writes the test, and it has several cases to learn.* Issues [45](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/45) and [46](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/46), [outcome 5](#5-i-get-tests-for-my-simple-functions-without-writing-them-and-im-told-which-got-none).
5. **The README says Swift 5.10, and the package can't be fetched with it.** A package that every user downloads needs Swift 6.1. This comes from reading the manifests, and wasn't tried with an older Swift. *Docs, small: one sentence and a table row.* [Issue 36](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/36), [outcome 8](#8-i-can-add-the-package-and-keep-it-up-to-date-without-trouble).

One more would go unnoticed: a check that returns a SwiftData model passes even if what is in the model has changed. It isn't in the list, because the docs say to copy what matters into a struct, and whoever does that isn't affected. [Issue 51](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/51), [outcome 7](#7-it-works-with-my-framework).

## Decisions taken for now

These are the owner's guesses of 31 December 2026, kept here so that they are easy to change.

- **Who is the package for?** Everyone whose code can run twice, also without SwiftProjectLint. So the outcomes that work without the linter come first.
- **What should a failed `#assertIdempotent` do?** Fail only its own test, and let the others run. Today it ends the run, so that is listed as falling short.

## 1. I can't use a new random value as a retry key by mistake

- **Features:** [idempotency_key](Features/keys/idempotency_key.feature).
- **Mismatch:** `IdempotencyKey(fromAuditedString: UUID().uuidString)` compiles, and the docs say that [the linter catches it](../docs/tiers.md#when-the-linter-still-helps). It [doesn't](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/42). Tried with SwiftProjectLint as it was on 31 December 2026. It does catch `UUID().uuidString` where the key is a plain `String`.
- **Not met:** a key can be made from anything with an `id`, also from something that makes a new `id` each time it is created. Then each retry has a new key. The docs ask for an `id` that stays the same, and [nothing checks it](Features/keys/idempotency_key.feature).
- **Open question:** should order 1 and refund 1 [get the same key](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/48)? Today they do, because the key holds only the `id`.
- **Met when:** a retry with a new key doesn't compile, or is caught before it ships. Not measured.

## 2. When running my code twice does something twice, a test fails

- **Features:** [assert_idempotent_effects](Features/effects/assert_idempotent_effects.feature) and [assert_idempotent](Features/macros/assert_idempotent.feature). The first counts what the code does, and the second compares what it returns.
- **Not met:** to count what a handler does, you write a stand-in for each thing it uses, such as the mail server. That needs code where the real one [can be swapped out](../USER_GUIDE.md#tier-4-presupposes-a-protocol-injected-repository).
- **Gap:** comparing two JSON responses, which the docs say to [decode first](../docs/tiers.md#comparing-structured-responses). The advice is right: encoding the same struct 2,000 times in one program gave several different texts.
- **Met when:** a handler that repeats its work fails a test before it ships.
  - The nearest evidence is from April 2026. Mistakes already known from real servers were rebuilt as small handlers in copies of those projects, and the check caught them, for example in [Penny](../docs/penny-package-trial/bug-sweep-findings.md) and [VernissageServer](../docs/vernissage-server-package-trial/bug-sweep-findings.md). The trials were the maintainer's own, and none of them shows a new mistake being found.

## 3. When a check fails, I see what was done twice, and my other tests still run

- **Features:** [what_a_failure_does](Features/effects/what_a_failure_does.feature). Two of its four scenarios are unfinished.
- **Mismatch:** the reference says that `withKnownIssue` keeps a failed `#assertIdempotent` from [ending the run](../REFERENCE.md#failure-mode). It [doesn't](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/44).
- **Not met:**
  - A failed `#assertIdempotent` [ends the run](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/44), as the docs say. Its message doesn't show the two results.
  - A failed `assertIdempotentEffects` ends the run too, unless you pass `failureMode: .issueRecord`. Its message does say which recorder changed, and by how much.
- **Met when:** one failed check costs one test, and its report is enough to find the cause. Not measured.

## 4. I get the smallest input that breaks my function

- **Features:** [generated_inputs](Features/properties/generated_inputs.feature).
- **Not met:** you have to say how to make the inputs, with a generator from [swift-property-based](https://github.com/x-sheep/swift-property-based). The docs show two, one for a number and one for a list of numbers, and the reference [has no section](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/35) for these checks.
- **Met when:** someone finds a mistake in their own code from the input in the report. Not measured.

## 5. I get tests for my simple functions without writing them, and I'm told which got none

- **Features:** [idempotency_tests](Features/macros/idempotency_tests.feature). Three of its rules have unfinished or undecided scenarios.
- **Mismatches:**
  - The test for a function that returns nothing [doesn't compile](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/45), though the reference [shows one](../REFERENCE.md#idempotencytests). Until it is taken out, no test in that target can run.
  - The same goes for functions that are [static, changing (`mutating`) or on the main actor](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/46), and for a few rarer kinds.
  - A function marked `@SwiftIdempotency.Idempotent` [gets no test](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/40). If others in the group do, nothing says so.
- **Not met:**
  - A function that needs an argument gets no test, and a warning says so. You write that one yourself, [with generated inputs](../docs/tiers.md#5-property-based-idempotence-testing-via-swiftidempotencypropertybased-v040).
  - A function in an `extension` of the group gets no test either, and nothing says so. A macro can't see an extension.
- **Open question:** should a function [inside `#if`](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/47) get a test, or a warning? Today it gets neither.
- **Met when:** every function marked `@Idempotent` in a group has a test that runs, or a warning. Not yet, as the list above shows.

## 6. I know what a passing check doesn't tell me

- **Features:** [what_a_pass_misses](Features/effects/what_a_pass_misses.feature).
- **Mismatch:** the tutorial says that its last handler [is now idempotent](../TUTORIAL.md#fix-the-handler). It [can charge twice](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/43) when two deliveries of one event overlap. Tried: with a database stand-in that takes a thousandth of a second to answer, it did so in 1,000 of 1,000 tries.
- **Not met:**
  - Only the reference says that the checks [don't look for overlapping calls](../REFERENCE.md#qa-addressing-common-critiques), near its end. The page on [what `#assertIdempotent` can't detect](../docs/tiers.md#what-assertidempotent-cannot-detect) leaves it out.
  - No user doc says that work which a handler starts and doesn't wait for is missed too.
- **Met when:** nobody ships a repeated charge because a check was green. Not measured.

## 7. It works with my framework

- **Features:** [fluent_key](Features/keys/fluent_key.feature) and [swiftdata_key](Features/keys/swiftdata_key.feature).
- **Mismatch:** the docs say that a SwiftData model [can't be returned](../docs/swiftdata.md#assertidempotent-on-swiftdata-model-returns) from `#assertIdempotent`. It can, and the check then passes even if the handler changed what is in it, as a scenario of [outcome 6](#6-i-know-what-a-passing-check-doesnt-tell-me) shows. [Issue 51](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/51).
- **Gaps:**
  - checking a handler that returns a [Fluent](../docs/fluent.md#assertidempotent-on-model-returns-needs-an-equatable-projection) or [SwiftData](../docs/swiftdata.md#assertidempotent-on-swiftdata-model-returns) model, by copying what matters into a struct. The repository's [examples](../examples) have tests for this with SwiftData, and they pass;
  - the advice for [Vapor and Hummingbird](../USER_GUIDE.md#integrating-with-vapor-and-hummingbird), and for [AWS Lambda](../USER_GUIDE.md#integrating-with-aws-lambda). It is [in several places](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/36) that have begun to differ. It wasn't tried for this page.
- **Met when:** someone follows the guide for their framework, and the check runs on a handler of their own.
  - In April 2026 the maintainer added the package to copies of other people's projects, among them servers with [Vapor](../docs/luka-vapor-package-trial/trial-findings.md) and [Hummingbird](../docs/hummingbird-auth-jwt-package-trial/trial-findings.md), and an [iOS app with SwiftData](../docs/vreader-package-trial/trial-findings.md). The tests written for it passed.

## 8. I can add the package and keep it up to date without trouble

- **Features:** none. Tried by hand: from an empty folder, [the tutorial](../TUTORIAL.md) works as written with 0.4.3, with some compiler warnings about its test code. The first build took 24 seconds.
- **Mismatches:**
  - The README says [Swift 5.10 or later](../README.md#installation). [The packages it needs](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/36) ask for more. This comes from reading their manifests.
  - The docs call two products opt-in, and say that they [pull in](../REFERENCE.md#library-products) Fluent's library and swift-property-based. But [everyone downloads both](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/50), 13 packages in all. Only the products you use are built.
- **Not met:**
  - Nothing runs the tests [on a pull request](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/33), so a change can break `main` without anyone seeing it.
  - The [release notes of 0.4.0](../docs/release-notes/v0.4.0.md), which say what to do when you update from 0.3, are only in the repository. Neither the README nor the [releases page](https://github.com/Joseph-Cursio/SwiftIdempotency/releases) leads to them. What changed in 0.4.1 and 0.4.2 is said only in their git tags.
- **Met when:** someone new gets from the README to a passing test of their own, and an update doesn't break it. Not measured.

## 9. I can write down which functions are safe to repeat, and people and tools can read it

- **Features:** [markers](Features/macros/markers.feature) and [externally_idempotent_by](Features/macros/externally_idempotent_by.feature).
- **Gap:** everything that [the linter does with the attributes](../README.md#coordination-with-swiftprojectlint). That belongs in its own repository. Tried by hand: it read `@Idempotent` and `@NonIdempotent`, and warned about an `@Idempotent` function that calls one that isn't.
- **Not met:** without the linter, a wrong attribute [isn't noticed](Features/macros/markers.feature). The README says so.
- **Open question:** should a wrong name in `@ExternallyIdempotent(by:)` be refused [on an `init` or a `subscript`](https://github.com/Joseph-Cursio/SwiftIdempotency/issues/49) too? Today only functions are checked.
- **Met when:** the callers of a marked function are checked, or its reader knows what it promises. Not measured.
