import Foundation

/// Compact Session View status values, independent of the backend coordinator.
enum PropertyCloudGlyphState: String, Equatable {
    case current
    case uploading
    case uploadingElsewhere
    case warning
}

enum PropertyStatusChipState: String, Equatable {
    case pendingExport = "pending_export"
    case uploading
}
