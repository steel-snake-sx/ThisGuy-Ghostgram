import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

@main
struct BarkConfigAndCipherTests {
    static func main() throws {
        // URL normalization
        precondition(GGBarkConfig.normalizeServerUrl("https://api.day.app/") == "https://api.day.app")
        precondition(GGBarkConfig.normalizeServerUrl("http://192.168.1.4:8080///") == "http://192.168.1.4:8080")
        precondition(GGBarkConfig.normalizeServerUrl("ftp://example.com") == nil)
        precondition(GGBarkConfig.normalizeServerUrl("https://user:pass@api.day.app") == nil)

        // Device key parsing (raw key vs full pasted Bark URL)
        let parsedRaw = GGBarkConfig.parseDeviceKeyInput("AbCdEfGh123456", fallbackServerUrl: "https://api.day.app")
        precondition(parsedRaw?.serverUrl == "https://api.day.app" && parsedRaw?.deviceKey == "AbCdEfGh123456")
        let parsedUrl = GGBarkConfig.parseDeviceKeyInput("https://bark.example.com:8443/MyDeviceKey_99/Hello", fallbackServerUrl: "https://api.day.app")
        precondition(parsedUrl?.serverUrl == "https://bark.example.com:8443" && parsedUrl?.deviceKey == "MyDeviceKey_99")
        precondition(GGBarkConfig.parseDeviceKeyInput("short", fallbackServerUrl: "https://api.day.app") == nil)

        // Plaintext payload
        var config = GGBarkConfig(serverUrl: "https://api.day.app", deviceKey: "TestDeviceKey_1234", encryptionEnabled: false, encryptionKey: "")
        precondition(config.isConfigured)
        let plainBody = try config.makePushRequestBody(title: "Ghostgram", body: "Ping", group: "test", url: "thisguy://open?acc=1&peer=1&kind=user&msg=1")
        let plainObj = try JSONSerialization.jsonObject(with: plainBody) as! [String: Any]
        precondition(plainObj["device_key"] as? String == "TestDeviceKey_1234")
        precondition(plainObj["title"] as? String == "Ghostgram")

        // AES-256-GCM payload matching bridge.py (`ciphertext || tag` base64 + 12-byte ASCII iv)
        let key = GGBarkConfig.generateAsciiKey(length: 32)
        let iv = "Ab12Cd34Ef56"
        precondition(GGBarkConfig.isValidEncryptionKey(key))
        config.encryptionEnabled = true
        config.encryptionKey = key
        let encBody = try config.makePushRequestBody(title: "Secret", body: "Hello", group: "grp", url: "thisguy://open?acc=42&peer=99&kind=user&msg=7", ivOverride: iv)
        let encObj = try JSONSerialization.jsonObject(with: encBody) as! [String: Any]
        precondition(encObj["iv"] as? String == iv)
        precondition(encObj["device_key"] as? String == "TestDeviceKey_1234")
        let b64 = encObj["ciphertext"] as! String
        let combined = Data(base64Encoded: b64)!
        #if canImport(CryptoKit)
        let nonce = try AES.GCM.Nonce(data: Data(iv.utf8))
        let ct = combined.prefix(combined.count - 16)
        let tag = combined.suffix(16)
        let box = try AES.GCM.SealedBox(nonce: nonce, ciphertext: ct, tag: tag)
        let decrypted = try AES.GCM.open(box, using: SymmetricKey(data: Data(key.utf8)))
        let inner = try JSONSerialization.jsonObject(with: decrypted) as! [String: Any]
        precondition(inner["title"] as? String == "Secret")
        precondition(inner["url"] as? String == "thisguy://open?acc=42&peer=99&kind=user&msg=7")
        #endif

        // Bridge JSON export
        let bridgeJson = config.bridgeConfigJson(accountPeerId: 42, accountLabel: "Main")!
        let bridgeObj = try JSONSerialization.jsonObject(with: Data(bridgeJson.utf8)) as! [String: Any]
        precondition(bridgeObj["encryption_key"] as? String == key)
        precondition((bridgeObj["accounts"] as? [String: String])?["42"] == "Main")

        print("BarkConfigAndCipherTests passed")
    }
}
