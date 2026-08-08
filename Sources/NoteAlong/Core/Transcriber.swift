import Foundation

struct TranscriptSegment: Codable, Equatable {
    let start: Double
    let end: Double
    let text: String
}

struct TranscriptResult {
    let language: String?
    let duration: Double?
    let segments: [TranscriptSegment]
}

/// Runs the bundled `transcribe.py` (faster-whisper) sidecar and parses its output.
struct Transcriber {
    enum TranscribeError: LocalizedError {
        case engineMissing
        case nonZeroExit(Int, String)
        case badOutput(String)

        var errorDescription: String? {
            switch self {
            case .engineMissing:
                return "Transcription engine not installed. Run `make setup` (or click Install Engine in Settings)."
            case .nonZeroExit(let code, let message):
                return "Transcription failed (exit \(code)): \(message)"
            case .badOutput(let message):
                return "Transcription returned invalid data: \(message)"
            }
        }
    }

    let pythonPath: URL
    let scriptPath: URL

    var engineReady: Bool {
        FileManager.default.isExecutableFile(atPath: pythonPath.path)
    }

    func transcribe(audioURL: URL, model: String, language: String? = nil) async throws -> TranscriptResult {
        guard engineReady else { throw TranscribeError.engineMissing }

        let outputURL = audioURL.deletingPathExtension().appendingPathExtension("json")
        try? FileManager.default.removeItem(at: outputURL)

        var args = [scriptPath.path, audioURL.path, outputURL.path, "--model", model]
        if let language { args += ["--language", language] }

        let result = try await runProcess(executable: pythonPath.path, arguments: args)

        guard result.status == 0 else {
            throw TranscribeError.nonZeroExit(Int(result.status), result.output)
        }

        guard let data = try? Data(contentsOf: outputURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["status"] as? String == "ok" else {
            throw TranscribeError.badOutput(result.output)
        }

        let languageOut = json["language"] as? String
        let duration = json["duration"] as? Double
        let rawSegments = json["segments"] as? [[String: Any]] ?? []
        let segments = rawSegments.compactMap { raw -> TranscriptSegment? in
            guard let start = raw["start"] as? Double,
                  let end = raw["end"] as? Double,
                  let text = raw["text"] as? String else { return nil }
            return TranscriptSegment(start: start, end: end, text: text)
        }

        return TranscriptResult(language: languageOut, duration: duration, segments: segments)
    }

    private func runProcess(executable: String, arguments: [String]) async throws -> (status: Int32, output: String) {
        try await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments

            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe

            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let output = String(data: data, encoding: .utf8) ?? ""
            return (process.terminationStatus, output)
        }.value
    }
}
