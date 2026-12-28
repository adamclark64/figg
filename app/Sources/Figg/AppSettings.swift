import AppKit
import FiggConfig
import FiggExport
import Foundation
import SwiftUI

/// User preferences. Everything non-secret lives in config.yaml
/// (`FiggConfig`), so it can be edited by hand or shared; Atlassian
/// credentials (email and API token) and model provider API keys live in
/// `SecretStore`, locked with Touch ID.
@MainActor
final class AppSettings: ObservableObject {
    let configURL: URL

    @Published var config: FiggConfig {
        didSet { if config != oldValue { save() } }
    }
    /// Set when config.yaml exists but cannot be parsed. While set, figg runs
    /// on defaults and does not overwrite the file, so a typo is never lost.
    @Published private(set) var loadError: String?

    /// The didSets save only a change the user made: while `apply` fills in
    /// what was read, `loadingSecrets` is set, so a loaded value is never
    /// written back (and an empty one never deletes).
    @Published var atlassianEmail: String = "" {
        didSet { if !loadingSecrets { saveSecret(Self.emailAccount, atlassianEmail) } }
    }
    @Published var atlassianToken: String = "" {
        didSet { if !loadingSecrets { saveSecret(Self.tokenAccount, atlassianToken) } }
    }

    enum SecretsState: Equatable {
        /// Not looked at yet, or being moved out of the Keychain.
        case loading
        /// Stored under these names, and waiting for Touch ID.
        case locked([String])
        case ready
    }

    @Published private(set) var secretsState: SecretsState = .loading
    /// Why the last unlock or save failed, shown in Settings.
    @Published private(set) var secretsError: String?

    /// Settings disables the email, token and API key fields until this is
    /// true, so nothing the user types can replace a secret not read yet.
    var secretsLoaded: Bool { secretsState == .ready }

    /// Set while `apply` fills in values it read, so the didSet writers skip them.
    private var loadingSecrets = false
    private let secrets: SecretStore
    private var loadTask: Task<Void, Never>?
    private var unlockTask: Task<Void, Never>?

    /// API keys for `llm.providers` entries, by provider id. Kept in memory
    /// so figg asks for Touch ID at most once per launch.
    @Published private(set) var llmKeys: [String: String] = [:]

    /// Read from the transcription queue's background task.
    nonisolated let keepAudio = AtomicFlag()
    /// `transcription.skip_mic_when_muted`, read off the main actor by the transcription queue.
    nonisolated let skipMicWhenMuted = AtomicFlag()

    init(configURL: URL = FiggConfig.defaultURL, secrets: SecretStore = .standard()) {
        self.configURL = configURL
        self.secrets = secrets
        config = FiggConfig()
        reload()
        // Write the file if it's missing, or rewrite it if a newer figg added
        // settings it doesn't list yet, so every option is visible to edit.
        let current = try? String(contentsOf: configURL, encoding: .utf8)
        if loadError == nil, current != config.yaml() { save() }
        // init runs on the main thread before any window exists, and looking
        // at the Keychain can block on securityd, so that is not done here: `loadSecrets()` is the first launch
        // step (`AppModel.finishLaunch`), after the window has drawn.
    }

    /// Re-reads config.yaml (called at launch and whenever figg comes to the front).
    func reload() {
        do {
            let loaded = try FiggConfig.load(from: configURL)
            loadError = nil
            if loaded != config { config = loaded }
        } catch {
            loadError = "\(configURL.path) could not be read, so figg is using defaults: \(error)"
        }
        keepAudio.value = config.recording.keepAudio
        skipMicWhenMuted.value = config.transcription.skipMicWhenMuted
    }

    private nonisolated static let emailAccount = "atlassianEmail"
    private nonisolated static let tokenAccount = "atlassianToken"
    private nonisolated static let llmKeyPrefix = "llmKey."

    /// Finds out what is stored, off the main thread and without a prompt.
    /// Secrets an older version left in the Keychain are then moved to the
    /// vault; that can wait on the user, so launch does not wait for it.
    func loadSecrets() async {
        guard loadTask == nil, secretsState == .loading else { return }
        let secrets = secrets
        let found = await Task.detached(priority: .userInitiated) { secrets.inspect() }.value
        guard loadTask == nil, secretsState == .loading else { return }
        switch found {
        case .empty:
            secretsState = .ready
        case let .locked(accounts):
            secretsState = .locked(accounts)
        case let .legacy(accounts):
            loadTask = Task {
                apply(await Task.detached(priority: .userInitiated) {
                    secrets.loadLegacy(accounts, reason: "lock your saved keys with Touch ID")
                }.value)
            }
        }
    }

    /// Makes the secrets under `accounts` readable, asking for Touch ID if
    /// that takes it. Asks for nothing when none of them is stored. Returns
    /// false when they are stored but the user did not unlock them.
    /// Requests that arrive while a prompt is up share its answer.
    func unlockSecrets(for accounts: [String]) async -> Bool {
        await loadSecrets()
        await loadTask?.value
        guard case let .locked(stored) = secretsState else { return secretsLoaded }
        guard stored.contains(where: accounts.contains) else { return true }
        await unlockSecrets()
        return secretsLoaded
    }

    /// Asks for Touch ID and reads every secret.
    func unlockSecrets() async {
        if let unlockTask { return await unlockTask.value }
        guard case .locked = secretsState else { return }
        let secrets = secrets
        let task = Task {
            let read = await Task.detached(priority: .userInitiated) {
                Result { try secrets.unlock(reason: "use your saved keys") }
            }.value
            switch read {
            case let .success(values): apply(values)
            case .failure: secretsError = "Your saved keys are still locked."
            }
        }
        unlockTask = task
        await task.value
        unlockTask = nil
    }

    /// For a vault that will not open: forgets every stored secret.
    func removeSecrets() {
        guard unlockTask == nil, case .locked = secretsState else { return }
        do {
            try secrets.removeAll()
            secretsError = nil
            secretsState = .ready
        } catch {
            secretsError = "Could not remove the saved keys: \(error.localizedDescription)"
        }
    }

    private func apply(_ values: [String: String]) {
        loadingSecrets = true
        defer { loadingSecrets = false }
        atlassianEmail = values[Self.emailAccount] ?? ""
        atlassianToken = values[Self.tokenAccount] ?? ""
        llmKeys = [:]
        for (account, key) in values where account.hasPrefix(Self.llmKeyPrefix) {
            llmKeys[String(account.dropFirst(Self.llmKeyPrefix.count))] = key
        }
        secretsError = nil
        secretsState = .ready
    }

    private func saveSecret(_ account: String, _ value: String) {
        do {
            try secrets.write(account, value)
            secretsError = nil
        } catch {
            secretsError = "Could not save that key. It will be gone when figg quits."
        }
    }

    func apiKey(for providerID: String) -> String { llmKeys[providerID] ?? "" }

    /// Called only from the key field in Settings: the user typing is the
    /// one thing that may replace or remove a stored key.
    func setAPIKey(_ key: String, for providerID: String) {
        guard secretsLoaded, key != apiKey(for: providerID) else { return }
        llmKeys[providerID] = key
        saveSecret(Self.llmKeyPrefix + providerID, key)
    }

    /// The key for a request about to be made, unlocking first if needed.
    func unlockedAPIKey(for providerID: String) async throws -> String {
        guard await unlockSecrets(for: [Self.llmKeyPrefix + providerID]) else { throw SecretsLocked() }
        return apiKey(for: providerID)
    }

    /// `atlassianConfig`, unlocking the login first if needed. nil when
    /// something is not filled in.
    func unlockedAtlassianConfig() async throws -> AtlassianConfig? {
        guard await unlockSecrets(for: [Self.emailAccount, Self.tokenAccount]) else { throw SecretsLocked() }
        return atlassianConfig
    }

    struct SecretsLocked: LocalizedError {
        var errorDescription: String? { "Your saved keys are locked. Try again and approve the Touch ID prompt." }
    }

    private func save() {
        keepAudio.value = config.recording.keepAudio
        skipMicWhenMuted.value = config.transcription.skipMicWhenMuted
        guard loadError == nil else { return }
        do {
            try config.save(to: configURL)
        } catch {
            loadError = "Could not save \(configURL.path): \(error.localizedDescription)"
        }
    }

    func revealConfig() {
        NSWorkspace.shared.activateFileViewerSelecting([configURL])
    }

    private var atlassianConfig: AtlassianConfig? {
        guard let url = URL(string: config.sharing.atlassianSite), url.host != nil,
              !atlassianEmail.isEmpty, !atlassianToken.isEmpty else { return nil }
        return AtlassianConfig(siteURL: url, email: atlassianEmail, apiToken: atlassianToken,
                               confluenceSpaceKey: config.sharing.confluenceSpace,
                               jiraProjectKey: config.sharing.jiraProject)
    }
}

/// A Bool safe to read from any thread.
final class AtomicFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var _value = false

    var value: Bool {
        get { lock.withLock { _value } }
        set { lock.withLock { _value = newValue } }
    }
}
