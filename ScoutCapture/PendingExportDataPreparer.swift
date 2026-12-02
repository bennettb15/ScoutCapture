import Foundation

struct SessionExportOriginalFile {
    let filename: String
    let sourceURL: URL
}

struct PreparedSessionExportArtifacts {
    let metadata: SessionMetadata
    let sessionData: Data
    let validationData: Data
    let originalFiles: [SessionExportOriginalFile]
    let prewritePassed: Bool
    let postwritePassed: Bool
}

/// Supplies the local data needed by the manual pending-session ZIP builder.
protocol PendingExportDataPreparing {
    func validatedSessionExportArtifacts(for session: Session) throws -> PreparedSessionExportArtifacts
    func exportPropertyFolderName(propertyID: UUID) throws -> String
    func loadSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata
    func exportCSVFiles(for metadata: SessionMetadata) -> [(filename: String, data: Data)]
}

struct LocalPendingExportDataPreparer: PendingExportDataPreparing {
    let store: LocalStore

    func validatedSessionExportArtifacts(for session: Session) throws -> PreparedSessionExportArtifacts {
        try store.validatedSessionExportArtifacts(for: session)
    }

    func exportPropertyFolderName(propertyID: UUID) throws -> String {
        try store.exportPropertyFolderName(propertyID: propertyID)
    }

    func loadSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        try store.loadSessionMetadata(propertyID: propertyID, sessionID: sessionID)
    }

    func exportCSVFiles(for metadata: SessionMetadata) -> [(filename: String, data: Data)] {
        store.exportCSVFiles(for: metadata)
    }
}
