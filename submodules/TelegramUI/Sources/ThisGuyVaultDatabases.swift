import Foundation
import Darwin
import TelegramCore

extension ThisGuyShareVault {
    private static func parameters(_ key: Data, old: Data? = nil) throws -> EngineValueBoxEncryptionParameters {
        guard key.count == 48, let k = EngineValueBoxEncryptionParameters.Key(data: key.subdata(in: 0..<32)),
              let s = EngineValueBoxEncryptionParameters.Salt(data: key.subdata(in: 32..<48)) else { throw Failure.changed }
        var previous: EngineValueBoxEncryptionParameters.Previous?
        if let old {
            let prior = try parameters(old)
            previous = .init(key: prior.key, salt: prior.salt)
        }
        return EngineValueBoxEncryptionParameters(forceEncryptionIfNoSet: true, key: k, salt: s, previous: previous, protectedShare: true)
    }

    private static func convert(_ stage: URL, previous: Data, material: Data) throws {
        let params = try parameters(material, old: previous)
        let cipher = ShareMetadataCipher(material: material)
        let metadata = stage.appendingPathComponent("accounts-metadata")
        for name in ["atomic-state", "login-tokens"] {
            let file = metadata.appendingPathComponent(name)
            if name == "login-tokens", try Store.attributes(file) == nil { continue }
            let data = try Store.readFile(in: metadata, path: [name], limit: 16 * 1024 * 1024)
            if name == "atomic-state" {
                _ = try AccountManager<TelegramAccountManagerTypes>.validateShareSnapshot(data)
            }
            let sealed = try cipher.seal(data, name: name)
            try sealed.write(to: file, options: .atomic)
            guard try cipher.open(Data(contentsOf: file), name: name) == data else { throw Failure.migration }
        }
        for path in try databasePaths(stage) {
            let exists = try checkDirectory(stage, path: path)
            if path.hasPrefix("account-"), let account = path.split(separator: "/").first {
                let file = stage.appendingPathComponent(String(account) + "/notificationsKey")
                if try Store.attributes(file) != nil {
                    guard Darwin.unlink(file.path) == 0 else { throw Failure.migration }
                }
            }
            if !exists {
                guard !path.hasPrefix("accounts-metadata/") else { throw Failure.migration }
                continue
            }
            let base = stage.appendingPathComponent(path).path
            guard EngineShareDatabase.migrateCopy(at: base, parameters: params) else { throw Failure.migration }
        }
    }

    static func validate(_ data: URL, material: Data) throws {
        let params = try parameters(material)
        let sealed = try Store.readFile(in: data, path: ["accounts-metadata", "atomic-state"], limit: 16 * 1024 * 1024 + 64)
        let cipher = ShareMetadataCipher(material: material)
        let decoded = try cipher.open(sealed, name: "atomic-state")
        if try Store.attributes(data.appendingPathComponent("accounts-metadata/login-tokens")) != nil {
            let tokens = try Store.readFile(in: data, path: ["accounts-metadata", "login-tokens"], limit: 16 * 1024 * 1024 + 64)
            _ = try cipher.open(tokens, name: "login-tokens")
        }
        let accounts = try AccountManager<TelegramAccountManagerTypes>.validateShareSnapshot(decoded)
        var required = Set(["accounts-metadata/db", "accounts-metadata/guard_db"] + accounts.map { $0 + "/postbox/db" })
        for path in try databasePaths(data) {
            if try !checkDirectory(data, path: path) { continue }
            guard EngineShareDatabase.isCurrent(at: data.appendingPathComponent(path).path, parameters: params) else {
                throw Failure.migration
            }
            required.remove(path)
        }
        guard required.isEmpty else { throw Failure.migration }
    }

    static func openOwner(root: URL, group: URL, state: Owner, allowCopy: Bool = false) throws -> URL {
        let plan = try launchPlan(root: root, group: group, state: state)
        if !state.active {
            let canCopy = allowCopy && (plan == .original || plan == .staged)
            guard canCopy || plan == .exchanged else { throw Failure.changed }
            return try activate(root: root, group: group, state: state, allowCopy: canCopy, convert: convert, validate: validate)
        }
        let target = state.selection.directory(in: group)
        guard let material = state.material, let peer = state.peer,
              try Store.selection(in: root) == state.selection, Store.isReady(target, protected: true) else { throw Failure.changed }
        let data = target.appendingPathComponent(dataName)
        try validate(data, material: material)
        let link = try Link(own: PairIdentity(rawRepresentation: state.secret), peer: peer, app: true, target: target)
        let box = data.appendingPathComponent(envelope)
        if (try? link.open(Store.readFile(in: data, path: [envelope], limit: 256))) != material {
            try link.seal(material).write(to: box, options: .atomic)
        }
        try publish(state, group: group)
        return target
    }

    private static var legacyLock: Int32?
    public static func openShare(target: URL) throws -> Access {
        let sandbox = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let fd = try lock(target, exclusive: false)
        var retainLock = false
        defer { if !retainLock { _ = Darwin.close(fd) } }
        let result = try access(target: target, sandbox: sandbox)
        switch result {
        case let .unlocked(key, true):
            try validate(target.appendingPathComponent(dataName), material: key)
            try pinExtension(target: target, sandbox: sandbox, material: key)
        case .unlocked(_, false):
            if legacyLock == nil {
                legacyLock = fd
                retainLock = true
            }
        case .challenge: break
        }
        return result
    }
}
