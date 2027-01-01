/// How a program ended, and what it wrote.
struct ProgramResult: Sendable {
    /// The code it exited with, or the signal that ended it.
    let status: Int32
    /// Whether a signal ended it.
    let wasKilled: Bool
    /// What it wrote to its standard output.
    let output: String
    /// What it wrote to its standard error.
    let errors: String

    /// Whether it ended by itself and said that all was well.
    var succeeded: Bool {
        status == 0 && !wasKilled
    }
}
