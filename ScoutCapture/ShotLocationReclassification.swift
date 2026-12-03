import Foundation

enum ShotLocationReclassification {
    static func apply(
        to shot: inout ShotMetadata,
        building: String,
        elevation: String,
        detailType: String,
        angleIndex: Int,
        isGuided: Bool?,
        issueID: UUID?,
        issueStatus: String?,
        captureKind: String?,
        now: Date = Date()
    ) {
        let canonicalElevation = CanonicalElevation.normalize(elevation) ?? elevation
        let validAngle = max(1, angleIndex)
        shot.building = building
        shot.elevation = canonicalElevation
        shot.detailType = detailType
        shot.angleIndex = validAngle
        shot.shotKey = ShotMetadata.makeShotKey(
            building: building,
            elevation: canonicalElevation,
            detailType: detailType,
            angleIndex: validAngle
        )
        shot.updatedAt = now
        if let isGuided {
            shot.isGuided = isGuided
            shot.isFlagged = !isGuided
        }
        if let issueID { shot.issueID = issueID }
        if let issueStatus { shot.issueStatus = issueStatus }
        if let captureKind { shot.captureKind = captureKind }
        if shot.isFlagged,
           shot.captureKind == "retake",
           shot.firstCaptureKind?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
            shot.firstCaptureKind = "captured"
        }
    }
}
