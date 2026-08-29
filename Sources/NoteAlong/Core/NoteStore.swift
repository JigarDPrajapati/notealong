import SwiftUI
import AppKit

/// Drives the whole pipeline: capture → transcribe → write note → summarize (best-effort).
/// Notes are always written with the full timestamped transcript first, so even if the
/// LLM is unreachable the user still has notes they can summarize later.
@MainActor
final class NoteStore: ObservableObject {
    enum Phase: Equatable {
        case idle
        case recording
        case paused
        case transcribing
        case summarizing
    }

    @Published var phase: Phase = .idle
    @Published var elapsed: TimeInterval = 0
    @Published var statusMessage = ""
    @Published var sessions: [NoteSession] = []
    @Published var lastError: String?

    private let settings: SettingsStore
    private let capture = AudioCaptureManager()
    private var currentAudioURL: URL?
    private var timer: Timer?
    private var activeSessionID: UUID?

    init(settings: SettingsStore) {
        self.settings = settings
        loadSessions()
    }

    var isBusy: Bool {
        phase == .recording || phase == .paused || phase == .transcribing || phase == .summarizing
    }

    var activeSession: NoteSession? {
        guard let id = activeSessionID else { return nil }
        return sessions.first { $0.id == id }
    }

    private var isRecording: Bool {
        phase == .recording || phase == .paused
    }

    /// Updates the header status only when the user isn't actively recording, so a
    /// background transcription can't clobber the recording state.
    private func updateStatus(_ message: String) {
        guard !isRecording else { return }
        statusMessage = message
    }

    // MARK: - Recording

    func startRecording() {
        guard phase == .idle else { return }
        lastError = nil

        guard AudioCaptureManager.hasPermission() else {
            requestPermission()
            return
        }

        let id = UUID()
        let url = AppPaths.recordingsDir.appendingPathComponent("\(id.uuidString).wav")

        Task {
            do {
                try await capture.start(outputURL: url)
                activeSessionID = id
                currentAudioURL = url
                phase = .recording
                statusMessage = "Listening — press Stop to save notes"
                elapsed = 0
                startTimer()
            } catch {
                lastError = error.localizedDescription
                statusMessage = "Couldn't start recording"
            }
        }
    }

    func pauseRecording() {
        guard phase == .recording else { return }
        stopTimer()
        capture.pause()
        phase = .paused
        statusMessage = "Paused — Resume or Stop to save"
    }

    func resumeRecording() {
        guard phase == .paused else { return }
        Task {
            do {
                try await capture.resume()
                phase = .recording
                statusMessage = "Listening — press Stop to save notes"
                startTimer()
            } catch {
                lastError = error.localizedDescription
                statusMessage = "Couldn't resume recording"
            }
        }
    }

    func stopRecording() {
        guard phase == .recording || phase == .paused else { return }
        stopTimer()
        capture.stop()
        let id = activeSessionID ?? UUID()
        let url = currentAudioURL
        let duration = elapsed

        activeSessionID = nil
        currentAudioURL = nil
        phase = .idle

        // Show a live row immediately so the user can see the background work.
        let pending = NoteSession(
            id: id,
            date: Date(),
            duration: duration,
            title: "Recording",
            status: .pending,
            model: settings.whisperModel,
            audioURL: url?.path,
            transcriptURL: nil,
            noteURL: nil,
            errorMessage: nil
        )
        upsert(pending)

        statusMessage = "Transcribing in the background — you can start another recording"

        guard let url else { return }

        Task {
            await process(audioURL: url, sessionID: id, duration: duration)
        }
    }

    // MARK: - Pipeline

    private func process(audioURL: URL, sessionID: UUID, duration: TimeInterval) async {
        let transcriber = Transcriber(pythonPath: AppPaths.venvPython, scriptPath: AppPaths.transcribeScript)

        guard transcriber.engineReady else {
            finishSession(
                id: sessionID,
                duration: duration,
                segments: [],
                error: "Transcription engine not installed. Run `make setup`.",
                model: settings.whisperModel
            )
            return
        }

        do {
            let result = try await transcriber.transcribe(
                audioURL: audioURL,
                model: settings.whisperModel
            )

            guard !result.segments.isEmpty else {
                finishSession(
                    id: sessionID,
                    duration: duration,
                    segments: [],
                    error: "No speech detected. Make sure the video is playing audio.",
                    model: settings.whisperModel
                )
                return
            }

            let title = makeTitle(from: result.segments)

            var session = sessions.first(where: { $0.id == sessionID })
                ?? NoteSession(
                    id: sessionID,
                    date: Date(),
                    duration: duration,
                    title: title,
                    status: .transcribed,
                    model: settings.whisperModel,
                    audioURL: audioURL.path,
                    transcriptURL: nil,
                    noteURL: nil,
                    errorMessage: nil
                )

            session.title = title
            session.status = settings.llmConfigured && settings.autoSummarize ? .summarizing : .transcribed
            session.audioURL = audioURL.path
            session.transcriptURL = audioURL.deletingPathExtension().appendingPathExtension("json").path
            session.errorMessage = nil

            // Note writing is best-effort: transcription already succeeded, so we never
            // want a folder permission hiccup to wipe the whole session.
            if let vault = settings.vaultURL {
                do {
                    let writer = NoteWriter()
                    let url = try writer.write(session: session, segments: result.segments, summary: nil, into: vault)
                    session.noteURL = url.path
                } catch {
                    session.errorMessage = "Transcript saved, but note write failed: \(error.localizedDescription)"
                }
            }
            upsert(session)

            if settings.llmConfigured && settings.autoSummarize {
                await summarize(sessionID: sessionID, segments: result.segments)
            } else if settings.llmConfigured {
                updateStatus("Notes saved (transcript only — tap Summarize to add key points)")
            } else {
                updateStatus("Notes saved (transcript only — configure an LLM to summarize)")
            }
        } catch {
            finishSession(
                id: sessionID,
                duration: duration,
                segments: [],
                error: error.localizedDescription,
                model: settings.whisperModel
            )
        }
    }

    func summarize(sessionID: UUID, segments: [TranscriptSegment]) async {
        guard var session = sessions.first(where: { $0.id == sessionID }) else { return }

        session.status = .summarizing
        session.errorMessage = nil
        upsert(session)
        updateStatus("Summarizing key points…")

        let summarizer = Summarizer(
            baseURL: settings.llmBaseURL,
            apiKey: settings.llmAPIKey,
            model: settings.llmModel
        )

        do {
            let summary = try await summarizer.summarize(segments: segments)
            if let title = summary.title, !title.isEmpty {
                session.title = title
            }
            session.status = .summarized
            session.errorMessage = nil

            if let vault = settings.vaultURL {
                let writer = NoteWriter()
                let url = try writer.write(session: session, segments: segments, summary: summary, into: vault)
                session.noteURL = url.path
            }
            upsert(session)
            updateStatus("Notes saved with key points")
        } catch {
            session.status = .transcribed
            session.errorMessage = error.localizedDescription
            upsert(session)
            updateStatus("Notes saved (summary failed: \(error.localizedDescription))")
        }
    }

    // MARK: - Session bookkeeping

    private func finishSession(id: UUID, duration: TimeInterval, segments: [TranscriptSegment], error: String, model: String) {
        var session = sessions.first(where: { $0.id == id })
            ?? NoteSession(
                id: id,
                date: Date(),
                duration: duration,
                title: segments.isEmpty ? "Recording" : makeTitle(from: segments),
                status: segments.isEmpty ? .failed : .transcribed,
                model: model,
                audioURL: nil,
                transcriptURL: nil,
                noteURL: nil,
                errorMessage: error
            )

        session.title = segments.isEmpty ? "Recording" : makeTitle(from: segments)
        session.status = segments.isEmpty ? .failed : .transcribed
        session.errorMessage = error

        if let vault = settings.vaultURL, !segments.isEmpty {
            let writer = NoteWriter()
            if let url = try? writer.write(session: session, segments: segments, summary: nil, into: vault) {
                session.noteURL = url.path
            }
        }

        lastError = error
        upsert(session)
    }

    private func upsert(_ session: NoteSession) {
        if let idx = sessions.firstIndex(where: { $0.id == session.id }) {
            sessions[idx] = session
        } else {
            sessions.insert(session, at: 0)
        }
        persist()
    }

    func delete(_ session: NoteSession) {
        sessions.removeAll { $0.id == session.id }
        persist()
    }

    private func makeTitle(from segments: [TranscriptSegment]) -> String {
        let words = segments
            .compactMap { $0.text }
            .joined(separator: " ")
            .components(separatedBy: " ")
        let title = words.prefix(8).joined(separator: " ")
        return title.isEmpty ? "Recording" : title
    }

    // MARK: - Timer

    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.elapsed += 1
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Permission

    func requestPermission() {
        statusMessage = "Screen Recording permission is required to capture audio"
        CGRequestScreenCaptureAccess()
    }

    func openSettings() {
        AppDelegate.shared?.showSettings()
    }

    func openVault() {
        guard let vault = settings.vaultURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([vault])
    }

    func reveal(_ session: NoteSession) {
        guard let path = session.noteURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    // MARK: - Persistence

    private func persist() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(sessions) {
            try? data.write(to: AppPaths.sessionsFile, options: .atomic)
        }
    }

    private func loadSessions() {
        guard let data = try? Data(contentsOf: AppPaths.sessionsFile),
              let decoded = try? JSONDecoder().decode([NoteSession].self, from: data) else { return }
        sessions = decoded
    }
}
