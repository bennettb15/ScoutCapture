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

    static let unavailableMessage = "Unable to verify property coordination. Please try again."

    func message(lockedAtFormatter _: ((Date) -> String)? = nil) -> String {
        if ownerDescription == Self.unavailableMessage {
            return Self.unavailableMessage
        }
        switch blockContext {
        case "occupied", "pending_export":
            return "Locked by: \(ownerDescription)"
        case "draft":
            return "Draft in progress by: \(ownerDescription)"
        case "verification_failed":
            return Self.unavailableMessage
        default:
            return "Locked by \(ownerDescription)."
        }
    }

}
