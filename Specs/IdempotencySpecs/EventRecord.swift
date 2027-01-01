/// The parts of Swift Testing's event records that are used here.
struct EventRecord: Decodable {
    /// What happened, or a test that was found.
    let payload: EventPayload
}
