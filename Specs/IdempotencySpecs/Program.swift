import Foundation
import Gherkin

/// Runs programs, in processes of their own.
enum Program {
    /// How long one may take. Each needs about a second, and more on a busy machine.
    private static let timeLimit: TimeInterval = 120

    /// Runs the program at `path` in `folder`, which is also where it keeps its temporary files.
    static func run(_ path: String, _ arguments: [String], in folder: URL) async throws -> ProgramResult {
        await ProgramSlots.shared.take()
        do {
            let result = try await start(path, arguments, in: folder)
            await ProgramSlots.shared.giveBack()
            return result
        } catch {
            await ProgramSlots.shared.giveBack()
            throw error
        }
    }

    private static func start(_ path: String, _ arguments: [String], in folder: URL) async throws -> ProgramResult {
        let run = UUID().uuidString
        let files = ["output", "errors"].map { folder.appendingPathComponent("\(run).\($0)") }
        for file in files {
            try Data().write(to: file)
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.currentDirectoryURL = folder
        process.environment = ProcessInfo.processInfo.environment.merging(["TMPDIR": folder.path]) { $1 }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = try FileHandle(forWritingTo: files[0])
        process.standardError = try FileHandle(forWritingTo: files[1])

        let (ends, end) = AsyncStream.makeStream(of: Void.self)
        process.terminationHandler = { _ in end.finish() }
        try process.run()
        let identifier = process.processIdentifier
        let watch = Task {
            try await Task.sleep(for: .seconds(timeLimit))
            kill(identifier, SIGKILL)
        }
        for await _ in ends {
            // Nothing is ever sent: the stream only ends, when the program does.
        }
        watch.cancel()
        return ProgramResult(
            status: process.terminationStatus,
            wasKilled: process.terminationReason == .uncaughtSignal,
            output: try String(contentsOf: files[0], encoding: .utf8),
            errors: try String(contentsOf: files[1], encoding: .utf8)
        )
    }
}
