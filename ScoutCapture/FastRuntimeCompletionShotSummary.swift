import Foundation

/// Validated photo details passed from completion checks to upload preparation.
struct FastRuntimeCompletionShotSummary: Equatable, Identifiable {
    let id: UUID
    let capturedAt: Date
    let captureKind: String
    let captureLocationMode: String?
    let metadataContext: FastRuntimeCaptureMetadata?
    let originalRelativePath: String
    let resolvedLocalFilePath: String?
    let metadataLocalFilePath: String
    let fileExists: Bool
    let byteSize: Int64?
}
