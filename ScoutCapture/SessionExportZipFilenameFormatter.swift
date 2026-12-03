import Foundation

enum SessionExportZipFilenameStyle {
    case cameraAndGallery
    case pendingExport
}

protocol SessionExportZipFilenameFormatting {
    func filename(propertyName: String, propertyID: UUID?, sessionID: UUID?, style: SessionExportZipFilenameStyle) -> String
}

struct DefaultSessionExportZipFilenameFormatter: SessionExportZipFilenameFormatting {
    func filename(propertyName: String, propertyID: UUID?, sessionID: UUID?, style: SessionExportZipFilenameStyle) -> String {
        let trimmed = propertyName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = trimmed
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
        let formatted = style == .pendingExport
            ? cleaned.replacingOccurrences(of: "  ", with: " ")
            : cleaned
        let safeName = formatted.isEmpty ? "ScoutCapture-Export" : formatted
        let propertyPrefix = String((propertyID?.uuidString ?? "unknown").prefix(8))
        let sessionPrefix = String((sessionID?.uuidString ?? UUID().uuidString).prefix(8))
        return "\(safeName)_\(propertyPrefix)_\(sessionPrefix).zip"
    }
}
