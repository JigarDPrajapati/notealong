import Foundation

enum AppPaths {
    static var appSupportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("NoteAlong", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var recordingsDir: URL {
        let dir = appSupportDir.appendingPathComponent("Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var venvPython: URL {
        appSupportDir.appendingPathComponent("venv/bin/python")
    }

    static var transcribeScript: URL {
        if let resource = Bundle.main.resourceURL?
            .appendingPathComponent("transcribe.py"),
           FileManager.default.fileExists(atPath: resource.path) {
            return resource
        }
        // Fallback for `swift run` (no app bundle): Resources next to the package root.
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let candidate = cwd.appendingPathComponent("Resources/transcribe.py")
        return candidate
    }

    static var sessionsFile: URL {
        appSupportDir.appendingPathComponent("sessions.json")
    }
}
