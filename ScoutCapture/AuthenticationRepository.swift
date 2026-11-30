import Foundation

struct AuthenticatedUser: Equatable, Sendable {
    let id: UUID
    let email: String?
}

// Keep existing app-state call sites source compatible during the 2.0 migration.
typealias AuthenticatedSupabaseUser = AuthenticatedUser

enum AuthenticationEventKind: Equatable, Sendable {
    case initialSession
    case signedIn
    case signedOut
    case tokenRefreshed
    case userUpdated
    case other

    var refreshesAccess: Bool {
        switch self {
        case .initialSession, .signedIn, .tokenRefreshed, .userUpdated: true
        case .signedOut, .other: false
        }
    }
}

struct AuthenticationStateChange: Equatable, Sendable {
    let kind: AuthenticationEventKind
    let user: AuthenticatedUser?
}

/// Authentication and credentials used by app services. Organization access
/// and profile presentation remain separate from this transport boundary.
protocol AuthenticationRepository {
    func stateChanges() -> AsyncStream<AuthenticationStateChange>
    func signIn(email: String, password: String) async throws -> AuthenticatedUser
    func currentUser() async throws -> AuthenticatedUser
    func accessToken() async throws -> String
    func signOutLocal() async throws
    func requestPasswordReset(email: String, redirectTo: URL) async throws
    func prepareUserProfile() async throws
}
