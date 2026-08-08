import Foundation

/// Locates and runs helper shell scripts bundled with the app.
enum Scripts {
    /// Path to the venv setup script. Falls back to the source-tree copy for `swift run`.
    static var setupVenv: String {
        if let resource = Bundle.main.resourceURL?
            .appendingPathComponent("setup_venv.sh"),
           FileManager.default.fileExists(atPath: resource.path) {
            return resource.path
        }
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        return cwd.appendingPathComponent("Scripts/setup_venv.sh").path
    }

    static func runSetupScript(_ script: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-c", "chmod +x \(script.shellQuoted) && \(script.shellQuoted)"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw ScriptError.failed(process.terminationStatus)
        }
    }

    enum ScriptError: LocalizedError {
        case failed(Int32)
        var errorDescription: String? {
            switch self {
            case .failed(let code):
                return "Setup script failed with exit code \(code)"
            }
        }
    }
}

extension String {
    var shellQuoted: String {
        "'\(replacingOccurrences(of: "'", with: "'\\''"))'"
    }
}
