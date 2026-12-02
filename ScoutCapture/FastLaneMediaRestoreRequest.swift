import Foundation

/// One media request shared by the camera service and AppState hydration workflow.
struct FastLaneMediaRestoreRequest: Hashable {
    let propertyID: UUID
    let sessionID: UUID
    let shotID: UUID
    let relativePathOverride: String?
}

