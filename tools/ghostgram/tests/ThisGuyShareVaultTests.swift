import Foundation
import CryptoKit

@main struct VaultTests {
    typealias Store = ThisGuyShareStore
    typealias Vault = ThisGuyShareVault
    static func main() throws {
        try exercise(fresh: false)
        try exercise(fresh: true)
        print("Vault tests passed")
    }

    static func exercise(fresh: Bool) throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: temp) }
        let root = temp.appendingPathComponent("app")
        let group = temp.appendingPathComponent("group")
        let ext = temp.appendingPathComponent("share")
        let outsider = temp.appendingPathComponent("control")
        for url in [root, group, ext, outsider] { try fm.createDirectory(at: url, withIntermediateDirectories: true) }
        let original = root.appendingPathComponent("telegram-data")
        try fm.createDirectory(at: original.appendingPathComponent("accounts-metadata"), withIntermediateDirectories: true)
        let old = Data(repeating: 7, count: 48)
        try old.write(to: original.appendingPathComponent(".tempkey"))
        let name = "accounts-metadata/atomic-state"
        let plain = Data("test accounts".utf8)
        try plain.write(to: original.appendingPathComponent(name))
        if !fresh { _ = try Store.prepare(privateRoot: root, groupRoot: group, group: "test") }
        try Vault.begin(root: root, group: group, name: "test")
        guard let pending = try Vault.owner(root) else { fatalError() }
        let target = pending.selection.directory(in: group)
        guard case let .challenge(code) = try Vault.access(target: target, sandbox: ext),
              try Vault.code(pending, group: group) == code else { fatalError() }
        guard case .challenge = try Vault.access(target: target, sandbox: outsider) else { fatalError() }
        do {
            try Vault.confirm(root: root, group: group, expected: code)
            fatalError("changed public key")
        } catch Vault.Failure.changed {}
        guard case let .challenge(retry) = try Vault.access(target: target, sandbox: ext), retry == code else { fatalError() }
        try Vault.confirm(root: root, group: group, expected: retry)
        guard let ready = try Vault.owner(root), let key = ready.material, key != old else { fatalError() }
        guard try Vault.launchPlan(root: root, group: group, state: ready) == .original,
              try Vault.launchStep(root) == nil else { fatalError() }
        try Vault.record(.copying, in: root)
        let cipher = ShareMetadataCipher(material: key)
        func verify(_ dir: URL, _ value: Data) throws {
            let sealed = try Data(contentsOf: dir.appendingPathComponent(name))
            guard value == key, try cipher.open(sealed, name: "atomic-state") == plain,
                  (try? cipher.open(sealed, name: "login-tokens")) == nil,
                  !fm.fileExists(atPath: dir.appendingPathComponent(".tempkey").path) else { fatalError() }
        }
        do {
            _ = try Vault.activate(root: root, group: group, state: ready, allowCopy: true, convert: { _, _, _ in throw Vault.Failure.migration }, validate: verify)
            fatalError("expected migration failure")
        } catch Vault.Failure.migration {}
        let source = fresh ? root : target
        guard try Store.checkedKey(at: source, privateRoot: root) == old,
              try Vault.launchStep(root) == .copying else { fatalError() }
        do {
            try Vault.cancelUncommitted(ready, root: root, group: group)
            fatalError("must preserve confirmed keys")
        } catch Vault.Failure.changed {}
        do {
            _ = try Vault.activate(root: root, group: group, state: ready, allowCopy: false, convert: { _, _, _ in fatalError() }, validate: verify)
            fatalError("unapproved retry")
        } catch Vault.Failure.changed {}
        let vaultDir = try Vault.local(root)
        let snapshot = UUID()
        let staged = vaultDir.appendingPathComponent("snapshot-" + snapshot.uuidString)
        try fm.createDirectory(at: staged, withIntermediateDirectories: false)
        try Data(snapshot.uuidString.utf8).write(to: vaultDir.appendingPathComponent(Vault.committedFile))
        precondition((try? Vault.launchPlan(root: root, group: group, state: ready)) == nil)
        let link = try Vault.Link(own: Vault.PairIdentity(rawRepresentation: ready.secret), peer: ready.peer!, app: true, target: target)
        try link.seal(key).write(to: staged.appendingPathComponent(Vault.envelope))
        guard try Vault.launchPlan(root: root, group: group, state: ready) == .staged else { fatalError() }
        _ = try Vault.activate(root: root, group: group, state: ready, allowCopy: true, convert: { dir, previous, value in
            guard previous == old, value == key else { fatalError() }
            try cipher.seal(plain, name: "atomic-state").write(to: dir.appendingPathComponent(name), options: .atomic)
        }, validate: verify)
        // Re-enter after a crash between swap and the private commit.
        try Vault.save(ready, root: root)
        guard try Vault.launchPlan(root: root, group: group, state: ready) == .exchanged else { fatalError() }
        _ = try Vault.activate(root: root, group: group, state: ready, allowCopy: false, convert: { _, _, _ in fatalError() }, validate: verify)
        guard let active = try Vault.owner(root), try Vault.launchPlan(root: root, group: group, state: active) == .active else { fatalError() }
        guard case let .unlocked(result, true) = try Vault.access(target: target, sandbox: ext), result == key else { fatalError() }
        try Vault.pinExtension(target: target, sandbox: ext, material: key)
        guard case let .unlocked(reopened, true) = try Vault.access(target: target, sandbox: ext), reopened == key else { fatalError() }
        precondition((try? Vault.access(target: target, sandbox: outsider)) == nil)
        let identity = try Vault.local(ext).appendingPathComponent("extension.bin")
        try fm.removeItem(at: identity)
        precondition((try? Vault.access(target: target, sandbox: ext)) == nil)
        precondition(!fm.fileExists(atPath: identity.path))
        try Vault.setRecovery(root: root, group: group, enabled: true)
        guard case let .challenge(nextCode) = try Vault.access(target: target, sandbox: ext),
              nextCode != code, let repairing = try Vault.owner(root),
              try Vault.code(repairing, group: group) == nextCode else { fatalError() }
        do {
            try Vault.recover(root: root, group: group, expected: code)
            fatalError("stale comparison")
        } catch Vault.Failure.changed {}
        try Vault.recover(root: root, group: group, expected: nextCode)
        guard case let .unlocked(recovered, true) = try Vault.access(target: target, sandbox: ext), recovered == key else { fatalError() }
        precondition((try? Vault.access(target: target, sandbox: outsider)) == nil)
        let box = target.appendingPathComponent("telegram-data/" + Vault.envelope)
        var bytes = try Data(contentsOf: box)
        try fm.removeItem(at: box)
        precondition((try? Vault.launchPlan(root: root, group: group, state: ready)) == nil)
        guard try Vault.launchPlan(root: root, group: group, state: active) == .active else { fatalError() }
        bytes[0] ^= 1
        try bytes.write(to: box, options: .atomic)
        precondition((try? Vault.access(target: target, sandbox: ext)) == nil)
        try fm.removeItem(at: target.appendingPathComponent(Vault.offer))
        precondition((try? Vault.access(target: target, sandbox: ext)) == nil)
        try fm.removeItem(at: Vault.local(root).appendingPathComponent(Vault.stateFile))
        do {
            _ = try Vault.owner(root)
            fatalError("missing private owner must not select legacy storage")
        } catch Vault.Failure.changed {}
    }
}
