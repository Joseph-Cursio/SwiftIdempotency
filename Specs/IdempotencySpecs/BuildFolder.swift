import Foundation
import Gherkin

/// What the build of this package left for a compiler to use: SwiftIdempotency's modules, its object files, and the
/// plug-in that expands its macros. They are in the folder that holds the test bundle, so they are always the ones
/// that were built with the tests. SwiftPM has two ways to lay that folder out, and both are read.
struct BuildFolder: Sendable {
    /// The libraries whose code a scenario's program is linked with.
    private static let linkedModules = [
        "SwiftIdempotency", "SwiftIdempotencyTestSupport", "SwiftIdempotencyPropertyBased", "PropertyBased",
    ]

    /// The folder to look for modules in.
    let modules: URL
    /// Every object file of `linkedModules`.
    let objectFiles: [URL]
    /// The executable that expands the macros.
    let macroPlugin: URL

    /// What was built beside the running test bundle. Throws a failure that names what is missing.
    init() throws {
        let folder = Bundle(for: SpecWorld.self).bundleURL.deletingLastPathComponent()
        let manager = FileManager.default
        func exists(_ url: URL) -> Bool {
            manager.fileExists(atPath: url.path)
        }
        let nested = folder.appendingPathComponent("Modules")
        modules = exists(nested.appendingPathComponent("SwiftIdempotency.swiftmodule")) ? nested : folder

        let plugins = ["SwiftIdempotencyMacros", "SwiftIdempotencyMacros-tool"].map(folder.appendingPathComponent)
        guard let plugin = plugins.first(where: exists) else {
            throw StepFailure("The macros' plug-in isn't in \(folder.path), where the tests were built.")
        }
        macroPlugin = plugin

        objectFiles = try Self.linkedModules.flatMap { module in
            let whole = folder.appendingPathComponent("\(module).o")
            if exists(whole) {
                return [whole]
            }
            let parts = folder.appendingPathComponent("\(module).build")
            let files = ((try? manager.subpathsOfDirectory(atPath: parts.path)) ?? []).filter { $0.hasSuffix(".o") }
            guard !files.isEmpty else {
                throw StepFailure("\(module)'s object files aren't in \(folder.path), where the tests were built.")
            }
            return files.sorted().map(parts.appendingPathComponent)
        }
    }
}
