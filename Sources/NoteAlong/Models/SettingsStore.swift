import SwiftUI
import ServiceManagement

@MainActor
final class SettingsStore: ObservableObject {
    enum Keys {
        static let vaultPath = "na.vaultPath"
        static let llmBaseURL = "na.llmBaseURL"
        static let llmAPIKey = "na.llmAPIKey"
        static let llmModel = "na.llmModel"
        static let whisperModel = "na.whisperModel"
        static let launchAtLogin = "na.launchAtLogin"
        static let engineInstalled = "na.engineInstalled"
        static let autoSummarize = "na.autoSummarize"
    }

    private let apiKeyAccount = "llmAPIKey"

    @Published var vaultPath: String {
        didSet { UserDefaults.standard.set(vaultPath, forKey: Keys.vaultPath) }
    }

    @Published var llmBaseURL: String {
        didSet { UserDefaults.standard.set(llmBaseURL, forKey: Keys.llmBaseURL) }
    }

    /// API key lives in the Keychain, never in UserDefaults. Changes persist to the
    /// Keychain immediately; the plaintext value only ever lives in this published
    /// property while the app is running.
    @Published var llmAPIKey: String {
        didSet {
            guard llmAPIKey != oldValue else { return }
            if llmAPIKey.isEmpty {
                KeychainHelper.delete(account: apiKeyAccount)
            } else {
                _ = KeychainHelper.save(llmAPIKey, account: apiKeyAccount)
            }
        }
    }

    @Published var llmModel: String {
        didSet { UserDefaults.standard.set(llmModel, forKey: Keys.llmModel) }
    }

    @Published var whisperModel: String {
        didSet { UserDefaults.standard.set(whisperModel, forKey: Keys.whisperModel) }
    }

    @Published var launchAtLogin: Bool {
        didSet {
            UserDefaults.standard.set(launchAtLogin, forKey: Keys.launchAtLogin)
            applyLaunchAtLogin()
        }
    }

    @Published var engineInstalled: Bool {
        didSet { UserDefaults.standard.set(engineInstalled, forKey: Keys.engineInstalled) }
    }

    /// When true, a configured LLM summarizes each recording right after it is
    /// transcribed. When false, transcription only writes the transcript and the
    /// user triggers summarization manually from the session list.
    @Published var autoSummarize: Bool {
        didSet { UserDefaults.standard.set(autoSummarize, forKey: Keys.autoSummarize) }
    }

    @Published var launchAtLoginStatus: String = ""

    var vaultURL: URL? {
        URL(fileURLWithPath: vaultPath, isDirectory: true)
    }

    /// True when a summarizer endpoint is configured.
    var llmConfigured: Bool {
        !llmBaseURL.isEmpty && !llmModel.isEmpty
    }

    let whisperModels = ["tiny", "base", "small", "medium", "large-v3"]

    init() {
        let defaults = UserDefaults.standard
        vaultPath = defaults.string(forKey: Keys.vaultPath)
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Documents/NoteAlong Notes")
                .path
        llmBaseURL = (defaults.string(forKey: Keys.llmBaseURL) ?? "https://api.groq.com/openai/v1")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Prefer the Keychain; migrate any legacy plaintext key out of UserDefaults.
        let keychainKey = KeychainHelper.load(account: apiKeyAccount)
        let legacyKey = defaults.string(forKey: Keys.llmAPIKey)
        if let keychainKey, !keychainKey.isEmpty {
            llmAPIKey = keychainKey
            defaults.removeObject(forKey: Keys.llmAPIKey)
        } else if let legacyKey, !legacyKey.isEmpty {
            llmAPIKey = legacyKey
            defaults.removeObject(forKey: Keys.llmAPIKey)
        } else {
            llmAPIKey = ""
        }
        llmModel = (defaults.string(forKey: Keys.llmModel) ?? "llama-3.3-70b-versatile")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        whisperModel = defaults.string(forKey: Keys.whisperModel) ?? "base"
        launchAtLogin = defaults.bool(forKey: Keys.launchAtLogin)
        engineInstalled = defaults.bool(forKey: Keys.engineInstalled)
        autoSummarize = defaults.object(forKey: Keys.autoSummarize) == nil
            ? true
            : defaults.bool(forKey: Keys.autoSummarize)
        refreshLaunchStatus()
    }

    func refreshLaunchStatus() {
        switch SMAppService.mainApp.status {
        case .enabled:
            launchAtLoginStatus = "Enabled"
        case .requiresApproval:
            launchAtLoginStatus = "Approval required in System Settings"
        default:
            launchAtLoginStatus = ""
        }
    }

    private func applyLaunchAtLogin() {
        do {
            if launchAtLogin {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginStatus = "Enabled"
        } catch {
            launchAtLogin = false
            launchAtLoginStatus = "Move NoteAlong.app to /Applications to enable launch at login"
        }
    }
}
