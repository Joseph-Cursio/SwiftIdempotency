import Foundation

/// An error or a warning of the compiler, and the line of the feature's code it belongs to.
struct Diagnostic: Equatable, Sendable {
    /// "error" or "warning".
    let severity: String
    /// What the compiler said.
    let message: String
    /// The number of the line, in the file that was compiled. For code that a macro wrote, that is the macro's line.
    let line: Int?

    /// The errors and warnings in what the compiler wrote about the file at `path`. An error in code that a macro
    /// wrote is followed by a note that says where the macro is.
    static func all(in text: String, about path: String) -> [Self] {
        let header = #/^(?<file>.+?):(?<line>\d+):\d+: (?<severity>error|warning|note): (?<message>.*)$/#
        var found: [Self] = []
        var isInMacro = false
        for row in text.components(separatedBy: "\n") {
            guard let match = row.wholeMatch(of: header) else {
                if row.hasPrefix("error: ") || row.hasPrefix("<unknown>:0: error: ") {
                    found.append(Self(severity: "error", message: row, line: nil))
                }
                continue
            }
            let isInFile = match.file == path
            let place = isInFile ? Int(match.line) : nil
            if match.severity == "note" {
                if isInMacro, isInFile, let last = found.popLast() {
                    found.append(Self(severity: last.severity, message: last.message, line: place))
                    isInMacro = false
                }
            } else {
                found.append(Self(severity: String(match.severity), message: String(match.message), line: place))
                isInMacro = !isInFile
            }
        }
        return found
    }
}
