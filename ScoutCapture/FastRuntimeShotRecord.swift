import Foundation

/// Durable photo record shared by capture, gallery, and media adapters.
struct FastRuntimeShotRecord: Codable, Equatable, Identifiable {
    let id: UUID
    let sessionID: UUID
    let propertyID: UUID
    let orgID: UUID?
    let sessionType: SessionType
    let capturedAt: Date
    let localFilePath: String
    let originalRelativePath: String
    let captureKind: String
    let firstCaptureKind: String
    var captureLocationMode: String?
    var metadataContext: FastRuntimeCaptureMetadata?
}

