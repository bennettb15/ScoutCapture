import Foundation

struct OriginalPhotoPathCandidates {
    func relativePaths(for shot: ShotMetadata) -> [String] {
        let existing = shot.originalRelativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !existing.isEmpty {
            return [existing]
        }
        let originalFilename = shot.originalFilename.trimmingCharacters(in: .whitespacesAndNewlines)
        if originalFilename.isEmpty {
            return [
                "Originals/\(OriginalPhotoFormat.defaultFilename(for: shot.shotID))",
                "Originals/\(OriginalPhotoFormat.legacyHEICFilename(for: shot.shotID))"
            ]
        }
        return ["Originals/\(originalFilename)"]
    }
}
