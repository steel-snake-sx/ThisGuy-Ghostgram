import Foundation
import TelegramCore
import GGCore
import GGHooks

public struct GGDeviceSpoofPreset: Equatable {
    public let id: String
    public let model: String
    public let systemVersion: String

    public init(id: String, model: String, systemVersion: String) {
        self.id = id
        self.model = model
        self.systemVersion = systemVersion
    }
}

public struct GGDeviceSpoofResolved: Equatable {
    public let deviceModel: String
    public let systemVersion: String
    public let appVersion: String?

    public init(deviceModel: String, systemVersion: String, appVersion: String? = nil) {
        self.deviceModel = deviceModel
        self.systemVersion = systemVersion
        self.appVersion = appVersion
    }
}

public enum GGDeviceSpoof {
    public static let customPresetId = "custom"

    public static let presets: [GGDeviceSpoofPreset] = [
        GGDeviceSpoofPreset(id: "iphone16promax", model: "iPhone 16 Pro Max", systemVersion: "iOS 18.4"),
        GGDeviceSpoofPreset(id: "iphone15pro", model: "iPhone 15 Pro", systemVersion: "iOS 18.2"),
        GGDeviceSpoofPreset(id: "iphone13mini", model: "iPhone 13 mini", systemVersion: "iOS 17.7"),
        GGDeviceSpoofPreset(id: "ipadprom4", model: "iPad Pro 13-inch (M4)", systemVersion: "iPadOS 18.4"),
        GGDeviceSpoofPreset(id: "macbookpro", model: "MacBook Pro (M3 Max)", systemVersion: "macOS 15.3"),
        GGDeviceSpoofPreset(id: "windows11", model: "PC 64bit", systemVersion: "Windows 11"),
        GGDeviceSpoofPreset(id: "linux", model: "Workstation", systemVersion: "Linux 6.12 x86_64"),
        GGDeviceSpoofPreset(id: "samsung_s25", model: "Samsung SM-S938B", systemVersion: "SDK 35"),
        GGDeviceSpoofPreset(id: "pixel9pro", model: "Google Pixel 9 Pro", systemVersion: "SDK 35")
    ]

    public static func sanitize(_ raw: String, limit: Int) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let printable = trimmed.unicodeScalars.filter { $0.value >= 32 && $0.value <= 126 }
        return String(String(String.UnicodeScalarView(printable)).prefix(limit))
    }

    public static func resolve(
        enabled: Bool,
        presetId: String,
        customModel: String,
        customSystemVersion: String,
        customAppVersion: String
    ) -> GGDeviceSpoofResolved? {
        guard enabled else {
            return nil
        }
        let appVersion = GGDeviceSpoof.sanitize(customAppVersion, limit: 32)
        if presetId == GGDeviceSpoof.customPresetId {
            let model = GGDeviceSpoof.sanitize(customModel, limit: 64)
            guard !model.isEmpty else {
                return nil
            }
            let systemVersion = GGDeviceSpoof.sanitize(customSystemVersion, limit: 32)
            return GGDeviceSpoofResolved(
                deviceModel: model,
                systemVersion: systemVersion.isEmpty ? "iOS 18.4" : systemVersion,
                appVersion: appVersion.isEmpty ? nil : appVersion
            )
        }
        guard let preset = GGDeviceSpoof.presets.first(where: { $0.id == presetId }) else {
            return nil
        }
        return GGDeviceSpoofResolved(
            deviceModel: preset.model,
            systemVersion: preset.systemVersion,
            appVersion: appVersion.isEmpty ? nil : appVersion
        )
    }

    public static func currentLabel(for account: GGAccountID) -> String {
        guard GGNetworkSpoofSettings.deviceSpoofEnabled.value(for: account) else {
            return GGStrings.NetworkSpoof.Menu.off
        }
        let presetId = GGNetworkSpoofSettings.deviceSpoofPreset.value(for: account)
        if let resolved = GGDeviceSpoof.resolve(
            enabled: true,
            presetId: presetId,
            customModel: GGNetworkSpoofSettings.deviceSpoofCustomModel.value(for: account),
            customSystemVersion: GGNetworkSpoofSettings.deviceSpoofCustomSystemVersion.value(for: account),
            customAppVersion: GGNetworkSpoofSettings.deviceSpoofCustomAppVersion.value(for: account)
        ) {
            return resolved.deviceModel
        }
        return GGStrings.NetworkSpoof.Menu.on
    }

    static func register() {
        GGNetworkHooks.initConnection.register({ parameters, context in
            let account = context.accountId.gg
            guard let resolved = GGDeviceSpoof.resolve(
                enabled: GGNetworkSpoofSettings.deviceSpoofEnabled.value(for: account),
                presetId: GGNetworkSpoofSettings.deviceSpoofPreset.value(for: account),
                customModel: GGNetworkSpoofSettings.deviceSpoofCustomModel.value(for: account),
                customSystemVersion: GGNetworkSpoofSettings.deviceSpoofCustomSystemVersion.value(for: account),
                customAppVersion: GGNetworkSpoofSettings.deviceSpoofCustomAppVersion.value(for: account)
            ) else {
                return
            }
            parameters.deviceModel = resolved.deviceModel
            parameters.systemVersion = resolved.systemVersion
            if let appVersion = resolved.appVersion {
                parameters.appVersion = appVersion
            }
        }, order: 0)
    }
}
