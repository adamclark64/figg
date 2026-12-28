import CryptoKit
import Foundation
import Testing
@testable import FiggExport

/// Software keys in place of the Secure Enclave. Counts prompts and can refuse them.
final class FakeVaultKeys: VaultKeys, @unchecked Sendable {
    struct Cancelled: Error {}
    var isAvailable = true
    var cancels = false
    var failsToMake = false
    var prompts = 0

    func make() throws -> VaultKey {
        if failsToMake { throw Cancelled() }
        let key = P256.KeyAgreement.PrivateKey()
        return VaultKey(handle: key.rawRepresentation, publicKey: key.publicKey)
    }

    func agree(handle: Data, ephemeral: P256.KeyAgreement.PublicKey, reason: String) throws -> (SharedSecret, VaultKey) {
        prompts += 1
        if cancels { throw Cancelled() }
        let key = try P256.KeyAgreement.PrivateKey(rawRepresentation: handle)
        return (try key.sharedSecretFromKeyAgreement(with: ephemeral), VaultKey(handle: handle, publicKey: key.publicKey))
    }
}

/// An in-memory Keychain that can refuse to hand over chosen accounts.
final class FakeLegacy: @unchecked Sendable {
    var items: [String: String]
    var refused: Set<String> = []
    var refusesDeletes = false

    init(_ items: [String: String] = [:]) { self.items = items }

    var calls: SecretStore.Legacy {
        SecretStore.Legacy(
            accounts: { self.items.keys.sorted() },
            read: { self.refused.contains($0) ? nil : self.items[$0] },
            write: { account, value in
                if value.isEmpty, self.refusesDeletes { return false }
                self.items[account] = value.isEmpty ? nil : value
                return true
            })
    }
}

@Suite struct SecretStoreTests {
    let keys = FakeVaultKeys()
    let vault: SecretVault

    init() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        vault = SecretVault(url: folder.appendingPathComponent("secrets.vault"), keys: keys)
    }

    private func store(_ legacy: FakeLegacy = FakeLegacy()) -> SecretStore {
        SecretStore(vault: vault, legacy: legacy.calls)
    }

    @Test func savingNeverPromptsAndOpeningPromptsOnce() throws {
        let first = store()
        #expect(first.inspect() == .empty)
        try first.write("a", "one")
        try first.write("b", "two")
        try first.write("c", "three")
        #expect(keys.prompts == 0)

        let next = store()
        #expect(next.inspect() == .locked(["a", "b", "c"]))
        #expect(keys.prompts == 0)
        #expect(try next.unlock(reason: "test") == ["a": "one", "b": "two", "c": "three"])
        #expect(keys.prompts == 1)
        try next.write("a", "changed")
        #expect(try store().unlock(reason: "test")["a"] == "changed")
    }

    @Test func theFileHoldsNoSecretAndIsPrivate() throws {
        let value = "plain words"
        try store().write("a", value)
        let text = try String(contentsOf: vault.url, encoding: .utf8)
        #expect(!text.contains(value))
        #expect(!text.contains(Data(value.utf8).base64EncodedString()))
        let mode = try FileManager.default.attributesOfItem(atPath: vault.url.path)[.posixPermissions] as? NSNumber
        #expect(mode?.intValue == 0o600)
    }

    @Test func aChangedFileDoesNotOpen() throws {
        try store().write("token", "secret")
        let text = try String(contentsOf: vault.url, encoding: .utf8)
        try text.replacingOccurrences(of: "\"token\"", with: "\"other\"").write(to: vault.url, atomically: true, encoding: .utf8)
        #expect(throws: (any Error).self) { try store().unlock(reason: "test") }
    }

    @Test func aLockedVaultIsNeverWrittenOver() throws {
        try store().write("a", "one")
        let before = try Data(contentsOf: vault.url)
        keys.cancels = true
        let next = store()
        #expect(throws: (any Error).self) { try next.unlock(reason: "test") }
        #expect(throws: SecretStore.StoreError.locked) { try next.write("a", "") }
        #expect(try Data(contentsOf: vault.url) == before)
    }

    @Test func aDamagedVaultReadsAsLockedAndCanBeRemoved() throws {
        try store().write("a", "one")
        try Data("junk".utf8).write(to: vault.url)
        let next = store()
        #expect(next.inspect() == .locked([]))
        #expect(throws: SecretStore.StoreError.locked) { try next.write("a", "new") }
        try next.removeAll()
        #expect(next.inspect() == .empty)
        try next.write("a", "new")
        #expect(try store().unlock(reason: "test") == ["a": "new"])
    }

    @Test func removingTheLastSecretRemovesTheFile() throws {
        let store = store()
        try store.write("a", "one")
        try store.write("a", "")
        #expect(!vault.exists)
        try store.write("a", "again")
        #expect(try self.store().unlock(reason: "test") == ["a": "again"])
    }

    @Test func keychainItemsMoveToTheVault() throws {
        let legacy = FakeLegacy(["a": "one", "b": "two"])
        let store = store(legacy)
        #expect(store.inspect() == .legacy(["a", "b"]))
        #expect(store.loadLegacy(["a", "b"], reason: "test") == ["a": "one", "b": "two"])
        #expect(legacy.items.isEmpty)
        #expect(keys.prompts == 1)
        try store.write("a", "new")
        #expect(legacy.items.isEmpty)
        #expect(try self.store(legacy).unlock(reason: "test") == ["a": "new", "b": "two"])
    }

    @Test func oneRefusedItemLeavesEverythingInTheKeychain() throws {
        let legacy = FakeLegacy(["a": "one", "b": "two"])
        legacy.refused = ["b"]
        let store = store(legacy)
        #expect(store.loadLegacy(["a", "b"], reason: "test") == ["a": "one"])
        #expect(legacy.items == ["a": "one", "b": "two"])
        #expect(!vault.exists)
        try store.write("a", "new")
        #expect(legacy.items["a"] == "new")
        #expect(!vault.exists)
    }

    @Test(arguments: ["cancelled", "no key", "no enclave"])
    func aFailedMoveLeavesEverythingInTheKeychain(why: String) {
        keys.cancels = why == "cancelled"
        keys.failsToMake = why == "no key"
        keys.isAvailable = why != "no enclave"
        let legacy = FakeLegacy(["a": "one"])
        let store = store(legacy)
        #expect(store.loadLegacy(["a"], reason: "test") == ["a": "one"])
        #expect(legacy.items == ["a": "one"])
        #expect(!vault.exists)
        #expect(self.store(legacy).inspect() == .legacy(["a"]))
    }

    @Test func withoutAnEnclaveNewSecretsGoToTheKeychain() throws {
        keys.isAvailable = false
        let legacy = FakeLegacy()
        try store(legacy).write("a", "one")
        #expect(legacy.items == ["a": "one"])
        #expect(!vault.exists)
    }

    @Test func anItemLeftInTheKeychainDoesNotComeBack() throws {
        let legacy = FakeLegacy(["a": "one"])
        legacy.refusesDeletes = true
        let store = store(legacy)
        _ = store.loadLegacy(["a"], reason: "test")
        #expect(store.inspect() == .locked(["a"]))
        legacy.refusesDeletes = false
        try store.removeAll()
        #expect(store.inspect() == .empty)
    }
}
