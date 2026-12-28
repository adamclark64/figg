import CryptoKit
import Foundation
import LocalAuthentication
import Security

/// Vault keys held by the Mac's Secure Enclave, usable only after Touch ID
/// (or the login password, on a Mac without it or when the user picks that).
///
/// The key is kept as CryptoKit's encrypted `dataRepresentation`, not as a
/// Keychain item: Enclave items in the Keychain need an Apple team ID, which
/// figg's self-signed releases do not have.
public struct EnclaveVaultKeys: VaultKeys {
    public init() {}

    public var isAvailable: Bool { SecureEnclave.isAvailable }

    public func make() throws -> VaultKey {
        var error: Unmanaged<CFError>?
        // `.userPresence`, not `.biometryCurrentSet`: adding a fingerprint
        // must not throw away the stored keys.
        guard let access = SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .userPresence], &error)
        else {
            if let error { throw error.takeRetainedValue() as Error }
            throw SecretVault.VaultError.unreadable
        }
        let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: access)
        return VaultKey(handle: key.dataRepresentation, publicKey: key.publicKey)
    }

    public func agree(handle: Data, ephemeral: P256.KeyAgreement.PublicKey, reason: String) throws -> (SharedSecret, VaultKey) {
        let context = LAContext()
        context.localizedReason = reason
        let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: handle, authenticationContext: context)
        let shared = try key.sharedSecretFromKeyAgreement(with: ephemeral)
        return (shared, VaultKey(handle: handle, publicKey: key.publicKey))
    }
}
