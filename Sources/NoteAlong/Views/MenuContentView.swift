import SwiftUI

struct MenuContentView: View {
    @EnvironmentObject private var store: NoteStore
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    recordingCard
                    if !store.sessions.isEmpty {
                        Text("Recent Notes")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                        ForEach(store.sessions) { sessionRow($0) }
                    }
                }
                .padding(12)
            }
            Divider()
            footer
        }
        .frame(width: 400)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "waveform")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.tint)
            Text("NoteAlong")
                .font(.headline)
            Spacer()
            Text(store.statusMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Recording card

    @ViewBuilder
    private var recordingCard: some View {
        switch store.phase {
        case .idle:
            idleCard
        case .recording:
            recordingCardActive
        case .paused:
            pausedCard
        case .transcribing, .summarizing:
            processingCard
        }
    }

    private var idleCard: some View {
        VStack(spacing: 12) {
            Text("Watch a video, get notes")
                .font(.title3.weight(.semibold))
            Text("NoteAlong listens to whatever is playing on your Mac and turns it into timestamped notes you can summarize.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if !AudioCaptureManager.hasPermission() {
                Button {
                    store.requestPermission()
                } label: {
                    Label("Allow Screen Recording to start", systemImage: "shield")
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button {
                    store.startRecording()
                } label: {
                    Label("Start Listening", systemImage: "record.circle")
                        .font(.headline)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }

            Text("⌘⇧R to toggle")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    private var recordingCardActive: some View {
        VStack(spacing: 12) {
            Text("Listening…")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.red)

            HStack(spacing: 6) {
                Circle()
                    .fill(.red)
                    .frame(width: 10, height: 10)
                    .shadow(color: .red.opacity(0.8), radius: 4)
                Text(Self.formatTime(store.elapsed))
                    .font(.system(size: 40, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }

            Text("Watching: your screen audio")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button {
                store.stopRecording()
            } label: {
                Label("Stop & Save Notes", systemImage: "stop.fill")
                    .font(.headline)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    private var pausedCard: some View {
        VStack(spacing: 12) {
            Text("Paused")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.orange)

            HStack(spacing: 6) {
                Circle()
                    .fill(.orange)
                    .frame(width: 10, height: 10)
                Text(Self.formatTime(store.elapsed))
                    .font(.system(size: 40, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }

            Text("Recording paused — resume to keep capturing audio")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 10) {
                Button {
                    store.resumeRecording()
                } label: {
                    Label("Resume", systemImage: "play.fill")
                        .font(.headline)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button {
                    store.stopRecording()
                } label: {
                    Label("Stop & Save", systemImage: "stop.fill")
                        .font(.headline)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.large)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    private var processingCard: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
            Text(store.phase == .transcribing ? "Transcribing audio…" : "Summarizing key points…")
                .font(.title3.weight(.semibold))
            Text(store.phase == .transcribing
                 ? "This takes a moment. Notes will appear as soon as it's done."
                 : "Turning the transcript into key points and a glossary.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    // MARK: - Sessions

    private func sessionRow(_ session: NoteSession) -> some View {
        HStack(spacing: 10) {
            Group {
                switch session.status {
                case .pending, .summarizing:
                    ProgressView()
                        .controlSize(.small)
                default:
                    Image(systemName: icon(for: session))
                        .font(.system(size: 18))
                }
            }
            .foregroundStyle(color(for: session))
            .frame(width: 26)

            VStack(alignment: .leading, spacing: 2) {
                Text(session.displayTitle)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                switch session.status {
                case .pending:
                    Text("Transcribing in background…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                case .summarizing:
                    Text("Summarizing key points…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                default:
                    Text("\(session.displayDate) · \(session.displayDuration)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let error = session.errorMessage {
                    Text(error)
                        .font(.caption2)
                        .foregroundStyle(.red)
                        .lineLimit(1)
                }
            }

            Spacer()

            if settings.llmConfigured {
                switch session.status {
                case .transcribed:
                    Button {
                        summarize(session)
                    } label: {
                        Text("Summarize")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                case .summarized:
                    Button {
                        summarize(session)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.plain)
                    .help("Resummarize this note")
                case .pending, .summarizing, .failed:
                    EmptyView()
                }
            }

            if session.noteURL != nil {
                Button {
                    store.reveal(session)
                } label: {
                    Image(systemName: "arrow.up.right.square")
                }
                .buttonStyle(.plain)
                .help("Reveal note in Finder")
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    static func formatTime(_ interval: TimeInterval) -> String {
        let total = Int(interval.rounded())
        let m = total / 60
        let s = total % 60
        return String(format: "%02d:%02d", m, s)
    }

    private func icon(for session: NoteSession) -> String {
        switch session.status {
        case .summarized: return "checkmark.seal.fill"
        case .transcribed: return "doc.text.fill"
        case .failed: return "exclamationmark.triangle.fill"
        case .pending, .summarizing: return "waveform"
        }
    }

    private func color(for session: NoteSession) -> Color {
        switch session.status {
        case .summarized: return .green
        case .transcribed: return .blue
        case .failed: return .red
        case .pending, .summarizing: return .secondary
        }
    }

    private func summarize(_ session: NoteSession) {
        Task { @MainActor in
            guard let transcriptURL = session.transcriptURL,
                  let data = try? Data(contentsOf: URL(fileURLWithPath: transcriptURL)),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let rawSegments = json["segments"] as? [[String: Any]] else { return }

            let segments = rawSegments.compactMap { raw -> TranscriptSegment? in
                guard let start = raw["start"] as? Double,
                      let end = raw["end"] as? Double,
                      let text = raw["text"] as? String else { return nil }
                return TranscriptSegment(start: start, end: end, text: text)
            }
            await store.summarize(sessionID: session.id, segments: segments)
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 12) {
            Button {
                store.openVault()
            } label: {
                Image(systemName: "folder")
            }
            .buttonStyle(.plain)
            .help("Open notes vault")

            Button {
                AppDelegate.shared?.showSettings()
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.plain)
            .help("Settings")

            Spacer()

            Text("\(store.sessions.count) notes")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
            }
            .buttonStyle(.plain)
            .help("Quit")
        }
        .padding(10)
    }
}
