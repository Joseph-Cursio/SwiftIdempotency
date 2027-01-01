/// What a record says about an issue.
struct EventIssue: Decodable {
    /// Whether the test said that it expects the issue, with `withKnownIssue`. Such an issue doesn't fail the test.
    let isKnown: Bool
}
