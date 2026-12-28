import CryptoKit
import Foundation

/// The key that locks the vault. The real one lives in the Secure Enclave
/// (`EnclaveVaultKeys`); tests use a software key.
public protocol VaultKeys: Sendable {
    /// Whether this Mac can make such a key at all.
    var isAvailable: Bool { get }
    /// Makes a new key. Never prompts.
    func make() throws -> VaultKey
    /// Works out the secret shared with `ephemeral`, using the private key
    /// behind `handle`. The real one asks for Touch ID and blocks until the
    /// user answers, so call it off the main thread.
    func agree(handle: Data, ephemeral: P256.KeyAgreement.PublicKey, reason: String) throws -> (SharedSecret, VaultKey)
}

/// The half of a vault key figg may hold on to: enough to lock, not to unlock.
public struct VaultKey: @unchecked Sendable {
    /// Names the private key. For the Secure Enclave this is an encrypted
    /// blob that only this Mac's Enclave can use, so it is safe in a file.
    public let handle: Data
    public let publicKey: P256.KeyAgreement.PublicKey

    public init(handle: Data, publicKey: P256.KeyAgreement.PublicKey) {
        self.handle = handle
        self.publicKey = publicKey
    }
}

/// One encrypted file holding all of figg's secrets.
///
/// Opening it takes one use of the private key, so one Touch ID however many
/// secrets it holds. Saving needs only the public key, so it never prompts.
/// The names of the secrets are readable without unlocking: they let figg
/// tell whether a key is stored without asking for it.
public struct SecretVault: Sendable {
    public enum VaultError: Error, Equatable { case unreadable }

    /// What unlocking gives: the secrets, and the key to save them again.
    /// The public key comes from the private one, never from the file, so
    /// editing the file cannot redirect later saves of these secrets.
    public struct Opened: Sendable {
        public var secrets: [String: String]
        public let key: VaultKey
    }

    private struct File: Codable {
        var version = 1
        /// `VaultKey.handle`.
        var key: Data
        var accounts: [String]
        var ephemeral: Data
        var sealed: Data
    }

    public let url: URL
    let keys: VaultKeys

    public init(url: URL, keys: VaultKeys) {
        self.url = url
        self.keys = keys
    }

    public var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    /// Names of the stored secrets. Never prompts.
    public func accounts() throws -> [String] { try load().accounts }

    /// Decrypts the file. Prompts, and blocks until answered.
    public func open(reason: String) throws -> Opened {
        let file = try load()
        let ephemeral = try P256.KeyAgreement.PublicKey(x963Representation: file.ephemeral)
        let (shared, key) = try keys.agree(handle: file.key, ephemeral: ephemeral, reason: reason)
        let box = try AES.GCM.SealedBox(combined: file.sealed)
        let plain = try AES.GCM.open(
            box, using: Self.symmetricKey(shared, ephemeral: file.ephemeral),
            authenticating: Self.header(handle: file.key, accounts: file.accounts))
        return Opened(secrets: try JSONDecoder().decode([String: String].self, from: plain), key: key)
    }

    /// Encrypts `secrets` to `key` and replaces the file in one step, so a
    /// failed save leaves the previous file whole.
    public func save(_ secrets: [String: String], key: VaultKey) throws {
        // A fresh one-time key per save: only the private key can undo it.
        let oneTime = P256.KeyAgreement.PrivateKey()
        let ephemeral = oneTime.publicKey.x963Representation
        let shared = try oneTime.sharedSecretFromKeyAgreement(with: key.publicKey)
        let accounts = secrets.keys.sorted()
        let box = try AES.GCM.seal(
            try JSONEncoder().encode(secrets), using: Self.symmetricKey(shared, ephemeral: ephemeral),
            authenticating: Self.header(handle: key.handle, accounts: accounts))
        guard let sealed = box.combined else { throw VaultError.unreadable }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(File(key: key.handle, accounts: accounts, ephemeral: ephemeral, sealed: sealed))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    public func remove() throws {
        if exists { try FileManager.default.removeItem(at: url) }
    }

    private func load() throws -> File {
        guard let file = try? JSONDecoder().decode(File.self, from: Data(contentsOf: url)), file.version == 1 else {
            throw VaultError.unreadable
        }
        return file
    }

    private static func symmetricKey(_ shared: SharedSecret, ephemeral: Data) -> SymmetricKey {
        shared.hkdfDerivedSymmetricKey(
            using: SHA256.self, salt: ephemeral, sharedInfo: Data("figg secrets v1".utf8), outputByteCount: 32)
    }

    /// Bound into the encryption, so a changed name list or key fails to open.
    private static func header(handle: Data, accounts: [String]) -> Data {
        handle + Data(accounts.joined(separator: "\n").utf8)
    }
}
