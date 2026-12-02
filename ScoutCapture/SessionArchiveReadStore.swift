import Foundation

struct SessionArchiveSummaryRecord: Identifiable {
    let id: String
    let propertyID: UUID
    let sessionID: UUID
    let snapshotName: String
    let createdAt: Date
    let trigger: String
    let clientNameAtCapture: String?
    let orgNameAtCapture: String?
    let propertyNameAtCapture: String?
    let propertyAddressAtCapture: String?
    let isSealedCheckpoint: Bool
    let isDeliveredCheckpoint: Bool
    let fileCount: Int
    let totalBytes: Int64
}

struct MissingOriginalArchiveProvenanceRecord {
    let snapshotExists: Bool
    let snapshotCount: Int
    let latestSnapshotDate: Date?
    let payloadOriginalsCandidateHit: Bool
}

struct SessionArchivePackageAvailabilityRecord {
    let available: Bool
    let pathExists: Bool
    let checksumVerified: Bool
    let archivePath: String?
    let originatingDeviceID: String?
    let reason: String
}

/// Read boundary for archive history, provenance, and package availability.
protocol SessionArchiveReading {
    func fetchSessionArchiveSummaries() throws -> [SessionArchiveSummaryRecord]
    func sessionArchivePackageAvailability(
        propertyID: UUID,
        sessionID: UUID,
        requireDelivered: Bool,
        expectedDeviceID: String?
    ) throws -> SessionArchivePackageAvailabilityRecord
    func missingOriginalArchiveProvenance(
        propertyID: UUID,
        sessionID: UUID,
        originalFilename: String?,
        originalRelativePath: String?
    ) -> MissingOriginalArchiveProvenanceRecord
}

struct LocalSessionArchiveReader: SessionArchiveReading {
    let store: LocalStore

    func fetchSessionArchiveSummaries() throws -> [SessionArchiveSummaryRecord] {
        try store.fetchSessionArchiveSummaries()
    }

    func sessionArchivePackageAvailability(
        propertyID: UUID,
        sessionID: UUID,
        requireDelivered: Bool,
        expectedDeviceID: String?
    ) throws -> SessionArchivePackageAvailabilityRecord {
        try store.sessionArchivePackageAvailability(
            propertyID: propertyID,
            sessionID: sessionID,
            requireDelivered: requireDelivered,
            expectedDeviceID: expectedDeviceID
        )
    }

    func missingOriginalArchiveProvenance(
        propertyID: UUID,
        sessionID: UUID,
        originalFilename: String?,
        originalRelativePath: String?
    ) -> MissingOriginalArchiveProvenanceRecord {
        store.missingOriginalArchiveProvenance(
            propertyID: propertyID,
            sessionID: sessionID,
            originalFilename: originalFilename,
            originalRelativePath: originalRelativePath
        )
    }
}
