import Foundation

/// Saved draft index entry used to reopen fast capture after a restart.
struct FastRuntimeSavedDraftSummary: Codable, Equatable, Identifiable {
    var id: UUID { sessionID }

    let propertyID: UUID
    let sessionID: UUID
    let orgID: UUID?
    let sessionType: SessionType
    var fullDocumentationMode: FullDocumentationMode? = nil
    let ownerUserID: UUID?
    let ownerEmail: String?
    let ownerDeviceID: String?
    let createdAt: Date
    let updatedAt: Date
    let photoCount: Int
    let lastLocationMode: String?
    let lastMetadataContext: FastRuntimeCaptureMetadata?
    let draftRootPath: String
    let metadataPath: String
}
