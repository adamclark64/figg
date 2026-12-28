import FiggStore
import Foundation

/// Where figg's secrets are kept: the Touch ID vault, or the Keychain on a
/// Mac where the vault cannot be used.
///
/// Also moves secrets saved by older versions out of the Keychain. That is
/// all or nothing: the Keychain items are deleted only after every one was
/// read, saved to the vault and read back from it.
///
/// Calls block (some of them on a prompt), so make them off the main thread;
/// `write` is quick and never prompts for the vault.
public final class SecretStore: @unchecked Sendable {
    /// The Keychain calls used, so tests can stand in for them.
    public struct Legacy: Sendable {
        var accounts: @Sendable () -> [String]
        /// nil when the Keychain refuses, or the user does.
        var read: @Sendable (String) -> String?
        /// An empty value deletes.
        var write: @Sendable (String, String) -> Bool

        public static let keychain = Legacy(
            accounts: { Keychain.accounts() }, read: { Keychain.read($0) }, write: { Keychain.write($0, $1) })
    }

    /// What `inspect` found, without prompting.
    public enum Contents: Equatable, Sendable {
        /// Nothing is stored; ready to write.
        case empty
        /// A vault holding these names. `unlock` opens it.
        case locked([String])
        /// Keychain items under these names. `loadLegacy` reads them.
        case legacy([String])
    }

    public enum StoreError: Error, Equatable {
        /// A write before the stored secrets were read, which would lose them.
        case locked
        case refused
    }

    private let vault: SecretVault
    private let legacy: Legacy
    private let lock = NSLock()
    /// Set once the vault is open, or once figg has made a key for a new one.
    private var opened: SecretVault.Opened?
    private var usesKeychain = false

    public init(vault: SecretVault, legacy: Legacy = .keychain) {
        self.vault = vault
        self.legacy = legacy
    }

    /// The store the app uses, next to the database.
    public static func standard() -> SecretStore {
        SecretStore(vault: SecretVault(url: FiggPaths.standard.secrets, keys: EnclaveVaultKeys()))
    }

    public func inspect() -> Contents {
        // An unreadable vault is still "locked": figg never writes over it
        // unless the user chooses to remove it.
        if vault.exists { return .locked((try? vault.accounts()) ?? []) }
        let accounts = legacy.accounts()
        return accounts.isEmpty ? .empty : .legacy(accounts)
    }

    /// Opens the vault with one prompt. Throws when the user cancels.
    public func unlock(reason: String) throws -> [String: String] {
        let result = try vault.open(reason: reason)
        lock.withLock { opened = result }
        return result.secrets
    }

    /// Reads what an older version left in the Keychain (macOS may ask for
    /// each item) and moves it to the vault. If any item is refused, or the
    /// vault cannot be made and opened again, everything stays in the
    /// Keychain, figg works from there, and the next launch tries again.
    public func loadLegacy(_ accounts: [String], reason: String) -> [String: String] {
        var values: [String: String] = [:]
        for account in accounts {
            if let value = legacy.read(account) { values[account] = value }
        }
        guard vault.keys.isAvailable, values.count == accounts.count, let moved = try? move(values, reason: reason) else {
            lock.withLock { usesKeychain = true }
            return values
        }
        lock.withLock { opened = moved }
        for account in accounts { _ = legacy.write(account, "") }
        return values
    }

    private func move(_ values: [String: String], reason: String) throws -> SecretVault.Opened {
        do {
            try vault.save(values, key: try vault.keys.make())
            let check = try vault.open(reason: reason)
            guard check.secrets == values else { throw SecretVault.VaultError.unreadable }
            return check
        } catch {
            // Left behind, it would hide the Keychain items at next launch.
            try vault.remove()
            throw error
        }
    }

    /// Saves one secret, or removes it when `value` is empty.
    public func write(_ account: String, _ value: String) throws {
        try lock.withLock {
            if !usesKeychain, opened == nil {
                guard !vault.exists else { throw StoreError.locked }
                if vault.keys.isAvailable, let key = try? vault.keys.make() {
                    opened = SecretVault.Opened(secrets: [:], key: key)
                } else {
                    usesKeychain = true
                }
            }
            guard !usesKeychain, var next = opened else {
                guard legacy.write(account, value) else { throw StoreError.refused }
                return
            }
            next.secrets[account] = value.isEmpty ? nil : value
            if next.secrets.isEmpty { try clear() } else { try vault.save(next.secrets, key: next.key) }
            opened = next
        }
    }

    /// Forgets every secret without unlocking, for a vault that will not
    /// open (one copied from another Mac, say).
    public func removeAll() throws {
        try lock.withLock {
            try clear()
            opened = nil
        }
    }

    /// Removes the vault and any Keychain item that could not be deleted
    /// when it was moved, so it does not come back at the next launch.
    private func clear() throws {
        try vault.remove()
        for account in legacy.accounts() { _ = legacy.write(account, "") }
    }
}
