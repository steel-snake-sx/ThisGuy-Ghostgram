import Foundation
import CryptoKit

// SQLCipher does not cover the account manager's JSON snapshots.
public struct ShareMetadataCipher {
    private let key: SymmetricKey
    public init(material: Data) {
        self.key = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: material),
            salt: Data("ThisGuy.private-share.v2".utf8), info: Data("metadata".utf8), outputByteCount: 32)
    }

    public func seal(_ data: Data, name: String) throws -> Data {
        guard let output = try AES.GCM.seal(data, using: key, authenticating: Data(name.utf8)).combined else {
            throw CocoaError(.fileWriteUnknown)
        }
        return output
    }

    public func open(_ data: Data, name: String) throws -> Data {
        return try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: key, authenticating: Data(name.utf8))
    }
}
