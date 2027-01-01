import Testing

/// A scenario that says something false, and what its last step should answer. A step that had stopped checking would
/// let it pass.
struct FalseStatement: CustomTestStringConvertible, Sendable {
    let testDescription: String
    /// The steps, as a feature has them.
    let steps: String
    /// Part of what the failing step says.
    let answer: String

    static let all: [Self] = compiling + running + fluent

    private static let compiling = [
        Self(
            testDescription: "A file with an error compiles",
            steps: code("let key: IdempotencyKey = UUID()") + """
                When it is compiled
                Then it compiles without a warning
                """,
            answer: "cannot convert value of type 'UUID'"
        ),
        Self(
            testDescription: "An error is for another reason",
            steps: code("let key: IdempotencyKey = UUID()") + """
                When it is compiled
                Then it doesn't compile, with these errors:
                  | at                               | mentions |
                  | let key: IdempotencyKey = UUID() | 'Date'   |
                """,
            answer: "There is no error at"
        ),
        Self(
            testDescription: "A file with two errors has one",
            steps: code("let one: IdempotencyKey = UUID()\nlet two: IdempotencyKey = Date()") + """
                When it is compiled
                Then it doesn't compile, with these errors:
                  | at                               | mentions |
                  | let one: IdempotencyKey = UUID() | 'UUID'   |
                """,
            answer: "The feature leaves out"
        ),
        Self(
            testDescription: "A file with no warning has one",
            steps: code("let number = 1") + """
                When it is compiled
                Then it compiles, with these warnings:
                  | at             | mentions |
                  | let number = 1 | unused   |
                """,
            answer: "There is no warning at"
        ),
    ]

    private static let running = [
        Self(
            testDescription: "A program prints something else",
            steps: code("print(1)") + "When it is run\nThen it prints:\n  ```\n  2\n  ```\n",
            answer: "What it prints"
        ),
        Self(
            testDescription: "A failed test passed",
            steps: aFailedTest + results("| fails() | passed |"),
            answer: "+ | fails() | failed |"
        ),
        Self(
            testDescription: "A test with only a known issue failed",
            steps: code("@Test func known() { withKnownIssue { #expect(1 == 2) } }") + "When its tests are run\n"
                + results("| known() | failed |"),
            answer: "+ | known() | passed |"
        ),
        Self(
            testDescription: "There is one test fewer",
            steps: code("@Test func one() {}\n@Test func two() {}") + "When its tests are run\n"
                + results("| one() | passed |"),
            answer: "the result has 2 rows"
        ),
        Self(
            testDescription: "A report mentions something else",
            steps: aFailedTest + #"Then the report of "fails()" mentions "1 == 3""#,
            answer: "No issue of fails() mentions"
        ),
        Self(
            testDescription: "A test reports one issue more",
            steps: aFailedTest + #"Then "fails()" reports 2 issue"#,
            answer: "The number of issues"
        ),
        Self(
            testDescription: "A run that ended stopped",
            steps: aFailedTest + "Then the run stops, and says:\n  ```\n  \n  ```\n",
            answer: "The run didn't stop"
        ),
        Self(
            testDescription: "A run that stopped said something else",
            steps: code("@Test func crash() { fatalError(\"one\") }") + "When its tests are run\n"
                + "Then the run stops, and says:\n  ```\n  two\n  ```\n",
            answer: "The run stopped, but said"
        ),
        Self(
            testDescription: "The tests print something else",
            steps: code("@Test func prints() { print(\"> 1\") }") + "When its tests are run\n"
                + "Then the tests print:\n  ```\n  > 2\n  ```\n",
            answer: "What the tests print"
        ),
    ]

    private static let fluent = [
        Self(
            testDescription: "A model gives another key",
            steps: """
                Given a Fluent model that was saved with the id "6F1C1F0E-0000-4000-8000-000000000001"
                When a key is made from the model
                Then the key is "6F1C1F0E-0000-4000-8000-000000000002"
                """,
            answer: "The key"
        ),
        Self(
            testDescription: "A saved model gives no key",
            steps: """
                Given a Fluent model that was saved with the id "6F1C1F0E-0000-4000-8000-000000000001"
                When a key is made from the model
                Then no key is made, as the model has no id
                """,
            answer: "A key was made"
        ),
        Self(
            testDescription: "A model that wasn't saved gives a key",
            steps: """
                Given a Fluent model that hasn't been saved
                When a key is made from the model
                Then the key is "6F1C1F0E-0000-4000-8000-000000000001"
                """,
            answer: "ID required"
        ),
    ]

    private static let aFailedTest = code("@Test func fails() { #expect(1 == 2) }") + "When its tests are run\n"

    private static func code(_ source: String) -> String {
        "Given the Swift file:\n  ```swift\n"
            + source.split(separator: "\n").map { "  \($0)\n" }.joined() + "  ```\n"
    }

    private static func results(_ row: String) -> String {
        "Then the results are:\n  | test | result |\n  \(row)\n"
    }
}
