import Foundation
import Gherkin
import Testing

/// The Swift file of a scenario, as someone who uses SwiftIdempotency would write it. It is compiled by the real
/// compiler, against the library that was built with these tests, in a folder of its own.
struct UserCode: Sendable {
    /// What the steps write above the code, on one line so that it can be taken off a line number.
    private static let imports = [
        "Foundation", "PropertyBased", "SwiftIdempotency", "SwiftIdempotencyPropertyBased",
        "SwiftIdempotencyTestSupport", "Testing",
    ].map { "import \($0)" }.joined(separator: "; ") + "\n"

    /// Runs the tests of a file as `swift test` does. A crash ends the run with the same message, but is turned into
    /// an exit, so that macOS doesn't write a crash report for each scenario that shows one.
    private static let testRunner = """
        import Darwin
        import Testing

        @main
        enum Runner {
            static func main() async {
                for crash in [SIGTRAP, SIGILL, SIGABRT] {
                    signal(crash) { _exit(128 + $0) }
                }
                await Testing.__swiftPMEntryPoint() as Never
            }
        }
        """

    /// The code in the feature.
    let source: String
    /// The language mode it is compiled in.
    var languageMode = "6"

    /// What the compiler says about the file. Nothing is linked or run.
    func diagnostics() async throws -> [Diagnostic] {
        try await inNewFolder { folder in
            let file = try write(source, to: "Feature.swift", in: folder)
            return try await compile([file], in: folder, options: ["-typecheck", "-parse-as-library"]).diagnostics
        }
    }

    /// What the file prints when it is run as a program.
    func output() async throws -> String {
        try await inNewFolder { folder in
            let file = try write(source, to: "main.swift", in: folder)
            let program = try await link([file], in: folder, options: [])
            let result = try await Program.run(program.path, [], in: folder)
            try expect(result.succeeded, "The program didn't end well (\(result.status)).\n\(result.errors)")
            return result.output
        }
    }

    /// How the file's tests go.
    func testReport() async throws -> TestReport {
        try await inNewFolder { folder in
            let file = try write(source, to: "Feature.swift", in: folder)
            let runner = folder.appendingPathComponent("Runner.swift")
            try Self.testRunner.write(to: runner, atomically: true, encoding: .utf8)
            let program = try await link([file, runner], in: folder, options: ["-parse-as-library"])
            let events = folder.appendingPathComponent("events.jsonl")
            let arguments = ["--event-stream-output-path", events.path, "--event-stream-version", "0"]
            let result = try await Program.run(program.path, arguments, in: folder)
            return try TestReport(events: String(contentsOf: events, encoding: .utf8), program: result)
        }
    }

    /// The text of line `number` of the compiled file, without the spaces around it.
    func line(_ number: Int?) -> String {
        let lines = source.components(separatedBy: "\n")
        guard let number, lines.indices.contains(number - 2) else {
            return "(not in the file)"
        }
        return lines[number - 2].trimmingCharacters(in: .whitespaces)
    }

    private func inNewFolder<Value>(_ body: (URL) async throws -> Value) async throws -> Value {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("IdempotencySpecs-\(UUID().uuidString)")
            .resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        return try await body(folder)
    }

    private func write(_ code: String, to name: String, in folder: URL) throws -> URL {
        let file = folder.appendingPathComponent(name)
        try (Self.imports + code).write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    /// Makes a program of `files`, which must compile.
    private func link(_ files: [URL], in folder: URL, options: [String]) async throws -> URL {
        let program = folder.appendingPathComponent("program")
        let (result, diagnostics) = try await compile(
            files,
            in: folder,
            options: options + ["-o", program.path] + BuildFolder().objectFiles.map(\.path)
        )
        let errors = diagnostics.filter { $0.severity == "error" }.map { "  \(line($0.line)): \($0.message)" }
        try expect(result.succeeded, "The file doesn't compile.\n" + (errors.isEmpty ? [result.errors] : errors)
            .joined(separator: "\n"))
        return program
    }

    private func compile(
        _ files: [URL],
        in folder: URL,
        options: [String]
    ) async throws -> (result: ProgramResult, diagnostics: [Diagnostic]) {
        let build = try BuildFolder()
        let toolchain = try await Toolchain.shared()
        let result = try await Program.run(
            toolchain.compiler.path,
            toolchain.options + options + [
                "-swift-version", languageMode,
                "-diagnostic-style=llvm",
                "-I", build.modules.path,
                "-load-plugin-executable", "\(build.macroPlugin.path)#SwiftIdempotencyMacros",
            ] + files.map(\.path),
            in: folder
        )
        let diagnostics = files.flatMap { Diagnostic.all(in: result.errors + result.output, about: $0.path) }
        let hasError = diagnostics.contains { $0.severity == "error" }
        try expect(result.succeeded || hasError, "The compiler failed, and said:\n\(result.errors)")
        return (result, diagnostics)
    }
}
