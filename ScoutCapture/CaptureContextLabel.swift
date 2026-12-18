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

struct PhotoNotesHeading {
    let context: String
    let angle: Int

    var angleLabel: String { "Angle \(angle)" }
    var title: String { "\(context) - \(angleLabel)" }

    init(guided: GuidedShot) {
        let label = CaptureContextLabel.concise(
            building: guided.building, elevation: guided.targetElevation, detailType: guided.detailType
        )
        let fallback = guided.title.trimmingCharacters(in: .whitespacesAndNewlines)
        context = label.isEmpty ? (fallback.isEmpty ? "Guided" : fallback) : label
        angle = max(1, guided.angleIndex ?? 1)
    }

    init(issue: Observation, displayAngle: Int?) {
        let label = CaptureContextLabel.concise(
            building: issue.building, elevation: issue.targetElevation, detailType: issue.detailType
        )
        context = label.isEmpty ? "Flagged Issue" : label
        angle = max(1, issue.targetAngleIndex ?? displayAngle ?? 1)
    }
}
