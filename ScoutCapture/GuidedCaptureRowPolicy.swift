import Foundation

struct GuidedCaptureRowResult {
    let rows: [GuidedShot]
    let isRetake: Bool
}

enum GuidedCaptureRowPolicy {
    static func apply(
        to source: [GuidedShot],
        guidedShotID: UUID,
        shot: Shot,
        referenceImagePath: String?,
        expectedRetakeShotID: UUID?,
        capturedInCurrentSession: (Shot?) -> Bool
    ) -> GuidedCaptureRowResult? {
        var rows = source
        guard let index = rows.firstIndex(where: { $0.id == guidedShotID }) else { return nil }
        let isRetake = expectedRetakeShotID != nil
        if isRetake {
            guard rows[index].shot?.id == expectedRetakeShotID else { return nil }
        } else if capturedInCurrentSession(rows[index].shot) {
            return nil
        }

        rows[index].shot = shot
        rows[index].isCompleted = true
        let existingReferencePath = rows[index].referenceImagePath?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let existingReferenceID = rows[index].referenceImageLocalIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if existingReferencePath.isEmpty && existingReferenceID.isEmpty {
            let fallbackReference = (referenceImagePath ?? shot.imageLocalIdentifier)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !fallbackReference.isEmpty {
                rows[index].referenceImageLocalIdentifier = fallbackReference
                rows[index].referenceImagePath = fallbackReference
            }
        }
        rows[index].skipReason = nil
        rows[index].skipReasonNote = nil
        rows[index].skipSessionID = nil
        if rows[index].angleIndex == nil || rows[index].angleIndex == 0 {
            rows[index].angleIndex = 1
        }
        return GuidedCaptureRowResult(rows: rows, isRetake: isRetake)
    }
}
