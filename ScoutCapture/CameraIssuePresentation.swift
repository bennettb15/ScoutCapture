import SwiftUI

/// Display-only rules shared by the fast camera and older local-draft screen.
enum CameraIssuePresentation {
    static func currentReason(_ observation: Observation) -> String? {
        Observation.inferredCurrentReason(
            note: observation.currentReason ?? observation.note,
            statement: observation.statement
        )
    }

    static func historyTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M/d/yy h:mm a"
        return formatter.string(from: date)
    }

    static func priorityColor(_ priority: String) -> Color {
        switch FastRuntimeCaptureMetadata.normalizedPriority(priority) {
        case "Critical": return .red
        case "High": return .orange
        case "Medium": return .yellow
        case "Low": return .blue
        default: return .clear
        }
    }
}
