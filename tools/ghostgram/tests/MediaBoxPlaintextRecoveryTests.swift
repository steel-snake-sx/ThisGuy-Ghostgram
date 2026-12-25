import Foundation

public func postboxLog(_ what: @autoclosure () -> String) {
    _ = what()
}

@main struct MediaBoxPlaintextRecoveryTests {
    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("mediabox-plain-recovery-" + UUID().uuidString)
        defer { try? fm.removeItem(at: root) }

        let media = root.appendingPathComponent("media")
        let cache = media.appendingPathComponent("cache")
        let shortCache = media.appendingPathComponent("short-cache")
        let animCache = media.appendingPathComponent("animation-cache")
        for dir in [media, cache, shortCache, animCache] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        guard let key = MediaBoxEncryptionKey(id: 42, key: Data((0..<32).map { UInt8($0 * 5 + 3) })),
              let wrongKey = MediaBoxEncryptionKey(id: 99, key: Data((0..<32).map { UInt8($0 * 7 + 1) })) else {
            fatalError("key init")
        }

        let marker = media.appendingPathComponent(MediaBoxEncryption.configuredMarkerName)
        let encryption = MediaBoxEncryption(configuredMarkerPath: marker.path)
        encryption.keyProvider = { key }
        encryption.encryptsWrites = true
        precondition(encryption.isConfigured && fm.fileExists(atPath: marker.path))
        guard let cipher = encryption.writeCipher() else { fatalError("cipher") }

        // 1. Complete encrypted ZIP/IPA file + hardlinked .ipa alias (simulates Probe-A-2.ipa export).
        let zipPayload = Data([0x50, 0x4B, 0x03, 0x04]) + Data((0..<90_000).map { UInt8(truncatingIfNeeded: $0 * 13 + 7) })
        let plainTemp = root.appendingPathComponent("source.bin")
        try zipPayload.write(to: plainTemp)
        let docPrimary = media.appendingPathComponent("telegram-cloud-document-1")
        let docAlias = media.appendingPathComponent("telegram-cloud-document-1.ipa")
        precondition(encryption.encryptFile(from: plainTemp.path, to: docPrimary.path, cipher: cipher))
        precondition(link(docPrimary.path, docAlias.path) == 0)
        let encryptedDocBytes = try Data(contentsOf: docAlias)
        precondition(encryptedDocBytes.starts(with: Data("TGMBENC1".utf8)))

        // 2. Encrypted raw-bitmap avatar representation in cache/ and sticker in short-cache/.
        let avatarBitmap = Data((0..<16_384).map { UInt8(truncatingIfNeeded: $0 ^ 0xA5) })
        let avatarPath = cache.appendingPathComponent("avatar-peer-1:round-60x60")
        precondition(encryption.writeEncrypted(data: avatarBitmap, to: avatarPath.path, cipher: cipher, atomic: true))

        let stickerWebp = Data("RIFF____WEBP".utf8) + Data((0..<4096).map { UInt8(truncatingIfNeeded: $0) })
        let stickerPath = shortCache.appendingPathComponent("sticker-pack-7:thumb")
        precondition(encryption.writeEncrypted(data: stickerWebp, to: stickerPath.path, cipher: cipher, atomic: true))

        // 3. Existing plaintext file that must remain untouched.
        let plainTheme = Data("PLAIN_THEME_BYTES".utf8)
        let themePath = media.appendingPathComponent("theme-plain-1")
        try plainTheme.write(to: themePath)

        // 4. Sparse encrypted _partial file with valid .meta ranges, plus an orphan _partial without .meta.
        let logicalSize: Int64 = 12_000
        let rangeA: Range<Int64> = 0..<1500
        let rangeB: Range<Int64> = 8000..<10_500
        let chunkA = Data((0..<1500).map { UInt8(truncatingIfNeeded: $0 + 1) })
        let chunkB = Data((0..<2500).map { UInt8(truncatingIfNeeded: $0 + 9) })
        let partialPath = media.appendingPathComponent("video-stream_partial")
        let partialMeta = media.appendingPathComponent("video-stream_partial.meta")
        try Data("meta".utf8).write(to: partialMeta)
        do {
            let fd = open(partialPath.path, O_WRONLY | O_CREAT | O_TRUNC, S_IRUSR | S_IWUSR)
            precondition(fd >= 0)
            let (header, ks) = cipher.makeHeader()
            var encA = chunkA
            var encB = chunkB
            precondition(ks.apply(&encA, at: rangeA.lowerBound))
            precondition(ks.apply(&encB, at: rangeB.lowerBound))
            precondition(header.withUnsafeBytes { mediaBoxWriteFully(fd, $0.baseAddress!, $0.count) })
            precondition(encA.withUnsafeBytes { mediaBoxPWriteFully(fd, $0.baseAddress!, $0.count, MediaBoxFileCipher.headerLength + rangeA.lowerBound) })
            precondition(encB.withUnsafeBytes { mediaBoxPWriteFully(fd, $0.baseAddress!, $0.count, MediaBoxFileCipher.headerLength + rangeB.lowerBound) })
            precondition(ftruncate(fd, MediaBoxFileCipher.headerLength + logicalSize) == 0)
            _ = close(fd)
        }

        let orphanPartial = media.appendingPathComponent("orphan_partial")
        precondition(encryption.writeEncrypted(data: Data(repeating: 4, count: 256), to: orphanPartial.path, cipher: cipher, atomic: true))

        // 5. Unverifiable file sealed with a different key + scratch & stale animation-cache files.
        let wrongCipher = MediaBoxFileCipher(key: wrongKey)
        let unverifiablePath = cache.appendingPathComponent("stale-key-rep:1")
        precondition(encryption.writeEncrypted(data: Data(repeating: 8, count: 512), to: unverifiablePath.path, cipher: wrongCipher, atomic: true))
        let scratchPath = media.appendingPathComponent("leftover.mbtmp")
        try Data("scratch".utf8).write(to: scratchPath)
        try Data("bad-frame".utf8).write(to: animCache.appendingPathComponent("frame-0"))

        let result = MediaBoxPlaintextRestoration.restore(basePath: media.path, key: key, partialRanges: { meta in
            meta == partialMeta.path ? [rangeA, rangeB] : nil
        })

        precondition(result.failed == 0, "unexpected failures: \(result)")
        precondition(result.decrypted == 4, "expected 4 decrypted groups, got \(result.decrypted)")
        precondition(result.alreadyPlain == 1, "expected 1 plain group, got \(result.alreadyPlain)")
        precondition(result.removedUnreadable == 2, "expected 2 unreadable groups removed, got \(result.removedUnreadable)")

        // Direct Data(contentsOf:) (how iOS PeerAvatar, StickerResources, ExternalShare read .path) must now see plaintext!
        let restoredDocPrimary = try Data(contentsOf: docPrimary)
        let restoredDocAlias = try Data(contentsOf: docAlias)
        precondition(restoredDocPrimary == zipPayload)
        precondition(restoredDocAlias == zipPayload)
        var st1 = stat(), st2 = stat()
        precondition(lstat(docPrimary.path, &st1) == 0 && lstat(docAlias.path, &st2) == 0 && st1.st_ino == st2.st_ino)
        let restoredAvatar = try Data(contentsOf: avatarPath)
        let restoredSticker = try Data(contentsOf: stickerPath)
        let restoredTheme = try Data(contentsOf: themePath)
        precondition(restoredAvatar == avatarBitmap)
        precondition(restoredSticker == stickerWebp)
        precondition(restoredTheme == plainTheme)

        let partialPlain = try Data(contentsOf: partialPath)
        precondition(Int64(partialPlain.count) == logicalSize)
        precondition(partialPlain.subdata(in: Int(rangeA.lowerBound)..<Int(rangeA.upperBound)) == chunkA)
        precondition(partialPlain.subdata(in: Int(rangeB.lowerBound)..<Int(rangeB.upperBound)) == chunkB)
        precondition(fm.fileExists(atPath: partialMeta.path))

        precondition(!fm.fileExists(atPath: orphanPartial.path))
        precondition(!fm.fileExists(atPath: unverifiablePath.path))
        precondition(!fm.fileExists(atPath: scratchPath.path))
        precondition(!fm.fileExists(atPath: animCache.path))
        precondition(!fm.fileExists(atPath: marker.path))

        encryption.deactivate()
        precondition(!encryption.isConfigured)

        // Second pass must be a clean idempotent no-op.
        let second = MediaBoxPlaintextRestoration.restore(basePath: media.path, key: key, partialRanges: { meta in
            meta == partialMeta.path ? [rangeA, rangeB] : nil
        })
        precondition(second.failed == 0 && second.decrypted == 0 && second.alreadyPlain == 5 && second.removedUnreadable == 0)
        print("MediaBox plaintext recovery tests passed")
    }
}
