import Foundation

/// Keeps the scenarios, which run in parallel, from starting more compilers at once than the Mac has cores.
actor ProgramSlots {
    /// The one that every scenario shares.
    static let shared = ProgramSlots()

    private var free = ProcessInfo.processInfo.activeProcessorCount
    private var waiting: [CheckedContinuation<Void, Never>] = []

    /// Waits for a turn.
    func take() async {
        if free > 0 {
            free -= 1
        } else {
            await withCheckedContinuation { waiting.append($0) }
        }
    }

    /// Lets the next one have its turn.
    func giveBack() {
        if waiting.isEmpty {
            free += 1
        } else {
            waiting.removeFirst().resume()
        }
    }
}
