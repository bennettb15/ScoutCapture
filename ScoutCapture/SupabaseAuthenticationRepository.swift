import Foundation
import Supabase

struct SupabaseAuthenticationRepository: AuthenticationRepository {
    let client: SupabaseClient
    let configuration: SupabaseRuntimeConfiguration

    func stateChanges() -> AsyncStream<AuthenticationStateChange> {
        AsyncStream { continuation in
            let task = Task {
                for await (event, session) in client.auth.authStateChanges {
                    let kind: AuthenticationEventKind
                    switch event {
                    case .initialSession: kind = .initialSession
                    case .signedIn: kind = .signedIn
                    case .signedOut: kind = .signedOut
                    case .tokenRefreshed: kind = .tokenRefreshed
                    case .userUpdated: kind = .userUpdated
                    default: kind = .other
                    }
                    let user = session.map {
                        AuthenticatedUser(id: $0.user.id, email: $0.user.email)
                    }
                    continuation.yield(AuthenticationStateChange(kind: kind, user: user))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func signIn(email: String, password: String) async throws -> AuthenticatedUser {
        let session = try await client.auth.signIn(email: email, password: password)
        return AuthenticatedUser(id: session.user.id, email: session.user.email)
    }

    func currentUser() async throws -> AuthenticatedUser {
        let session = try await client.auth.session
        return AuthenticatedUser(id: session.user.id, email: session.user.email)
    }

    func accessToken() async throws -> String {
        try await client.auth.session.accessToken
    }

    func signOutLocal() async throws {
        try await client.auth.signOut(scope: .local)
    }

    func requestPasswordReset(email: String, redirectTo: URL) async throws {
        guard configuration.isApprovedV2BackendTarget,
              let url = configuration.url,
              let anonKey = configuration.anonKey else { return }
        // Password recovery must not replace the active capture sign-in.
        let recoveryClient = SupabaseClient(
            supabaseURL: url,
            supabaseKey: anonKey,
            options: SupabaseClientOptions(
                auth: .init(
                    storageKey: "scoutcapture-password-recovery-email",
                    flowType: .implicit,
                    autoRefreshToken: false
                )
            )
        )
        try await recoveryClient.auth.resetPasswordForEmail(email, redirectTo: redirectTo)
    }

    func prepareUserProfile() async throws {
        try await (try client.rpc("ensure_current_user_profile")).execute()
    }
}
