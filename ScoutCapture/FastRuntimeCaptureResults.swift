import Foundation

/// Outcomes returned across the replaceable shutter persistence boundary.
struct FastRuntimeCaptureTimings: Equatable {
    let storageMilliseconds: Double
    let fileWriteMilliseconds: Double
    let metadataMilliseconds: Double
    let totalMilliseconds: Double
}

struct FastRuntimeCaptureSaveResult: Equatable {
    let success: Bool
    let shot: FastRuntimeShotRecord?
    let storageRoot: URL?
    let errorMessage: String?
    let timings: FastRuntimeCaptureTimings
}

struct FastRuntimeProjectionTimings {
    let guidedMilliseconds: Double
    let flaggedMilliseconds: Double
    let sessionMetadataMilliseconds: Double
}
