import Foundation

struct CaptureActorIdentity: Equatable {
    let userID: UUID?
    let email: String?
}

/// Supplies the current actor to capture and photo-lifecycle UI without exposing authentication storage.
protocol CaptureActorIdentityProviding {
    var captureActorIdentity: CaptureActorIdentity { get }
}
