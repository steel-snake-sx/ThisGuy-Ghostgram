import Foundation

@main
struct GeoAndDeviceSpoofTests {
    static func main() {
        // Coordinate parsing (accepts comma or dot, enforces bounds)
        precondition(abs((parseCoord("55,7558", min: -90, max: 90) ?? 0) - 55.7558) < 0.00001)
        precondition(abs((parseCoord("-0.1278", min: -180, max: 180) ?? 0) - (-0.1278)) < 0.00001)
        precondition(parseCoord("91.0", min: -90, max: 90) == nil)
        precondition(parseCoord("-181", min: -180, max: 180) == nil)
        precondition(parseCoord("nan", min: -90, max: 90) == nil)

        // Device spoof sanitization
        precondition(sanitize("  MacBook Pro\n\tM4  ", limit: 64) == "MacBook ProM4")
        precondition(sanitize(String(repeating: "A", count: 80), limit: 64).count == 64)

        // Walk mode loop stays bounded around anchor
        let baseLat = 55.7558
        let baseLon = 37.6173
        for t in stride(from: 0.0, through: 300.0, by: 10.0) {
            let radiusMeters = 35.0
            let angle = (t * (1.25 / radiusMeters)).truncatingRemainder(dividingBy: 2.0 * .pi)
            let lat = baseLat + (radiusMeters * cos(angle)) / 111_320.0
            let lon = baseLon + (radiusMeters * sin(angle)) / (111_320.0 * cos(baseLat * .pi / 180.0))
            precondition(abs(lat - baseLat) < 0.001)
            precondition(abs(lon - baseLon) < 0.001)
        }

        // Local Premium restore MUST preserve authentic server Premium = true
        precondition(restoredIsPremium(serverSnapshotIsPremium: true) == true)
        precondition(restoredIsPremium(serverSnapshotIsPremium: false) == false)

        print("GeoAndDeviceSpoofTests passed")
    }

    static func parseCoord(_ raw: String, min: Double, max: Double) -> Double? {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, value >= min, value <= max else { return nil }
        return value
    }

    static func sanitize(_ raw: String, limit: Int) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let printable = trimmed.unicodeScalars.filter { $0.value >= 32 && $0.value <= 126 }
        return String(String(String.UnicodeScalarView(printable)).prefix(limit))
    }

    static func restoredIsPremium(serverSnapshotIsPremium: Bool) -> Bool {
        return serverSnapshotIsPremium
    }
}
