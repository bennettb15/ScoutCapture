import Foundation

extension AppState: CaptureActorIdentityProviding {
    var captureActorIdentity: CaptureActorIdentity {
        CaptureActorIdentity(
            userID: authenticatedSupabaseUser?.id,
            email: authenticatedSupabaseUser?.email
        )
    }
}
