/// What a record is about. Which parts it has depends on its kind.
struct EventPayload: Decodable {
    /// What the record is, such as "function" for a test that was found, or "testEnded".
    let kind: String
    /// The id of the test that was found.
    let id: String?
    /// Its name.
    let name: String?
    /// The id of the test that an event is about.
    let testID: String?
    /// The issue, if the event is that one was recorded.
    let issue: EventIssue?
    /// What Swift Testing says about the event.
    let messages: [EventMessage]?
}
