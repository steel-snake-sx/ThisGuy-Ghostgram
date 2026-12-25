import Foundation
import sqlcipher

// Minimal host for the real migration extension, Database.swift and vendored
// SQLCipher. Only the Telegram record decoder and logger are fixture-specific.
public final class SqliteValueBox {}
func postboxLog(_ message: @autoclosure () -> String) { print(message()) }
enum TelegramAccountManagerTypes {}
enum AccountManager<T> {
    static func validateShareSnapshot(_ data: Data) throws -> [String] {
        try JSONDecoder().decode([String].self, from: data)
    }
}

@main struct VaultSQLTests {
    typealias Store = ThisGuyShareStore
    typealias Vault = ThisGuyShareVault
    typealias Box = SqliteValueBox
    static func main() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: base) }
        let root = base.appendingPathComponent("owner")
        let group = base.appendingPathComponent("group")
        let ext = base.appendingPathComponent("ext")
        let data = root.appendingPathComponent("telegram-data")
        for dir in [group, ext, data] { try fm.createDirectory(at: dir, withIntermediateDirectories: true) }
        let old = Data(repeating: 5, count: 48)
        try old.write(to: data.appendingPathComponent(".tempkey"))
        let records = (1...4).map { "account-\($0)" }
        let paths = ["accounts-metadata/db", "accounts-metadata/guard_db"] + records.map { $0 + "/postbox/db" }
        for (index, path) in paths.enumerated() {
            let dir = data.appendingPathComponent(path)
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let hex = index >= 4 ? String(repeating: "05", count: 48) : nil
            let db = try Box.openCipherConnection(path: dir.appendingPathComponent("db_sqlite").path, readOnly: false, hexKey: hex).get()
            precondition(db.execute("PRAGMA journal_mode=WAL; PRAGMA user_version=4; CREATE TABLE t0 (key INTEGER PRIMARY KEY, value BLOB); INSERT INTO t0 VALUES (1,'fixture-\(index)')"))
            if index >= 2 {
                precondition(db.execute("CREATE VIRTUAL TABLE ft1 USING fts5(collectionId,itemId,contents,tags); INSERT INTO ft1 VALUES (1,1,'fixture','test')"))
            }
            precondition(Box.closeConnection(db))
        }
        let metadata = data.appendingPathComponent("accounts-metadata")
        try JSONEncoder().encode(records).write(to: metadata.appendingPathComponent("atomic-state"))
        try Data("tokens".utf8).write(to: metadata.appendingPathComponent("login-tokens"))
        for record in records { try old.write(to: data.appendingPathComponent(record + "/notificationsKey")) }
        let target = try Store.prepare(privateRoot: root, groupRoot: group, group: "test")
        try Vault.begin(root: root, group: group, name: "test")
        guard case let .challenge(code) = try Vault.access(target: target, sandbox: ext) else { fatalError() }
        try Vault.confirm(root: root, group: group, expected: code)
        guard let state = try Vault.owner(root), let material = state.material else { fatalError() }
        do {
            _ = try Vault.openOwner(root: root, group: group, state: state)
            fatalError("a normal launch must not migrate")
        } catch Vault.Failure.changed {}
        let reader = try Vault.lock(target, exclusive: false)
        do {
            _ = try Vault.openOwner(root: root, group: group, state: state, allowCopy: true)
            fatalError("busy extension")
        } catch Vault.Failure.busy {}
        close(reader)
        _ = try Vault.openOwner(root: root, group: group, state: state, allowCopy: true)
        guard let active = try Vault.owner(root), active.active else { fatalError() }
        let dir = try Vault.local(root)
        let snapshots = try fm.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("snapshot-") }
        guard snapshots.count == 1, try Vault.launchStep(root) == nil else { fatalError() }
        let original = dir.appendingPathComponent(snapshots[0])
        let before = try Data(contentsOf: original.appendingPathComponent("accounts-metadata/atomic-state"))
        try Vault.record(.manager, in: root)
        _ = try Vault.openOwner(root: root, group: group, state: active)
        guard let updated = try Vault.owner(root), updated.material == material,
              try Vault.launchStep(root) == .manager,
              try fm.contentsOfDirectory(atPath: dir.path).filter({ $0.hasPrefix("snapshot-") }) == snapshots,
              try Data(contentsOf: original.appendingPathComponent("accounts-metadata/atomic-state")) == before,
              try JSONDecoder().decode([String].self, from: before) == records else { fatalError() }
        let live = target.appendingPathComponent("telegram-data")
        guard case let .unlocked(key, true) = try Vault.access(target: target, sandbox: ext), key == material else { fatalError() }
        let tokens = try Data(contentsOf: live.appendingPathComponent("accounts-metadata/login-tokens"))
        guard try ShareMetadataCipher(material: key).open(tokens, name: "login-tokens") == Data("tokens".utf8) else { fatalError() }
        for record in records { precondition(!fm.fileExists(atPath: live.appendingPathComponent(record + "/notificationsKey").path)) }
        for (index, path) in paths.enumerated() {
            let file = live.appendingPathComponent(path + "/db_sqlite").path
            precondition(Box.probeMainFileCode(databasePath: file, hexKey: nil) != SQLITE_OK)
            precondition(Box.probeMainFileCode(databasePath: file, hexKey: String(repeating: "05", count: 48)) != SQLITE_OK)
            let db = try Box.openCipherConnection(path: file, readOnly: true, hexKey: key.map { String(format: "%02x", $0) }.joined()).get()
            var query: OpaquePointer?
            precondition(sqlite3_prepare_v2(db.handle, "SELECT value FROM t0 WHERE key=1", -1, &query, nil) == SQLITE_OK)
            precondition(sqlite3_step(query) == SQLITE_ROW)
            precondition(String(cString: sqlite3_column_text(query, 0)) == "fixture-\(index)")
            sqlite3_finalize(query)
            if index >= 2 {
                precondition(sqlite3_prepare_v2(db.handle, "SELECT itemId FROM ft1 WHERE ft1 MATCH 'fixture'", -1, &query, nil) == SQLITE_OK)
                precondition(sqlite3_step(query) == SQLITE_ROW && sqlite3_column_int(query, 0) == 1)
                sqlite3_finalize(query)
            }
            precondition(Box.closeConnection(db))
        }
        let missing = live.appendingPathComponent(paths.last! + "/db_sqlite")
        try fm.moveItem(at: missing, to: base.appendingPathComponent("held"))
        precondition((try? Vault.openOwner(root: root, group: group, state: active)) == nil)
        precondition(!fm.fileExists(atPath: missing.path))
        print("SQL migration passed")
    }
}
