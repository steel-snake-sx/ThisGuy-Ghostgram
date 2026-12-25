import Foundation
#if canImport(Darwin)
import Darwin
#endif
#if canImport(CryptoKit)
import CryptoKit
#endif
#if canImport(Security)
import Security
#endif

public struct GGBarkConfig: Codable, Equatable {
    public static let defaultServerUrl = "https://api.day.app"
    public static let fileName = ".thisguy-bark-config-v1.json"

    public var version: Int
    public var routingEnabled: Bool
    public var serverUrl: String
    public var deviceKey: String
    public var encryptionEnabled: Bool
    public var encryptionKey: String

    public init(
        version: Int = 1,
        routingEnabled: Bool = true,
        serverUrl: String = GGBarkConfig.defaultServerUrl,
        deviceKey: String = "",
        encryptionEnabled: Bool = false,
        encryptionKey: String = ""
    ) {
        self.version = version
        self.routingEnabled = routingEnabled
        self.serverUrl = serverUrl
        self.deviceKey = deviceKey
        self.encryptionEnabled = encryptionEnabled
        self.encryptionKey = encryptionKey
    }

    public var isConfigured: Bool {
        return GGBarkConfig.normalizeServerUrl(self.serverUrl) != nil && GGBarkConfig.isValidDeviceKey(self.deviceKey)
    }

    public var serverHost: String? {
        guard let normalized = GGBarkConfig.normalizeServerUrl(self.serverUrl),
              let url = URL(string: normalized) else {
            return nil
        }
        if let port = url.port {
            return "\(url.host ?? normalized):\(port)"
        }
        return url.host
    }

    public var pushEndpointUrl: String? {
        guard let normalized = GGBarkConfig.normalizeServerUrl(self.serverUrl) else {
            return nil
        }
        return normalized + "/push"
    }

    public var shareableBarkUrl: String? {
        guard let normalized = GGBarkConfig.normalizeServerUrl(self.serverUrl),
              GGBarkConfig.isValidDeviceKey(self.deviceKey) else {
            return nil
        }
        return normalized + "/" + self.deviceKey
    }

    public static func normalizeServerUrl(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") {
            text.removeLast()
        }
        guard !text.isEmpty,
              let components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = components.host, !host.isEmpty,
              components.user == nil,
              components.password == nil,
              components.query == nil,
              components.fragment == nil else {
            return nil
        }
        let path = components.path
        var normalized = URLComponents()
        normalized.scheme = scheme
        normalized.host = host
        normalized.port = components.port
        normalized.path = path
        guard var result = normalized.string else {
            return nil
        }
        while result.hasSuffix("/") {
            result.removeLast()
        }
        return result
    }

    public static func isValidDeviceKey(_ raw: String) -> Bool {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard key.count >= 8 && key.count <= 128 else {
            return false
        }
        return key.utf8.allSatisfy { byte in
            (48 ... 57).contains(byte) || (65 ... 90).contains(byte) || (97 ... 122).contains(byte) || byte == 45 || byte == 95
        }
    }

    public static func isValidEncryptionKey(_ raw: String) -> Bool {
        let utf8 = Array(raw.utf8)
        guard utf8.count == 32 else {
            return false
        }
        return utf8.allSatisfy { $0 >= 33 && $0 <= 126 }
    }

    /// Parses either a raw device key or a pasted Bark URL like `https://api.day.app/<key>/...`.
    public static func parseDeviceKeyInput(_ raw: String, fallbackServerUrl: String) -> (serverUrl: String, deviceKey: String)? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return (fallbackServerUrl, "")
        }
        if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://"),
           let parts = URLComponents(string: trimmed),
           let scheme = parts.scheme?.lowercased(),
           let host = parts.host, !host.isEmpty {
            let segments = parts.path.split(separator: "/").map(String.init)
            guard let candidateKey = segments.first, GGBarkConfig.isValidDeviceKey(candidateKey) else {
                return nil
            }
            var server = URLComponents()
            server.scheme = scheme
            server.host = host
            server.port = parts.port
            guard let serverString = server.string.flatMap(GGBarkConfig.normalizeServerUrl) else {
                return nil
            }
            return (serverString, candidateKey)
        }
        guard GGBarkConfig.isValidDeviceKey(trimmed) else {
            return nil
        }
        return (fallbackServerUrl, trimmed)
    }

    public static func generateAsciiKey(length: Int) -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz0123456789")
        var bytes = [UInt8](repeating: 0, count: length)
        #if canImport(Security)
        let status = SecRandomCopyBytes(kSecRandomDefault, length, &bytes)
        if status != errSecSuccess {
            for index in 0 ..< length {
                bytes[index] = UInt8.random(in: 0 ... 255)
            }
        }
        #else
        for index in 0 ..< length {
            bytes[index] = UInt8.random(in: 0 ... 255)
        }
        #endif
        return String(bytes.map { alphabet[Int($0) % alphabet.count] })
    }

    /// Produces a JSON config compatible with `/opt/thisguy-push/bridge.py`.
    public func bridgeConfigJson(accountPeerId: Int64, accountLabel: String) -> String? {
        guard let server = GGBarkConfig.normalizeServerUrl(self.serverUrl),
              GGBarkConfig.isValidDeviceKey(self.deviceKey) else {
            return nil
        }
        var object: [String: Any] = [
            "server_url": server,
            "device_key": self.deviceKey,
            "accounts": [
                String(accountPeerId): accountLabel
            ]
        ]
        if self.encryptionEnabled && GGBarkConfig.isValidEncryptionKey(self.encryptionKey) {
            object["encryption_key"] = self.encryptionKey
        }
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    /// Builds the HTTP JSON body for Bark `/push`, optionally encrypting with AES-256-GCM matching `bridge.py`.
    public func makePushRequestBody(title: String, body: String, group: String, url: String, ivOverride: String? = nil) throws -> Data {
        guard GGBarkConfig.isValidDeviceKey(self.deviceKey) else {
            throw GGBarkError.invalidDeviceKey
        }
        var inner: [String: Any] = [
            "title": title,
            "body": body,
            "group": group,
            "url": url
        ]
        if !self.encryptionEnabled {
            inner["device_key"] = self.deviceKey
            return try JSONSerialization.data(withJSONObject: inner, options: [])
        }
        #if canImport(CryptoKit)
        guard GGBarkConfig.isValidEncryptionKey(self.encryptionKey) else {
            throw GGBarkError.invalidEncryptionKey
        }
        let iv = ivOverride ?? GGBarkConfig.generateAsciiKey(length: 12)
        guard iv.utf8.count == 12 else {
            throw GGBarkError.invalidEncryptionKey
        }
        let plaintext = try JSONSerialization.data(withJSONObject: inner, options: [])
        let key = SymmetricKey(data: Data(self.encryptionKey.utf8))
        let nonce = try AES.GCM.Nonce(data: Data(iv.utf8))
        let sealed = try AES.GCM.seal(plaintext, using: key, nonce: nonce)
        var combined = Data(capacity: sealed.ciphertext.count + sealed.tag.count)
        combined.append(sealed.ciphertext)
        combined.append(sealed.tag)
        let envelope: [String: Any] = [
            "device_key": self.deviceKey,
            "ciphertext": combined.base64EncodedString(),
            "iv": iv
        ]
        return try JSONSerialization.data(withJSONObject: envelope, options: [])
        #else
        throw GGBarkError.encryptionUnavailable
        #endif
    }
}

public enum GGBarkError: Error, Equatable {
    case invalidServerUrl
    case invalidDeviceKey
    case invalidEncryptionKey
    case encryptionUnavailable
    case storageFailed
}

public final class GGBarkStore {
    public static let shared = GGBarkStore()

    private let lock = NSLock()
    private let fileUrl: URL?
    private var cached: GGBarkConfig

    public init(directory: URL? = nil) {
        if let directory {
            self.fileUrl = directory.appendingPathComponent(GGBarkConfig.fileName)
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            self.fileUrl = support?.appendingPathComponent(GGBarkConfig.fileName)
        }
        self.cached = GGBarkStore.loadFromDisk(url: self.fileUrl) ?? GGBarkConfig()
    }

    public func current() -> GGBarkConfig {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.cached
    }

    public var isRoutingEnabled: Bool {
        return self.current().routingEnabled
    }

    public func save(_ config: GGBarkConfig) throws {
        guard let normalizedServer = GGBarkConfig.normalizeServerUrl(config.serverUrl) else {
            throw GGBarkError.invalidServerUrl
        }
        let trimmedKey = config.deviceKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedKey.isEmpty && !GGBarkConfig.isValidDeviceKey(trimmedKey) {
            throw GGBarkError.invalidDeviceKey
        }
        if config.encryptionEnabled && !GGBarkConfig.isValidEncryptionKey(config.encryptionKey) {
            throw GGBarkError.invalidEncryptionKey
        }
        var sanitized = config
        sanitized.version = 1
        sanitized.serverUrl = normalizedServer
        sanitized.deviceKey = trimmedKey
        guard var fileUrl = self.fileUrl else {
            throw GGBarkError.storageFailed
        }
        let parent = fileUrl.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(sanitized)
        var options: Data.WritingOptions = [.atomic]
        #if os(iOS)
        options.insert(.completeFileProtectionUntilFirstUserAuthentication)
        #endif
        try data.write(to: fileUrl, options: options)
        #if canImport(Darwin)
        _ = chmod(fileUrl.path, 0o600)
        #endif
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? fileUrl.setResourceValues(values)

        self.lock.lock()
        self.cached = sanitized
        self.lock.unlock()
    }

    public func clearSecrets() throws {
        var config = self.current()
        config.deviceKey = ""
        config.encryptionEnabled = false
        config.encryptionKey = ""
        try self.save(config)
    }

    public func sendTestPush(accountPeerId: Int64, title: String, body: String, completion: @escaping (Result<Void, Error>) -> Void) {
        let config = self.current()
        guard let endpoint = config.pushEndpointUrl, let url = URL(string: endpoint) else {
            completion(.failure(GGBarkError.invalidServerUrl))
            return
        }
        let deepLink = "thisguy://open?acc=\(accountPeerId)&peer=\(accountPeerId)&kind=user&msg=1"
        let payload: Data
        do {
            payload = try config.makePushRequestBody(title: title, body: body, group: "ghostgram-test", url: deepLink)
        } catch {
            completion(.failure(error))
            return
        }
        var request = URLRequest(url: url, timeoutInterval: 10.0)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = payload
        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            if let error {
                DispatchQueue.main.async {
                    completion(.failure(error))
                }
                return
            }
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            var accepted = (200 ... 299).contains(statusCode)
            if accepted, let data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let code = json["code"] as? Int {
                accepted = (code == 200)
            }
            DispatchQueue.main.async {
                if accepted {
                    completion(.success(()))
                } else {
                    completion(.failure(NSError(domain: "ThisGuy.Bark", code: statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(statusCode)"])))
                }
            }
        }
        task.resume()
    }

    private static func loadFromDisk(url: URL?) -> GGBarkConfig? {
        guard let url else {
            return nil
        }
        #if canImport(Darwin)
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard fd >= 0 else {
            return nil
        }
        defer { _ = close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0,
              (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              info.st_nlink == 1,
              info.st_size > 0,
              info.st_size <= 8192 else {
            return nil
        }
        var data = Data(count: Int(info.st_size))
        let ok = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let base = buffer.baseAddress else { return false }
            var offset = 0
            while offset < Int(info.st_size) {
                let count = read(fd, base.advanced(by: offset), Int(info.st_size) - offset)
                if count <= 0 { return false }
                offset += count
            }
            return true
        }
        guard ok else { return nil }
        #else
        guard let data = try? Data(contentsOf: url), data.count <= 8192 else {
            return nil
        }
        #endif
        guard let decoded = try? JSONDecoder().decode(GGBarkConfig.self, from: data), decoded.version == 1 else {
            return nil
        }
        return decoded
    }
}
