import Foundation

/// Storage boundary for creating, restoring, and removing local session archives.
protocol SessionArchiveSnapshotStoring {
    func archiveExists(atPath archivePath: String) -> Bool
    func createSessionArchiveSnapshot(session: Session, trigger: String, deviceID: String?) throws -> URL?
    func deleteSessionArchiveSnapshot(propertyID: UUID, sessionID: UUID, snapshotName: String) throws
    func restoreSessionArchiveSnapshot(propertyID: UUID, sessionID: UUID, snapshotName: String) throws -> Session
    func removeSessionArchiveSnapshot(atPath archivePath: String) -> Bool
}

struct LocalSessionArchiveSnapshotStore: SessionArchiveSnapshotStoring {
    let store: LocalStore

    func archiveExists(atPath archivePath: String) -> Bool {
        FileManager.default.fileExists(atPath: archivePath)
    }

    func createSessionArchiveSnapshot(session: Session, trigger: String, deviceID: String?) throws -> URL? {
        try store.createSessionArchiveSnapshot(session: session, trigger: trigger, deviceID: deviceID)
    }

    func deleteSessionArchiveSnapshot(propertyID: UUID, sessionID: UUID, snapshotName: String) throws {
        try store.deleteSessionArchiveSnapshot(propertyID: propertyID, sessionID: sessionID, snapshotName: snapshotName)
    }

    func restoreSessionArchiveSnapshot(propertyID: UUID, sessionID: UUID, snapshotName: String) throws -> Session {
        try store.restoreSessionArchiveSnapshot(propertyID: propertyID, sessionID: sessionID, snapshotName: snapshotName)
    }

    func removeSessionArchiveSnapshot(atPath archivePath: String) -> Bool {
        store.removeSessionArchiveSnapshot(atPath: archivePath)
    }
}
