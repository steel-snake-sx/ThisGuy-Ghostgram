import Foundation

@main
struct ThisGuyShareStoreTests {
    typealias Store = ThisGuyShareStore

    static func main() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: temp, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: temp) }
        let original = temp.appendingPathComponent("private")
        let shared = temp.appendingPathComponent("group")
        let other = shared.appendingPathComponent("telegram-data/accounts-metadata/atomic-state")
        let metadata = original.appendingPathComponent("telegram-data/accounts-metadata/atomic-state")
        let key = original.appendingPathComponent("telegram-data/.tempkey")
        let settings = original.appendingPathComponent("ghostgram/settings/config")
        let vless = original.appendingPathComponent("ghostgram/vless/subscriptions.json")
        try fm.createDirectory(at: vless.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("subscription".utf8).write(to: vless)
        for file in [other, metadata, settings] {
            try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        try Data("other".utf8).write(to: other)
        try Data("account".utf8).write(to: metadata)
        try Data("config".utf8).write(to: settings)
        try Data("unrelated".utf8).write(to: original.appendingPathComponent("notes"))
        let bad = try? Store.prepare(privateRoot: original, groupRoot: shared, group: "group.example")
        precondition(bad == nil)
        let before = try Store.selection(in: original)
        precondition(before == nil)
        try Data(repeating: 1, count: 48).write(to: key)
        let folder = try Store.prepare(privateRoot: original, groupRoot: shared, group: "group.example")
        guard let selection = try Store.selection(in: original) else { fatalError("no selection") }
        let published = try Store.selection(in: shared, locatorName: Store.shareLocator)
        precondition(selection == published && selection.directory(in: shared) == folder)
        precondition(Store.isReady(folder) && Store.isReady(original))
        precondition(!fm.fileExists(atPath: folder.appendingPathComponent("notes").path))
        let saved = try Data(contentsOf: folder.appendingPathComponent("ghostgram/settings/config"))
        let personal = Store.privateSubscriptions(privateRoot: original, target: folder)
        let subscriptions = try Data(contentsOf: personal)
        precondition(subscriptions == Data("subscription".utf8))
        precondition(!fm.fileExists(atPath: folder.appendingPathComponent("ghostgram/vless").path))
        let otherData = try Data(contentsOf: other)
        precondition(saved == Data("config".utf8) && otherData == Data("other".utf8))
        try fm.removeItem(at: shared.appendingPathComponent(Store.shareLocator))
        func resume() throws -> URL {
            return try Store.resume(selection, groupRoot: shared, privateRoot: original)
        }
        // Simulate 3770 with newer subscriptions than its original snapshot.
        try fm.removeItem(at: personal.deletingLastPathComponent())
        let legacy = folder.appendingPathComponent("ghostgram/vless/subscriptions.json")
        try fm.createSymbolicLink(at: legacy.deletingLastPathComponent(), withDestinationURL: vless.deletingLastPathComponent())
        precondition((try? resume()) == nil)
        precondition(!fm.fileExists(atPath: personal.path) && fm.fileExists(atPath: vless.path))
        try fm.removeItem(at: legacy.deletingLastPathComponent())
        try fm.createDirectory(at: legacy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("current".utf8).write(to: legacy)
        let resumed = try resume()
        precondition(resumed == folder)
        precondition(!fm.fileExists(atPath: legacy.path))
        try Data("replacement".utf8).write(to: legacy)
        _ = try resume()
        let current = try Data(contentsOf: personal)
        precondition(current == Data("current".utf8))
        let extensionKey = Store.extensionKey(at: folder)
        precondition(extensionKey == Data(repeating: 1, count: 48))
        let pin = Data(repeating: 3, count: 32)
        try Store.verifyPin(pin, root: temp)
        try Store.verifyPin(pin, root: temp)
        do {
            try Store.verifyPin(Data(repeating: 4, count: 32), root: temp)
            fatalError("accepted changed pin")
        } catch Store.StoreError.unavailable {}
        let link = folder.appendingPathComponent("telegram-data/account-42")
        try fm.createSymbolicLink(at: link, withDestinationURL: original)
        precondition((try? resume()) == nil)
        try fm.removeItem(at: link)
        let pointer = shared.appendingPathComponent(Store.shareLocator)
        let bogus = Store.Selection(group: selection.group, installation: UUID())
        try JSONEncoder().encode(bogus).write(to: pointer, options: .atomic)
        precondition((try? resume()) == nil)
        try fm.removeItem(at: pointer)
        _ = try resume()
        let sharedKey = folder.appendingPathComponent("telegram-data/.tempkey")
        try Data(repeating: 7, count: 48).write(to: sharedKey, options: .atomic)
        precondition((try? resume()) == nil)
        try fm.removeItem(at: sharedKey)
        try fm.linkItem(at: key, to: sharedKey)
        precondition((try? resume()) == nil)
        try fm.removeItem(at: folder.appendingPathComponent("telegram-data/.tempkey"))
        precondition((try? resume()) == nil)
        precondition((try? Store.prepare(privateRoot: original, groupRoot: shared, group: "group.example")) == nil)
        for size in 0 ..< 64 {
            precondition(Store.groups(in: Data(repeating: 0xff, count: size)).isEmpty)
        }
        if CommandLine.arguments.count == 3 {
            let signed = try CommandLine.arguments.dropFirst().map {
                Store.groups(in: try Data(contentsOf: URL(fileURLWithPath: $0), options: .mappedIfSafe))
            }
            precondition(!Set(signed[0]).intersection(signed[1]).isEmpty)
            print("Common signed App Groups:", Set(signed[0]).intersection(signed[1]).count)
        }
        print("Share storage checks passed")
    }
}
