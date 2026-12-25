import Foundation
import GGCore

// Settings of «Приватность › Подмены»: the number and the profile substitutions, both per account
// and on this device only. Toggles default to off.

public enum GGNetworkSpoofSettings {
    // MARK: Phone number (this device only)
    public static let fakePhoneEnabled = GGAccountSetting<Bool>("networkSpoof.fakePhoneEnabled", default: false)
    /// Digits only, up to 15.
    public static let fakePhone = GGAccountSetting<String>("networkSpoof.fakePhone", default: "")

    // MARK: Profile substitution (this device only)
    public static let profileRedirectEnabled = GGAccountSetting<Bool>("networkSpoof.profileRedirectEnabled", default: false)
    /// Source peer (`GGPeerKey.stringValue`) → the peer whose profile opens instead.
    public static let profileRedirects = GGAccountSetting<[String: GGPeerKey]>("networkSpoof.profileRedirects", default: [:])

    // MARK: Device spoofing (initConnection; applies on next launch)
    public static let deviceSpoofEnabled = GGAccountSetting<Bool>("networkSpoof.device.enabled", default: false, flags: [.requiresRestart])
    public static let deviceSpoofPreset = GGAccountSetting<String>("networkSpoof.device.preset", default: "iphone16promax", flags: [.requiresRestart])
    public static let deviceSpoofCustomModel = GGAccountSetting<String>("networkSpoof.device.customModel", default: "", flags: [.requiresRestart])
    public static let deviceSpoofCustomSystemVersion = GGAccountSetting<String>("networkSpoof.device.customSystemVersion", default: "", flags: [.requiresRestart])
    public static let deviceSpoofCustomAppVersion = GGAccountSetting<String>("networkSpoof.device.customAppVersion", default: "", flags: [.requiresRestart])

    // MARK: Geolocation spoofing (global; DeviceLocationManager is shared)
    public static let geoSpoofEnabled = GGSetting<Bool>("networkSpoof.geo.enabled", default: false)
    public static let geoSpoofLatitude = GGSetting<Double>("networkSpoof.geo.latitude", default: 55.7558)
    public static let geoSpoofLongitude = GGSetting<Double>("networkSpoof.geo.longitude", default: 37.6173)
    public static let geoSpoofPreset = GGSetting<String>("networkSpoof.geo.preset", default: "moscow")
    public static let geoSpoofWalkMode = GGSetting<Bool>("networkSpoof.geo.walkMode", default: false)
    public static let geoSpoofWithoutPermission = GGSetting<Bool>("networkSpoof.geo.withoutPermission", default: true)

    static func declare() {
        let _ = GGNetworkSpoofSettings.fakePhoneEnabled
        let _ = GGNetworkSpoofSettings.fakePhone
        let _ = GGNetworkSpoofSettings.profileRedirectEnabled
        let _ = GGNetworkSpoofSettings.profileRedirects
        let _ = GGNetworkSpoofSettings.deviceSpoofEnabled
        let _ = GGNetworkSpoofSettings.deviceSpoofPreset
        let _ = GGNetworkSpoofSettings.deviceSpoofCustomModel
        let _ = GGNetworkSpoofSettings.deviceSpoofCustomSystemVersion
        let _ = GGNetworkSpoofSettings.deviceSpoofCustomAppVersion
        let _ = GGNetworkSpoofSettings.geoSpoofEnabled
        let _ = GGNetworkSpoofSettings.geoSpoofLatitude
        let _ = GGNetworkSpoofSettings.geoSpoofLongitude
        let _ = GGNetworkSpoofSettings.geoSpoofPreset
        let _ = GGNetworkSpoofSettings.geoSpoofWalkMode
        let _ = GGNetworkSpoofSettings.geoSpoofWithoutPermission
    }
}
