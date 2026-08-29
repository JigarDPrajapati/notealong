import SwiftUI
import AppKit

struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var store: NoteStore

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("Notes vault")
                    Spacer()
                    Text(settings.vaultPath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Button("Choose…") { chooseVault() }
                }

                Button {
                    store.openVault()
                } label: {
                    Text("Open notes vault")
                }
            } header: {
                Text("Notes")
            }

            Section {
                TextField("Base URL", text: $settings.llmBaseURL)
                    .textFieldStyle(.roundedBorder)
                SecureField("API Key", text: $settings.llmAPIKey)
                    .textFieldStyle(.roundedBorder)
                TextField("Model", text: $settings.llmModel)
                    .textFieldStyle(.roundedBorder)

                Text("Any OpenAI-compatible endpoint works — Groq, OpenAI, Ollama, Hermes Agent, etc. Leave the key empty for local endpoints.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Automatically summarize after transcription", isOn: $settings.autoSummarize)

                if settings.llmConfigured {
                    Label("Summarization enabled", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else {
                    Label("No LLM configured — notes will be transcript-only", systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            } header: {
                Text("AI Summarization")
            }

            Section {
                Picker("Whisper model", selection: $settings.whisperModel) {
                    ForEach(settings.whisperModels, id: \.self) { model in
                        Text(model).tag(model)
                    }
                }
                .pickerStyle(.menu)

                HStack {
                    if FileManager.default.fileExists(atPath: AppPaths.venvPython.path) {
                        Label("Transcription engine installed", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Install Transcription Engine") { installEngine() }
                    }
                }
            } header: {
                Text("Transcription")
            }

            Section {
                Toggle("Launch at login", isOn: $settings.launchAtLogin)
                if !settings.launchAtLoginStatus.isEmpty {
                    Text(settings.launchAtLoginStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Global hotkey")
                    Spacer()
                    Text("⌘⇧R")
                        .font(.system(.body, design: .monospaced))
                }
            } header: {
                Text("General")
            }

            Section {
                Button("Delete all notes history", role: .destructive) {
                    for session in store.sessions {
                        store.delete(session)
                    }
                }
                .foregroundStyle(.red)
            } header: {
                Text("Danger")
                    .foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
    }

    private func chooseVault() {
        let panel = NSOpenPanel()
        panel.title = "Choose a notes vault"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Use Vault"
        if panel.runModal() == .OK, let url = panel.url {
            settings.vaultPath = url.path
        }
    }

    private func installEngine() {
        let script = Scripts.setupVenv
        do {
            try Scripts.runSetupScript(script)
            settings.engineInstalled = true
        } catch {
            store.lastError = error.localizedDescription
        }
    }
}
