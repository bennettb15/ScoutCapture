import Foundation

/// Optional recovery request when a camera-panel thumbnail file is not yet local.
protocol CameraThumbnailAvailabilityRequesting: Sendable {
    func requestAvailability(for path: String)
}

/// Retained only for the older local-draft camera path until its migration is verified.
struct LegacyUbiquitousThumbnailAvailabilityRequester: CameraThumbnailAvailabilityRequesting {
    func requestAvailability(for path: String) {
        ReportAssetPathResolver.requestUbiquitousDownloadIfNeeded(path: path)
    }
}

/// The fast camera receives media through its own cloud-backed reader.
struct NoopCameraThumbnailAvailabilityRequester: CameraThumbnailAvailabilityRequesting {
    func requestAvailability(for path: String) {}
}
