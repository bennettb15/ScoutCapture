import Foundation

enum CaptureContextLabel {
    static func shortElevation(_ value: String?) -> String {
        let raw = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = raw.lowercased()
        if lower.contains("north") { return "N" }
        if lower.contains("south") { return "S" }
        if lower.contains("east") { return "E" }
        if lower.contains("west") { return "W" }
        return raw
    }

    static func concise(building: String?, elevation: String?, detailType: String?) -> String {
        let buildingPart = (building ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let elevationPart = shortElevation(elevation)
        let detailPart = (detailType ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return [buildingPart, elevationPart, detailPart]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
