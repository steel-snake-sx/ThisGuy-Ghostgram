import Foundation
import CoreLocation
import DeviceLocationManager
import SwiftSignalKit
import GGCore

public struct GGGeoSpoofPreset: Equatable {
    public let id: String
    public let latitude: Double
    public let longitude: Double

    public init(id: String, latitude: Double, longitude: Double) {
        self.id = id
        self.latitude = latitude
        self.longitude = longitude
    }
}

public enum GGGeoSpoof {
    public static let customPresetId = "custom"

    public static let presets: [GGGeoSpoofPreset] = [
        GGGeoSpoofPreset(id: "moscow", latitude: 55.7558, longitude: 37.6173),
        GGGeoSpoofPreset(id: "spb", latitude: 59.9343, longitude: 30.3351),
        GGGeoSpoofPreset(id: "dubai", latitude: 25.2048, longitude: 55.2708),
        GGGeoSpoofPreset(id: "london", latitude: 51.5074, longitude: -0.1278),
        GGGeoSpoofPreset(id: "newYork", latitude: 40.7128, longitude: -74.0060),
        GGGeoSpoofPreset(id: "tokyo", latitude: 35.6762, longitude: 139.6503),
        GGGeoSpoofPreset(id: "paris", latitude: 48.8566, longitude: 2.3522),
        GGGeoSpoofPreset(id: "berlin", latitude: 52.5200, longitude: 13.4050),
        GGGeoSpoofPreset(id: "istanbul", latitude: 41.0082, longitude: 28.9784),
        GGGeoSpoofPreset(id: "almaty", latitude: 43.2389, longitude: 76.8897)
    ]

    private static var settingsDisposable: Disposable?

    public static func presetTitle(_ id: String) -> String {
        switch id {
        case "moscow": return GGStrings.NetworkSpoof.Geo.cityMoscow
        case "spb": return GGStrings.NetworkSpoof.Geo.citySpb
        case "dubai": return GGStrings.NetworkSpoof.Geo.cityDubai
        case "london": return GGStrings.NetworkSpoof.Geo.cityLondon
        case "newYork": return GGStrings.NetworkSpoof.Geo.cityNewYork
        case "tokyo": return GGStrings.NetworkSpoof.Geo.cityTokyo
        case "paris": return GGStrings.NetworkSpoof.Geo.cityParis
        case "berlin": return GGStrings.NetworkSpoof.Geo.cityBerlin
        case "istanbul": return GGStrings.NetworkSpoof.Geo.cityIstanbul
        case "almaty": return GGStrings.NetworkSpoof.Geo.cityAlmaty
        default: return GGStrings.NetworkSpoof.Geo.customPreset
        }
    }

    public static func parseCoordinate(_ raw: String, min: Double, max: Double) -> Double? {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, value >= min, value <= max else {
            return nil
        }
        return value
    }

    public static func formatCoordinate(_ value: Double) -> String {
        return String(format: "%.5f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    public static func currentLabel() -> String {
        guard GGNetworkSpoofSettings.geoSpoofEnabled.value else {
            return GGStrings.NetworkSpoof.Menu.off
        }
        let preset = GGNetworkSpoofSettings.geoSpoofPreset.value
        if preset != GGGeoSpoof.customPresetId {
            return GGGeoSpoof.presetTitle(preset)
        }
        return "\(GGGeoSpoof.formatCoordinate(GGNetworkSpoofSettings.geoSpoofLatitude.value)), \(GGGeoSpoof.formatCoordinate(GGNetworkSpoofSettings.geoSpoofLongitude.value))"
    }

    static func register() {
        DeviceLocationManager.spoofProvider = {
            guard GGNetworkSpoofSettings.geoSpoofEnabled.value else {
                return nil
            }
            let lat = max(-90.0, min(90.0, GGNetworkSpoofSettings.geoSpoofLatitude.value))
            let lon = max(-180.0, min(180.0, GGNetworkSpoofSettings.geoSpoofLongitude.value))
            return DeviceLocationSpoofState(
                coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                horizontalAccuracy: 6.5,
                walkMode: GGNetworkSpoofSettings.geoSpoofWalkMode.value,
                spoofWithoutPermission: GGNetworkSpoofSettings.geoSpoofWithoutPermission.value
            )
        }
        GGGeoSpoof.settingsDisposable = combineLatest(
            GGNetworkSpoofSettings.geoSpoofEnabled.signal,
            GGNetworkSpoofSettings.geoSpoofLatitude.signal,
            GGNetworkSpoofSettings.geoSpoofLongitude.signal,
            GGNetworkSpoofSettings.geoSpoofWalkMode.signal,
            GGNetworkSpoofSettings.geoSpoofWithoutPermission.signal
        ).start(next: { _, _, _, _, _ in
            DeviceLocationManager.notifySpoofStateUpdated()
        })
    }
}
