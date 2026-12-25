import Foundation
import CryptoKit
import Darwin

// Only the two public keys and an authenticated envelope cross the sandbox.
// The database key is independently random, so a later pairing need not rekey SQL.
public enum ThisGuyShareVault {
    typealias Store = ThisGuyShareStore
    typealias PairIdentity = P256.KeyAgreement.PrivateKey
    static let fm = FileManager.default
    static let offer = ".share-v2-offer"
    static let response = ".share-v2-response"
    static let envelope = ".share-v2-sealed"
    static let recovery = ".share-v2-repair"
    static let committedFile = "protected-store"
    static let folder = ".thisguy-pair-v2"
    static let stateFile = "owner.json"
    static let dataName = "telegram-data"
    enum Failure: Error { case changed, unavailable, busy, exchange, migration }

    // Private launch journal. Never infer success from the existence of a
    // staging directory, or from the shared envelope alone.
    enum LaunchStep: String {
        case copying, checking, starting, manager, accounts, ready
    }
    static func launchStep(_ root: URL) throws -> LaunchStep? {
        let dir = root.appendingPathComponent(folder)
        guard try Store.attributes(dir.appendingPathComponent("launch-step")) != nil else { return nil }
        let bytes = try Store.readFile(in: dir, path: ["launch-step"], limit: 32)
        guard let step = LaunchStep(rawValue: String(decoding: bytes, as: UTF8.self)) else { throw Failure.changed }
        return step
    }
    static func record(_ step: LaunchStep, in root: URL) throws {
        try Data(step.rawValue.utf8).write(to: root.appendingPathComponent(folder).appendingPathComponent("launch-step"), options: .atomic)
    }

    enum LaunchPlan { case original, staged, exchanged, active }
    static func launchPlan(root: URL, group: URL, state: Owner) throws -> LaunchPlan {
        let target = state.selection.directory(in: group)
        let saved = try Store.selection(in: root)
        guard let material = state.material, material.count == 48, let peer = state.peer,
              saved == state.selection || (saved == nil && state.fresh && !state.active),
              try Store.directoryExists(target) else { throw Failure.changed }
        let dir = root.appendingPathComponent(folder)
        let live = target.appendingPathComponent(dataName)
        let marked = try Store.attributes(dir.appendingPathComponent(committedFile)) != nil
        if state.active {
            guard marked, Store.isReady(target, protected: true) else { throw Failure.changed }
            return .active
        }
        let link = try Link(own: PairIdentity(rawRepresentation: state.secret), peer: peer, app: true, target: target)
        if try Store.directoryExists(live), try Store.attributes(live.appendingPathComponent(envelope)) != nil {
            guard marked, Store.isReady(target, protected: true),
                  try link.open(Store.readFile(in: target, path: [dataName, envelope], limit: 256)) == material else { throw Failure.changed }
            return .exchanged
        }
        if state.fresh {
            guard saved == nil, try Store.attributes(live) == nil else { throw Failure.changed }
        }
        _ = try Store.checkedKey(at: state.fresh ? root : target, privateRoot: root)
        if marked {
            let bytes = try Store.readFile(in: dir, path: [committedFile], limit: 36)
            guard let id = UUID(uuidString: String(decoding: bytes, as: UTF8.self)),
                  try link.open(Store.readFile(in: dir, path: ["snapshot-" + id.uuidString, envelope], limit: 256)) == material else {
                throw Failure.changed
            }
            return .staged
        }
        return .original
    }

    struct Owner: Codable {
        let selection: Store.Selection
        let secret: Data
        let fresh: Bool
        var peer: Data?
        var material: Data?
        var active = false
        var repair: UUID?
    }

    struct Link {
        let key: SymmetricKey
        let context: Data
        let code: String
        init(own: PairIdentity, peer: Data, app: Bool, target: URL) throws {
            let mine = own.publicKey.rawRepresentation
            guard peer.count == mine.count, mine != peer else { throw Failure.changed }
            let other = try P256.KeyAgreement.PublicKey(rawRepresentation: peer)
            let shared = try own.sharedSecretFromKeyAgreement(with: other)
            let transcript = app ? mine + peer : peer + mine
            let salt = Data(("ThisGuy.private-share.v2:" + target.lastPathComponent).utf8)
            context = salt + transcript
            key = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: salt, sharedInfo: Data("database".utf8) + transcript, outputByteCount: 32)
            let display = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: salt, sharedInfo: Data("compare".utf8) + transcript, outputByteCount: 8)
            code = display.withUnsafeBytes { bytes in
                stride(from: 0, to: 8, by: 2).map { String(format: "%02X%02X", bytes[$0], bytes[$0+1]) }.joined(separator: " ")
            }
        }
        func seal(_ data: Data) throws -> Data {
            guard data.count == 48, let result = try AES.GCM.seal(data, using: key, authenticating: context).combined else { throw Failure.changed }
            return result
        }
        func open(_ data: Data) throws -> Data {
            let result = try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: key, authenticating: context)
            guard result.count == 48 else { throw Failure.changed }
            return result
        }
    }

    static func local(_ root: URL) throws -> URL {
        var dir = root.appendingPathComponent(folder, isDirectory: true)
        if try !Store.directoryExists(dir) {
            try fm.createDirectory(at: dir, withIntermediateDirectories: false)
        }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try dir.setResourceValues(values)
        return dir
    }
    static func owner(_ root: URL) throws -> Owner? {
        let dir = root.appendingPathComponent(folder)
        guard try Store.attributes(dir.appendingPathComponent(stateFile)) != nil else {
            guard try Store.attributes(dir.appendingPathComponent(committedFile)) == nil,
                  try Store.attributes(dir.appendingPathComponent("launch-step")) == nil else { throw Failure.changed }
            return nil
        }
        let state = try JSONDecoder().decode(Owner.self, from: Store.readFile(in: dir, path: [stateFile], limit: 4096))
        if state.material == nil {
            guard !state.active, try Store.attributes(dir.appendingPathComponent(committedFile)) == nil,
                  try Store.attributes(dir.appendingPathComponent("launch-step")) == nil else { throw Failure.changed }
        }
        return state
    }
    static func save(_ state: Owner, root: URL) throws {
        let file = try local(root).appendingPathComponent(stateFile)
        try JSONEncoder().encode(state).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    static func publish(_ state: Owner, group: URL) throws {
        let target = state.selection.directory(in: group)
        guard try Store.directoryExists(target) else { throw Failure.changed }
        let file = group.appendingPathComponent(Store.shareLocator)
        try JSONEncoder().encode(state.selection).write(to: file, options: .atomic)
        let key = try PairIdentity(rawRepresentation: state.secret)
        try key.publicKey.rawRepresentation.write(to: target.appendingPathComponent(offer), options: .atomic)
        if let repair = state.repair {
            try Data(repair.uuidString.utf8).write(to: target.appendingPathComponent(recovery), options: .atomic)
        } else if state.active {
            _ = Darwin.unlink(target.appendingPathComponent(recovery).path)
        }
    }
    static func begin(root: URL, group: URL, name: String) throws {
        guard try owner(root) == nil else { throw Failure.changed }
        let prior = try Store.selection(in: root)
        let selected = prior ?? Store.Selection(group: name, installation: UUID())
        guard selected.group == name else { throw Failure.changed }
        let target = selected.directory(in: group)
        if prior == nil {
            guard Store.isReady(root) else { throw Failure.unavailable }
            try fm.createDirectory(at: target, withIntermediateDirectories: false)
            var url = target
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try url.setResourceValues(values)
        } else {
            _ = try Store.checkedKey(at: target, privateRoot: root)
        }
        let state = Owner(selection: selected, secret: PairIdentity().rawRepresentation, fresh: prior == nil)
        try save(state, root: root)
        try publish(state, group: group)
    }
    static func code(_ state: Owner, group: URL) throws -> String? {
        let target = state.selection.directory(in: group)
        let name = state.repair.map { response + "-" + $0.uuidString } ?? response
        guard try Store.attributes(target.appendingPathComponent(name)) != nil else { return nil }
        let peer = try Store.readFile(in: target, path: [name], limit: 128)
        return try Link(own: PairIdentity(rawRepresentation: state.secret), peer: peer, app: true, target: target).code
    }
    // An extension reinstall may lose its private key. Only a locally initiated
    // recovery and a second manual comparison may authorize a replacement.
    static func setRecovery(root: URL, group: URL, enabled: Bool) throws {
        guard var state = try owner(root), state.active, state.material != nil else { throw Failure.changed }
        state.repair = enabled ? UUID() : nil
        try save(state, root: root)
        try publish(state, group: group)
    }
    static func recover(root: URL, group: URL, expected: String) throws {
        guard var state = try owner(root), state.active, let repair = state.repair,
              let material = state.material else { throw Failure.changed }
        let target = state.selection.directory(in: group)
        guard Store.isReady(target, protected: true) else { throw Failure.changed }
        let peer = try Store.readFile(in: target, path: [response + "-" + repair.uuidString], limit: 128)
        let link = try Link(own: PairIdentity(rawRepresentation: state.secret), peer: peer, app: true, target: target)
        guard link.code == expected else { throw Failure.changed }
        let box = try link.seal(material)
        state.peer = peer
        state.repair = nil
        try save(state, root: root)
        try box.write(to: target.appendingPathComponent(dataName).appendingPathComponent(envelope), options: .atomic)
        try publish(state, group: group)
    }
    static func confirm(root: URL, group: URL, expected: String) throws {
        guard var state = try owner(root), !state.active, state.material == nil else { throw Failure.changed }
        let target = state.selection.directory(in: group)
        let peer = try Store.readFile(in: target, path: [response], limit: 128)
        let link = try Link(own: PairIdentity(rawRepresentation: state.secret), peer: peer, app: true, target: target)
        guard link.code == expected else { throw Failure.changed }
        state.peer = peer
        let random = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        state.material = random + SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
        try save(state, root: root)
    }
    static func cancelUncommitted(_ state: Owner, root: URL, group: URL) throws {
        guard !state.active, state.material == nil, let current = try owner(root), !current.active,
              current.selection == state.selection, current.material == state.material,
              try Store.attributes(local(root).appendingPathComponent(committedFile)) == nil else { throw Failure.changed }
        let target = state.selection.directory(in: group)
        guard try Store.directoryExists(target) else { throw Failure.changed }
        let data = target.appendingPathComponent(dataName)
        if state.fresh {
            guard try Store.attributes(data) == nil, try Store.selection(in: root) == nil else { throw Failure.changed }
        } else {
            guard try Store.attributes(data.appendingPathComponent(envelope)) == nil,
                  try Store.selection(in: root) == state.selection else { throw Failure.changed }
            _ = try Store.checkedKey(at: target, privateRoot: root)
        }
        for name in [offer, response] {
            let file = target.appendingPathComponent(name)
            if try Store.attributes(file) != nil, Darwin.unlink(file.path) != 0 { throw Failure.unavailable }
        }
        try fm.removeItem(at: local(root).appendingPathComponent(stateFile))
    }

    // Share locks the legacy store for its process lifetime (makeTempContext
    // caches live DB handles). The owner only migrates on a cold launch.
    static func lock(_ target: URL, exclusive: Bool) throws -> Int32 {
        let fd = Darwin.open(target.appendingPathComponent(".share-v2-lock").path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw Failure.unavailable }
        guard flock(fd, (exclusive ? LOCK_EX : LOCK_SH) | LOCK_NB) == 0 else {
            _ = Darwin.close(fd)
            throw Failure.busy
        }
        return fd
    }
    public enum Access {
        case challenge(String)
        case unlocked(Data, Bool)
    }
    static func access(target: URL, sandbox: URL) throws -> Access {
        let privateDir = try local(sandbox)
        let identity = privateDir.appendingPathComponent("extension.bin")
        let pin = privateDir.appendingPathComponent("paired.bin")
        let pending = privateDir.appendingPathComponent("challenge.bin")
        let pinned = try Store.attributes(pin) != nil
        let keyFile = target.appendingPathComponent(dataName).appendingPathComponent(envelope)
        if try Store.attributes(target.appendingPathComponent(offer)) == nil {
            guard !pinned, try Store.attributes(keyFile) == nil,
                  let legacy = Store.extensionKey(at: target) else { throw Failure.changed }
            return .unlocked(legacy, false)
        }
        let peer = try Store.readFile(in: target, path: [offer], limit: 128)
        let binding = Data(target.lastPathComponent.utf8) + peer
        if pinned {
            guard try Data(contentsOf: pin) == binding else { throw Failure.changed }
        }
        var repair: UUID?
        if try Store.attributes(target.appendingPathComponent(recovery)) != nil {
            let bytes = try Store.readFile(in: target, path: [recovery], limit: 36)
            guard let id = UUID(uuidString: String(decoding: bytes, as: UTF8.self)) else { throw Failure.changed }
            repair = id
        }
        let secret: PairIdentity
        if try Store.attributes(identity) != nil {
            secret = try PairIdentity(rawRepresentation: Data(contentsOf: identity))
        } else {
            guard !pinned || repair != nil else { throw Failure.changed }
            secret = PairIdentity()
            try secret.rawRepresentation.write(to: identity, options: [.atomic, .completeFileProtection])
        }
        let link = try Link(own: secret, peer: peer, app: false, target: target)
        if try Store.attributes(keyFile) == nil || repair != nil {
            guard !pinned || repair != nil else { throw Failure.changed }
            try binding.write(to: pending, options: [.atomic, .completeFileProtection])
            let name = repair.map { response + "-" + $0.uuidString } ?? response
            try secret.publicKey.rawRepresentation.write(to: target.appendingPathComponent(name), options: .atomic)
            return .challenge(link.code)
        }
        guard Store.isReady(target, protected: true) else { throw Failure.changed }
        if !pinned {
            guard try Data(contentsOf: pending) == binding else { throw Failure.changed }
        }
        let data = try link.open(Store.readFile(in: target, path: [dataName, envelope], limit: 256))
        return .unlocked(data, true)
    }
    static func pinExtension(target: URL, sandbox: URL, material: Data) throws {
        let dir = try local(sandbox)
        let peer = try Store.readFile(in: target, path: [offer], limit: 128)
        let own = try PairIdentity(rawRepresentation: Data(contentsOf: dir.appendingPathComponent("extension.bin")))
        let link = try Link(own: own, peer: peer, app: false, target: target)
        guard try link.open(Store.readFile(in: target, path: [dataName, envelope], limit: 256)) == material else { throw Failure.changed }
        try Store.verifyPairPin(Data(target.lastPathComponent.utf8) + peer, at: dir.appendingPathComponent("paired.bin"))
    }

    static func databasePaths(_ data: URL) throws -> [String] {
        var paths = ["accounts-metadata/db", "accounts-metadata/guard_db"]
        for name in try fm.contentsOfDirectory(atPath: data.path) where name.hasPrefix("account-") && UInt64(name.dropFirst(8)) != nil {
            paths.append(name + "/postbox/db")
        }
        return paths
    }

    static func checkDirectory(_ root: URL, path: String) throws -> Bool {
        var url = root
        for part in path.split(separator: "/") {
            url.appendPathComponent(String(part))
            if try !Store.directoryExists(url) { return false }
        }
        for name in try fm.contentsOfDirectory(atPath: url.path) where name.hasPrefix("db_sqlite") {
            let file = url.appendingPathComponent(name)
            guard let attr = try Store.attributes(file) else { continue }
            if name == "db_sqlite-reencrypt" {
                guard try Store.directoryExists(file) else { throw Failure.changed }
            } else {
                guard attr[.type] as? FileAttributeType == .typeRegular,
                      (attr[.referenceCount] as? NSNumber)?.intValue == 1 else { throw Failure.changed }
            }
        }
        return try Store.attributes(url.appendingPathComponent("db_sqlite")) != nil
    }

    // A cold-start copy is prepared entirely in the app sandbox. The exclusive
    // swap leaves the original as a private rollback snapshot. Never emulate
    // swap with two renames or delete the live tree on an error.
    static func activate(root: URL, group: URL, state: Owner, allowCopy: Bool,
                         convert: (URL, Data, Data) throws -> Void,
                         validate: (URL, Data) throws -> Void) throws -> URL {
        let target = state.selection.directory(in: group)
        guard let peer = state.peer, let material = state.material, material.count == 48,
              try Store.directoryExists(target) else { throw Failure.changed }
        let data = target.appendingPathComponent(dataName, isDirectory: true)
        let link = try Link(own: PairIdentity(rawRepresentation: state.secret), peer: peer, app: true, target: target)
        let fd = try lock(target, exclusive: true)
        defer { _ = Darwin.close(fd) }
        let saved = try Store.selection(in: root)
        guard saved == state.selection || (saved == nil && state.fresh && !state.active) else { throw Failure.changed }
        let marker = try local(root).appendingPathComponent(committedFile)
        if try Store.attributes(data.appendingPathComponent(envelope)) == nil {
            guard allowCopy, !state.active else { throw Failure.changed }
            // Only retry a pre-swap crash if the authenticated staged copy is
            // still private. After a swap, missing group files cannot authorize
            // a downgrade, even if an old shared snapshot is replayed.
            if try Store.attributes(marker) != nil {
                let bytes = try Data(contentsOf: marker)
                guard let id = UUID(uuidString: String(decoding: bytes, as: UTF8.self)) else { throw Failure.changed }
                let prior = try local(root).appendingPathComponent("snapshot-" + id.uuidString)
                guard try link.open(Store.readFile(in: prior, path: [envelope], limit: 256)) == material else { throw Failure.changed }
            }
            let source = state.fresh ? root : target
            guard Store.isReady(source), try Store.readFile(in: target, path: [response], limit: 128) == peer else { throw Failure.changed }
            let previous = try Store.checkedKey(at: source, privateRoot: root)
            let sourceData = source.appendingPathComponent(dataName)
            let snapshot = UUID()
            let stage = try local(root).appendingPathComponent("snapshot-" + snapshot.uuidString, isDirectory: true)
            var committed = false
            defer { if !committed { try? fm.removeItem(at: stage) } }
            try fm.copyItem(at: sourceData, to: stage)
            guard try Store.directoryExists(stage),
                  try Store.directoryExists(stage.appendingPathComponent("accounts-metadata")),
                  try Store.readFile(in: stage, path: [".tempkey"], limit: 48) == previous else { throw Failure.changed }
            try convert(stage, previous, material)
            try fm.removeItem(at: stage.appendingPathComponent(".tempkey"))
            try link.seal(material).write(to: stage.appendingPathComponent(envelope), options: .atomic)
            try validate(stage, material)
            guard try link.open(Store.readFile(in: stage, path: [envelope], limit: 256)) == material else { throw Failure.changed }
            if state.fresh {
                try Store.migrateSubscriptions(from: root, privateRoot: root, target: target)
                let settings = root.appendingPathComponent("ghostgram/settings")
                if try Store.directoryExists(settings) {
                    let ghost = target.appendingPathComponent("ghostgram")
                    if try !Store.directoryExists(ghost) { try fm.createDirectory(at: ghost, withIntermediateDirectories: false) }
                    let destination = ghost.appendingPathComponent("settings")
                    if try !Store.directoryExists(destination) { try fm.copyItem(at: settings, to: destination) }
                }
            }
            let flags = state.fresh ? UInt32(RENAME_EXCL) : UInt32(RENAME_SWAP)
            try Data(snapshot.uuidString.utf8).write(to: marker, options: .atomic)
            guard renamex_np(stage.path, data.path, flags) == 0 else {
                try fm.removeItem(at: marker)
                throw Failure.exchange
            }
            committed = true
        }
        guard Store.isReady(target, protected: true),
              try Store.attributes(marker) != nil,
              try link.open(Store.readFile(in: target, path: [dataName, envelope], limit: 256)) == material else { throw Failure.changed }
        try validate(data, material)
        if saved == nil {
            try JSONEncoder().encode(state.selection).write(to: root.appendingPathComponent(Store.locator), options: .atomic)
        }
        var final = state
        final.active = true
        try save(final, root: root)
        try publish(final, group: group)
        return target
    }
}
