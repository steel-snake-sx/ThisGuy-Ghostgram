import Foundation

public struct MediaBoxPlaintextRestorationResult: Equatable {
    public var decrypted: Int = 0
    public var alreadyPlain: Int = 0
    public var failed: Int = 0
    public var removedUnreadable: Int = 0

    public init() {
    }
}

public enum MediaBoxPlaintextRestoration {
    static let stagingSuffix = ".mbplain"

    private final class CandidateGroup {
        let directory: String
        let names: [String]

        init(directory: String, names: [String]) {
            self.directory = directory
            self.names = names
        }

        var primaryName: String {
            if let complete = self.names.first(where: { !$0.hasSuffix("_partial") && !$0.contains(".") }) {
                return complete
            }
            return self.names[0]
        }
    }

    private static func isCandidateName(_ name: String) -> Bool {
        if name.hasPrefix(".") || MediaBoxEncryption.isInternalFileName(name) || name.hasSuffix(".meta") {
            return false
        }
        if name == "storage" || name == "cache-storage" || name == "cache" || name == "short-cache" || name == "animation-cache" {
            return false
        }
        return true
    }

    private static func groups(in directory: String) -> [CandidateGroup] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory) else {
            return []
        }
        var grouped: [String: [String]] = [:]
        var order: [String] = []
        for name in names {
            if MediaBoxEncryption.isScratchFileName(name) {
                var info = stat()
                let path = directory + "/" + name
                if lstat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG {
                    _ = unlink(path)
                }
                continue
            }
            if !isCandidateName(name) {
                continue
            }
            var info = stat()
            if lstat(directory + "/" + name, &info) != 0 || (info.st_mode & S_IFMT) != S_IFREG {
                continue
            }
            let key = "\(info.st_dev):\(info.st_ino)"
            if grouped[key] == nil {
                grouped[key] = [name]
                order.append(key)
            } else {
                grouped[key]?.append(name)
            }
        }
        return order.compactMap { key in
            guard let list = grouped[key] else {
                return nil
            }
            return CandidateGroup(directory: directory, names: list.sorted())
        }
    }

    public static func decryptPartialFile(from sourcePath: String, ranges: [Range<Int64>], to destinationPath: String, keystream: MediaBoxFileKeystream) -> Bool {
        guard let sourceSize = fileSize(sourcePath), sourceSize >= MediaBoxFileCipher.headerLength else {
            return false
        }
        let logicalSize = sourceSize - MediaBoxFileCipher.headerLength
        let source = open(sourcePath, O_RDONLY)
        if source < 0 {
            return false
        }
        defer {
            _ = close(source)
        }
        _ = unlink(destinationPath)
        let destination = open(destinationPath, O_WRONLY | O_CREAT | O_TRUNC, S_IRUSR | S_IWUSR)
        if destination < 0 {
            return false
        }
        defer {
            _ = close(destination)
        }
        var success = true
        let chunkSize = 1024 * 1024
        guard let buffer = malloc(chunkSize) else {
            return false
        }
        defer {
            free(buffer)
        }
        outer: for range in ranges {
            var offset = max(0, range.lowerBound)
            let upperBound = min(range.upperBound, logicalSize)
            while success && offset < upperBound {
                let count = Int(min(Int64(chunkSize), upperBound - offset))
                if mediaBoxReadFully(source, buffer, count, MediaBoxFileCipher.headerLength + offset) != count
                    || !keystream.apply(buffer, count: count, at: offset)
                    || !mediaBoxPWriteFully(destination, buffer, count, offset) {
                    success = false
                    break outer
                }
                offset += Int64(count)
            }
        }
        if success && ftruncate(destination, logicalSize) != 0 {
            success = false
        }
        if success && fsync(destination) != 0 {
            success = false
        }
        return success
    }

    public static func restore(basePath: String, key: MediaBoxEncryptionKey, partialRanges: (String) -> [Range<Int64>]?) -> MediaBoxPlaintextRestorationResult {
        var result = MediaBoxPlaintextRestorationResult()
        let encryption = MediaBoxEncryption()
        encryption.keyProvider = {
            return key
        }
        let directories = [basePath, basePath + "/cache", basePath + "/short-cache"]
        for directory in directories {
            for group in groups(in: directory) {
                let primaryPath = group.directory + "/" + group.primaryName
                guard let format = encryption.format(path: primaryPath) else {
                    result.failed += 1
                    continue
                }
                switch format {
                case .plain:
                    result.alreadyPlain += 1
                case .noKey:
                    result.failed += 1
                case .unverifiable:
                    for name in group.names {
                        _ = unlink(group.directory + "/" + name)
                        _ = unlink(group.directory + "/" + name + ".meta")
                    }
                    result.removedUnreadable += 1
                case let .encrypted(keystream):
                    let stagingPath = primaryPath + stagingSuffix
                    _ = unlink(stagingPath)
                    let isStandalonePartial = group.names.allSatisfy { $0.hasSuffix("_partial") }
                    if isStandalonePartial {
                        if group.names.count == 1, let ranges = partialRanges(primaryPath + ".meta") {
                            if decryptPartialFile(from: primaryPath, ranges: ranges, to: stagingPath, keystream: keystream) && rename(stagingPath, primaryPath) == 0 {
                                result.decrypted += 1
                            } else {
                                _ = unlink(stagingPath)
                                result.failed += 1
                            }
                        } else {
                            for name in group.names {
                                _ = unlink(group.directory + "/" + name)
                                _ = unlink(group.directory + "/" + name + ".meta")
                            }
                            result.removedUnreadable += 1
                        }
                    } else {
                        if encryption.decryptFile(from: primaryPath, to: stagingPath) && rename(stagingPath, primaryPath) == 0 {
                            for name in group.names where name != group.primaryName {
                                let path = group.directory + "/" + name
                                let linkPath = path + stagingSuffix
                                _ = unlink(linkPath)
                                if link(primaryPath, linkPath) == 0 {
                                    if rename(linkPath, path) != 0 {
                                        _ = unlink(linkPath)
                                        _ = unlink(path)
                                    }
                                } else {
                                    _ = unlink(path)
                                }
                            }
                            result.decrypted += 1
                        } else {
                            _ = unlink(stagingPath)
                            result.failed += 1
                        }
                    }
                }
            }
        }
        if result.decrypted > 0 || result.removedUnreadable > 0 {
            let _ = try? FileManager.default.removeItem(atPath: basePath + "/animation-cache")
        }
        if result.failed == 0 {
            _ = unlink(basePath + "/" + MediaBoxEncryption.configuredMarkerName)
        }
        postboxLog("MediaBoxEncryption: restored plaintext in \(basePath): decrypted \(result.decrypted), plain \(result.alreadyPlain), removed unreadable \(result.removedUnreadable), failed \(result.failed)")
        return result
    }
}
