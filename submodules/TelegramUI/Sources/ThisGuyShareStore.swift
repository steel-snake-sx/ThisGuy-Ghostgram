import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif
#if canImport(CryptoKit)
import CryptoKit
#endif
#if os(iOS)
import Security
#endif

// Only inspect the two bundled executables. Signed names are hints; the OS
// container lookup in each process is the authority for access.
public enum ThisGuyShareStore {
    static let base = "io.github.thisguyinc.ghostgram"
    static let locator = ".thisguy-share-v1"
    #if os(iOS)
    static func deviceCheck(accessGroup: String?) -> String {
        var hardware = "недоступен"
        if #available(iOS 13.0, *), SecureEnclave.isAvailable {
            hardware = (try? SecureEnclave.P256.Signing.PrivateKey()) == nil ? "ошибка создания ключа" : "тестовый ключ создан"
        }
        let prefix = "Secure Enclave: \(hardware).\nKeychain: "
        guard let accessGroup, !accessGroup.isEmpty else { return prefix + "группа не определена." }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "ThisGuy.Share.probe.v1",
            kSecAttrAccount as String: UUID().uuidString,
            kSecAttrAccessGroup as String: accessGroup
        ]
        let sample = Data(UUID().uuidString.utf8)
        var write = query
        write[kSecValueData as String] = sample
        write[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let added = SecItemAdd(write as CFDictionary, nil)
        guard added == errSecSuccess else { return prefix + "запись недоступна (\(added))." }
        var read = query
        read[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(read as CFDictionary, &result)
        let deleted = SecItemDelete(query as CFDictionary)
        guard deleted == errSecSuccess else { return prefix + "ошибка удаления тестовой записи (\(deleted))." }
        guard status == errSecSuccess, (result as? Data) == sample else { return prefix + "ошибка чтения (\(status))." }
        return prefix + "запись и чтение в приложении работают."
    }
    #endif
    private static let fm = FileManager.default

    static func groups(in image: Data) -> [String] {
        func word(_ start: Int, big: Bool = false) -> Int {
            var value = 0
            for index in 0 ..< 4 {
                value = (value << 8) | Int(image[start + (big ? index : 3 - index)])
            }
            return value
        }
        guard image.count >= 32, word(0) == 0xfeedfacf, word(4) == 0x0100000c else { return [] }
        var offset = 32
        let end = offset + word(20)
        guard end <= image.count, word(16) <= 65536 else { return [] }
        for _ in 0 ..< word(16) {
            guard offset + 8 <= end else { return [] }
            let size = word(offset + 4)
            guard size >= 8, offset + size <= end else { return [] }
            defer { offset += size }
            guard word(offset) == 0x1d else { continue }
            guard size == 16 else { return [] }
            let blob = word(offset + 8)
            let limit = blob + word(offset + 12)
            guard blob + 12 <= limit, limit <= image.count, word(blob, big: true) == 0xfade0cc0 else { return [] }
            let length = word(blob + 4, big: true)
            let count = word(blob + 8, big: true)
            guard count <= 128, 12 + count * 8 <= length, blob + length <= limit else { return [] }
            for slot in 0 ..< count {
                let entry = blob + 12 + 8 * slot
                guard word(entry, big: true) == 5 else { continue }
                let pos = blob + word(entry + 4, big: true)
                guard pos >= blob + 12 + count * 8, pos + 8 <= blob + length, word(pos, big: true) == 0xfade7171 else { return [] }
                let bytes = word(pos + 4, big: true)
                guard bytes >= 8, bytes <= 1024 * 1024, pos + bytes <= blob + length,
                      let plist = try? PropertyListSerialization.propertyList(from: image.subdata(in: pos + 8 ..< pos + bytes), format: nil) as? [String: Any],
                      let names = plist["com.apple.security.application-groups"] as? [String], names.count <= 64 else { return [] }
                return names.filter { $0.hasPrefix("group.") && !$0.contains("*") && !$0.contains("/") }
            }
        }
        return []
    }

    static func commonGroups() -> [String] {
        let bundle = Bundle.main
        let app = bundle.bundleIdentifier == base ? bundle : Bundle(url: bundle.bundleURL.deletingLastPathComponent().deletingLastPathComponent())
        guard let app, app.bundleIdentifier == base, let plugins = app.builtInPlugInsURL,
              let urls = try? fm.contentsOfDirectory(at: plugins, includingPropertiesForKeys: nil),
              let share = urls.compactMap({ Bundle(url: $0) }).first(where: { $0.bundleIdentifier == base + ".Share" }),
              let appURL = app.executableURL, let shareURL = share.executableURL,
              let mainImage = try? Data(contentsOf: appURL, options: .mappedIfSafe),
              let shareImage = try? Data(contentsOf: shareURL, options: .mappedIfSafe) else { return [] }
        return Set(groups(in: mainImage)).intersection(groups(in: shareImage)).sorted()
    }

    static func groupURL(_ name: String) -> URL? {
        #if canImport(Darwin)
        return fm.containerURL(forSecurityApplicationGroupIdentifier: name)
        #else
        return nil
        #endif
    }

    struct Selection: Codable, Equatable {
        let group: String
        let installation: UUID

        func directory(in groupURL: URL) -> URL {
            return groupURL.appendingPathComponent(".thisguy-" + self.installation.uuidString, isDirectory: true)
        }
    }

    enum StoreError: Error { case unavailable }

    // Keep each lookup relative to an open directory, so replacing a parent
    // with a symlink after the initial metadata checks cannot redirect reads.
    static func readFile(in root: URL, path: [String], limit: Int, removeMatchingCopy: Data? = nil) throws -> Data {
        let flags = O_RDONLY | O_NOFOLLOW | O_CLOEXEC
        var parent = open(root.path, flags | O_DIRECTORY)
        guard parent >= 0 else { throw StoreError.unavailable }
        defer { _ = close(parent) }
        for component in path.dropLast() {
            let child = openat(parent, component, flags | O_DIRECTORY)
            guard child >= 0 else { throw StoreError.unavailable }
            _ = close(parent)
            parent = child
        }
        guard let name = path.last else { throw StoreError.unavailable }
        let fd = openat(parent, name, flags | O_NONBLOCK)
        guard fd >= 0 else { throw StoreError.unavailable }
        defer { _ = close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              info.st_nlink == 1, info.st_size > 0, info.st_size <= limit else { throw StoreError.unavailable }
        let size = Int(info.st_size)
        var data = Data(count: size)
        try data.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
            guard let start = buffer.baseAddress else { throw StoreError.unavailable }
            var offset = 0
            while offset < size {
                let count = read(fd, start.advanced(by: offset), size - offset)
                guard count > 0 else { throw StoreError.unavailable }
                offset += count
            }
        }
        if let expected = removeMatchingCopy, data == expected {
            var current = stat()
            if fstatat(parent, name, &current, AT_SYMLINK_NOFOLLOW) == 0,
               current.st_dev == info.st_dev, current.st_ino == info.st_ino, current.st_size == info.st_size {
                guard unlinkat(parent, name, 0) == 0 else { throw StoreError.unavailable }
            }
        }
        return data
    }

    static func attributes(_ url: URL) throws -> [FileAttributeKey: Any]? {
        do {
            return try fm.attributesOfItem(atPath: url.path)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
    }

    static func directoryExists(_ url: URL) throws -> Bool {
        guard let attrs = try attributes(url) else { return false }
        guard attrs[.type] as? FileAttributeType == .typeDirectory else { throw StoreError.unavailable }
        return true
    }

    private static func regularFile(_ url: URL, size: Int? = nil) -> Bool {
        guard let attributes = try? fm.attributesOfItem(atPath: url.path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              (attributes[.referenceCount] as? NSNumber)?.intValue == 1,
              let count = attributes[.size] as? NSNumber else { return false }
        if let size { return count.intValue == size }
        return count.intValue > 0
    }

    static func isReady(_ url: URL, protected: Bool = false) -> Bool {
        let root = url.appendingPathComponent("telegram-data")
        let metadata = root.appendingPathComponent("accounts-metadata")
        for directory in [url, root, metadata] {
            guard let attrs = try? fm.attributesOfItem(atPath: directory.path),
                  attrs[.type] as? FileAttributeType == .typeDirectory else { return false }
        }
        do {
            for name in ["ghostgram", "ghostgram/settings", "ghostgram/inbox"] {
                _ = try directoryExists(url.appendingPathComponent(name))
            }
            for name in try fm.contentsOfDirectory(atPath: root.path) where name.hasPrefix("account-") && UInt64(name.dropFirst(8)) != nil {
                guard try directoryExists(root.appendingPathComponent(name)) else { return false }
            }
        } catch { return false }
        return (protected ? !fm.fileExists(atPath: root.appendingPathComponent(".tempkey").path) : regularFile(root.appendingPathComponent(".tempkey"), size: 48))
            && regularFile(metadata.appendingPathComponent("atomic-state"))
    }

    static func selection(in root: URL, locatorName: String = locator) throws -> Selection? {
        let file = root.appendingPathComponent(locatorName)
        do {
            let attrs = try fm.attributesOfItem(atPath: file.path)
            guard attrs[.type] as? FileAttributeType == .typeRegular,
                  (attrs[.referenceCount] as? NSNumber)?.intValue == 1,
                  let size = attrs[.size] as? NSNumber, size.intValue <= 4096 else { throw StoreError.unavailable }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
        return try JSONDecoder().decode(Selection.self, from: readFile(in: root, path: [locatorName], limit: 4096))
    }

    // Called at cold start before either database is opened. Do not copy the
    // rest of Application Support, follow another installation, or replace it.
    static func prepare(privateRoot: URL, groupRoot: URL, group: String) throws -> URL {
        guard try selection(in: privateRoot) == nil, isReady(privateRoot) else { throw StoreError.unavailable }
        let selected = Selection(group: group, installation: UUID())
        var target = selected.directory(in: groupRoot)
        try fm.createDirectory(at: target, withIntermediateDirectories: false)
        do {
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try target.setResourceValues(values)
            for name in ["telegram-data", "ghostgram/settings"] {
                let source = privateRoot.appendingPathComponent(name)
                if name == "ghostgram/settings" {
                    guard try directoryExists(source) else { continue }
                    try fm.createDirectory(at: target.appendingPathComponent("ghostgram"), withIntermediateDirectories: false)
                }
                let attrs = try fm.attributesOfItem(atPath: source.path)
                guard attrs[.type] as? FileAttributeType == .typeDirectory else { throw StoreError.unavailable }
                try fm.copyItem(at: source, to: target.appendingPathComponent(name))
            }
            guard isReady(target) else { throw StoreError.unavailable }
            for name in ["telegram-data/.tempkey", "telegram-data/accounts-metadata/atomic-state"] {
                let original = try Data(contentsOf: privateRoot.appendingPathComponent(name))
                guard try Data(contentsOf: target.appendingPathComponent(name)) == original else { throw StoreError.unavailable }
            }
            try migrateSubscriptions(from: privateRoot, privateRoot: privateRoot, target: target)
            try JSONEncoder().encode(selected).write(to: privateRoot.appendingPathComponent(locator), options: .atomic)
        } catch {
            try? fm.removeItem(at: target)
            throw error
        }
        // After the private commit, retry publication on launch rather than
        // switching back to a stale database if this last operation fails.
        return try resume(selected, groupRoot: groupRoot, privateRoot: privateRoot)
    }

    // A reinstall gets a different app bundle directory. Until the main app
    // publishes its own pointer, Share must not open an old installation.
    static var shareLocator: String {
        var app = Bundle.main.bundleURL
        if app.pathExtension == "appex" {
            app = app.deletingLastPathComponent().deletingLastPathComponent()
        }
        return locator + "-" + app.deletingLastPathComponent().lastPathComponent
    }

    static func privateSubscriptions(privateRoot: URL, target: URL) -> URL {
        return privateRoot.appendingPathComponent(target.lastPathComponent + "-vless/subscriptions.json")
    }

    // The private directory is the commit marker, including for an empty list.
    // Never re-import a file planted in the group after the first migration.
    static func migrateSubscriptions(from source: URL, privateRoot: URL, target: URL) throws {
        let destination = privateSubscriptions(privateRoot: privateRoot, target: target)
        let folder = destination.deletingLastPathComponent()
        if try directoryExists(folder) { return }
        let old = source.appendingPathComponent("ghostgram/vless/subscriptions.json")
        let components = ["ghostgram", "vless", "subscriptions.json"]
        let stage = privateRoot.appendingPathComponent(".vless-stage-" + UUID().uuidString)
        try fm.createDirectory(at: stage, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: stage) }
        var saved: Data?
        if try directoryExists(source.appendingPathComponent("ghostgram")),
           try directoryExists(old.deletingLastPathComponent()), let attrs = try attributes(old) {
            guard regularFile(old), let size = attrs[.size] as? NSNumber, size.intValue <= 32 * 1024 * 1024 else { throw StoreError.unavailable }
            let data = try readFile(in: source, path: components, limit: 32 * 1024 * 1024)
            let copy = stage.appendingPathComponent("subscriptions.json")
            try data.write(to: copy, options: .atomic)
            guard try Data(contentsOf: copy) == data else { throw StoreError.unavailable }
            saved = data
        }
        try fm.moveItem(at: stage, to: folder)
        if source != privateRoot, let saved, (try? Data(contentsOf: destination)) == saved {
            _ = try? readFile(in: source, path: components, limit: saved.count, removeMatchingCopy: saved)
        }
    }

    static func checkedKey(at target: URL, privateRoot: URL) throws -> Data {
        let name = "telegram-data/.tempkey"
        let original = privateRoot.appendingPathComponent(name)
        guard isReady(target), try directoryExists(privateRoot.appendingPathComponent("telegram-data")),
              regularFile(original, size: 48) else { throw StoreError.unavailable }
        let key = try Data(contentsOf: original)
        guard key.count == 48, try readFile(in: target, path: ["telegram-data", ".tempkey"], limit: 48) == key else { throw StoreError.unavailable }
        return key
    }

    static func resume(_ selected: Selection, groupRoot: URL, privateRoot: URL) throws -> URL {
        let target = selected.directory(in: groupRoot)
        _ = try checkedKey(at: target, privateRoot: privateRoot)
        let published = try selection(in: groupRoot, locatorName: shareLocator)
        guard published == nil || published == selected else { throw StoreError.unavailable }
        try migrateSubscriptions(from: target, privateRoot: privateRoot, target: target)
        if published == nil {
            try JSONEncoder().encode(selected).write(to: groupRoot.appendingPathComponent(shareLocator), options: .atomic)
        }
        return target
    }

    static func verifyPin(_ pin: Data, root: URL) throws {
        let file = root.appendingPathComponent(".thisguy-share-pin-v1")
        try verifyPairPin(pin, at: file)
    }

    static func verifyPairPin(_ pin: Data, at file: URL) throws {
        if try attributes(file) != nil {
            guard regularFile(file, size: pin.count), try Data(contentsOf: file) == pin else { throw StoreError.unavailable }
        } else {
            try pin.write(to: file, options: .atomic)
        }
    }

    // Trust on first use, then bind Share to the same installation and key
    // across app updates. The pin lives in the extension's own sandbox.
    public static func extensionKey(at target: URL) -> Data? {
        guard isReady(target), let key = try? readFile(in: target, path: ["telegram-data", ".tempkey"], limit: 48), key.count == 48 else { return nil }
        #if canImport(CryptoKit)
        if #available(iOS 13.0, macOS 10.15, *), Bundle.main.bundleIdentifier == base + ".Share" {
            let pin = Data(SHA256.hash(data: Data(target.lastPathComponent.utf8) + key))
            do {
                let root = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                try verifyPin(pin, root: root)
            } catch { return nil }
        }
        #endif
        return key
    }

    public static func extensionRoot(baseId: String) -> URL? {
        let standard = groupURL("group." + baseId)
        guard baseId == base else { return standard.flatMap { isReady($0) ? $0 : nil } }
        let matches = commonGroups().compactMap { name -> URL? in
            guard let group = groupURL(name), let selected = try? selection(in: group, locatorName: shareLocator), selected.group == name else { return nil }
            let target = selected.directory(in: group)
            guard (try? directoryExists(target)) == true else { return nil }
            return target
        }
        if !matches.isEmpty { return matches.count == 1 ? matches.first : nil }
        return standard.flatMap { isReady($0) ? $0 : nil }
    }
}
