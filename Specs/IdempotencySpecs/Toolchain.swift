import Foundation
import Gherkin

/// The Swift compiler, and the options it needs to find the system's libraries and Swift Testing.
struct Toolchain: Sendable {
    /// The compiler.
    let compiler: URL
    /// What every call to it needs, whatever the code.
    let options: [String]

    private static let found = Task { try await Self.find() }

    /// The toolchain `xcrun` chooses, which is the one `swift test` uses. Looked for once.
    static func shared() async throws -> Self {
        try await found.value
    }

    private static func find() async throws -> Self {
        let swiftc = URL(fileURLWithPath: try await xcrun("--find", "swiftc"))
        let platform = URL(fileURLWithPath: try await xcrun("--sdk", "macosx", "--show-sdk-platform-path"))
            .appendingPathComponent("Developer")
        let frameworks = platform.appendingPathComponent("Library/Frameworks").path
        let libraries = platform.appendingPathComponent("usr/lib").path
        let plugins = swiftc
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("lib/swift/host/plugins/testing")
            .path
        return Self(
            compiler: swiftc,
            options: [
                "-sdk", try await xcrun("--sdk", "macosx", "--show-sdk-path"),
                "-target", "\(try await architecture())-apple-macosx14.0",
                "-F", frameworks, "-I", libraries, "-L", libraries,
                "-plugin-path", plugins,
                "-Xlinker", "-rpath", "-Xlinker", frameworks,
                "-Xlinker", "-rpath", "-Xlinker", libraries,
            ]
        )
    }

    private static func xcrun(_ arguments: String...) async throws -> String {
        try await answer("/usr/bin/xcrun", arguments)
    }

    private static func architecture() async throws -> String {
        try await answer("/usr/bin/uname", ["-m"])
    }

    private static func answer(_ program: String, _ arguments: [String]) async throws -> String {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("IdempotencySpecs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let result = try await Program.run(program, arguments, in: folder)
        try expect(result.succeeded, "\(program) \(arguments.joined(separator: " ")) failed.\n\(result.errors)")
        return result.output.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
