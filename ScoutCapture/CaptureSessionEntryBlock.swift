import Foundation

/// A property entry lock explanation shown by Session View and the camera.
struct CaptureSessionEntryBlock: Equatable {
    let ownerDescription: String
    let lockedAt: Date?
    let blockContext: String

    init(ownerDescription: String, lockedAt: Date?, blockContext: String = "unknown") {
        self.ownerDescription = ownerDescription
        self.lockedAt = lockedAt
        self.blockContext = blockContext
    }
}
