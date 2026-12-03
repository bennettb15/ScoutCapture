import Foundation

/// Maps an existing local draft photo into the fast-camera resume record.
protocol FastRuntimeRecoveredShotRecordMapping {
    func record(
        shot: ShotMetadata,
        session: Session,
        metadata: SessionMetadata,
        property: Property,
        organizationID: UUID,
        destination: URL
    ) -> FastRuntimeShotRecord
}

struct FastRuntimeRecoveredShotRecordMapper: FastRuntimeRecoveredShotRecordMapping {
    func record(
        shot: ShotMetadata,
        session: Session,
        metadata: SessionMetadata,
        property: Property,
        organizationID: UUID,
        destination: URL
    ) -> FastRuntimeShotRecord {
        let mode = shot.elevation.caseInsensitiveCompare("Interior") == .orderedSame
            ? "Interior" : "Exterior"
        let captureMetadata = FastRuntimeCaptureMetadata(
            captureProfile: metadata.captureProfile,
            locationMode: mode,
            building: shot.building,
            elevation: shot.elevation,
            detailType: shot.detailType,
            trade: shot.trade,
            detailNote: shot.noteText,
            priority: shot.priority,
            angleIndex: shot.angleIndex,
            shotKey: shot.shotKey,
            isGuided: shot.isGuided,
            isFlagged: shot.isFlagged,
            issueID: shot.issueID,
            issueStatus: shot.issueStatus,
            captureIntentSource: shot.isGuided ? "guided" : (shot.isFlagged ? "flagged" : "free"),
            propertyName: property.name,
            propertyAddress: property.address,
            latitude: shot.latitude,
            longitude: shot.longitude,
            accuracyMeters: shot.accuracyMeters,
            captureMode: shot.captureMode,
            lens: shot.lens,
            appVersion: metadata.appVersion,
            osVersion: metadata.osVersion,
            deviceModel: metadata.deviceModel
        )
        return FastRuntimeShotRecord(
            id: shot.shotID,
            sessionID: session.id,
            propertyID: property.id,
            orgID: organizationID,
            sessionType: session.sessionType,
            capturedAt: shot.createdAt,
            localFilePath: destination.path,
            originalRelativePath: "Originals/\(shot.originalFilename)",
            captureKind: shot.captureKind ?? "captured",
            firstCaptureKind: shot.firstCaptureKind ?? "captured",
            captureLocationMode: mode,
            metadataContext: captureMetadata
        )
    }
}
