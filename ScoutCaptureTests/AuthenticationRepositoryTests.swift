import XCTest
@testable import ScoutCapture

actor FakeAuthenticationCallLog {
    private(set) var signInEmail: String?
    private(set) var signInPassword: String?
    private(set) var profilePreparationCount = 0
    private(set) var signOutCount = 0
    private(set) var currentUserReadCount = 0
    private(set) var passwordResetEmail: String?
    private(set) var passwordResetRedirect: URL?

    func recordSignIn(email: String, password: String) {
        signInEmail = email
        signInPassword = password
    }
    func recordProfilePreparation() { profilePreparationCount += 1 }
    func recordSignOut() { signOutCount += 1 }
    func recordCurrentUserRead() { currentUserReadCount += 1 }
    func recordPasswordReset(email: String, redirect: URL) {
        passwordResetEmail = email
        passwordResetRedirect = redirect
    }
}

final class FakeAuthenticationRepository: AuthenticationRepository {
    let user: AuthenticatedUser
    let profileError: Error?
    let calls = FakeAuthenticationCallLog()
    private let changes: AsyncStream<AuthenticationStateChange>
    private let continuation: AsyncStream<AuthenticationStateChange>.Continuation

    init(
        user: AuthenticatedUser = AuthenticatedUser(id: UUID(), email: "test@example.com"),
        profileError: Error? = nil
    ) {
        self.user = user
        self.profileError = profileError
        var streamContinuation: AsyncStream<AuthenticationStateChange>.Continuation!
        changes = AsyncStream { streamContinuation = $0 }
        continuation = streamContinuation
    }

    func stateChanges() -> AsyncStream<AuthenticationStateChange> { changes }

    func signIn(email: String, password: String) async throws -> AuthenticatedUser {
        await calls.recordSignIn(email: email, password: password)
        continuation.yield(AuthenticationStateChange(kind: .signedIn, user: user))
        return user
    }

    func currentUser() async throws -> AuthenticatedUser {
        await calls.recordCurrentUserRead()
        return user
    }

    func accessToken() async throws -> String { "fake-access-token" }

    func signOutLocal() async throws {
        await calls.recordSignOut()
        continuation.yield(AuthenticationStateChange(kind: .signedOut, user: nil))
    }

    func requestPasswordReset(email: String, redirectTo: URL) async throws {
        await calls.recordPasswordReset(email: email, redirect: redirectTo)
    }

    func prepareUserProfile() async throws {
        await calls.recordProfilePreparation()
        if let profileError { throw profileError }
    }
}

@MainActor
final class AuthenticationRepositoryTests: XCTestCase {
    private func makeAppState(repository: any AuthenticationRepository) -> AppState {
        let suiteName = "AuthenticationRepositoryTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.set(true, forKey: "supabase_enabled")
        return AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suiteName)),
            userDefaults: defaults,
            environment: [:],
            authenticationRepository: repository,
            disableCloudBackupForTests: true
        )
    }

    func testDiagnosticIdentityUsesRepositoryWithoutBackendClient() async {
        let user = AuthenticatedUser(id: UUID(), email: "diagnostic@example.com")
        let repository = FakeAuthenticationRepository(user: user)
        let reader = RepositoryAuthenticationDiagnosticReader()

        let identity = await reader.identity(repository: repository)
        XCTAssertEqual(identity.userID, user.id.uuidString)
        XCTAssertEqual(identity.email, "diagnostic@example.com")
        XCTAssertEqual(identity.error, "none")
        let reads = await repository.calls.currentUserReadCount
        XCTAssertEqual(reads, 1)

        let missing = await reader.identity(repository: nil)
        XCTAssertEqual(missing.error, "missing_authentication_repository")
    }

    func testInjectedAuthenticationRunsWithoutSupabaseClient() async throws {
        let fake = FakeAuthenticationRepository()
        let appState = makeAppState(repository: fake)
        defer { appState.shutdown() }
        XCTAssertTrue(appState.requiresAuthentication)

        try await appState.signIn(email: "  test@example.com  ", password: "secret")
        let signInEmail = await fake.calls.signInEmail
        let signInPassword = await fake.calls.signInPassword
        let profilePreparationCount = await fake.calls.profilePreparationCount
        XCTAssertEqual(signInEmail, "test@example.com")
        XCTAssertEqual(signInPassword, "secret")
        XCTAssertGreaterThanOrEqual(profilePreparationCount, 1)
        for _ in 0..<20 where appState.authenticatedSupabaseUser?.id != fake.user.id {
            try? await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(appState.authenticatedSupabaseUser?.id, fake.user.id)

        await appState.signOut()
        let signOutCount = await fake.calls.signOutCount
        XCTAssertEqual(signOutCount, 1)
        for _ in 0..<20 where appState.authenticatedSupabaseUser != nil {
            try? await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertNil(appState.authenticatedSupabaseUser)
    }

    func testProfileFailureDiscardsTheJustCreatedLocalSession() async {
        let fake = FakeAuthenticationRepository(profileError: URLError(.cannotConnectToHost))
        let appState = makeAppState(repository: fake)
        defer { appState.shutdown() }

        do {
            try await appState.signIn(email: "test@example.com", password: "secret")
            XCTFail("Sign-in should fail when profile preparation fails")
        } catch { }
        let signOutCount = await fake.calls.signOutCount
        XCTAssertGreaterThanOrEqual(signOutCount, 1)
    }

    func testInjectedAuthenticationHandlesPasswordResetAndSessionRead() async throws {
        let fake = FakeAuthenticationRepository()
        let appState = makeAppState(repository: fake)
        defer { appState.shutdown() }
        try await appState.requestPasswordReset(email: "  test@example.com  ")
        let resetEmail = await fake.calls.passwordResetEmail
        let resetRedirect = await fake.calls.passwordResetRedirect
        XCTAssertEqual(resetEmail, "test@example.com")
        XCTAssertEqual(resetRedirect?.absoluteString, "https://scoutclear.com/reset-password")
        let fullyReady = await appState.restoreAuthenticatedStartupAfterNetworkReconnect()
        let currentUserReadCount = await fake.calls.currentUserReadCount
        let token = try await fake.accessToken()
        XCTAssertFalse(fullyReady) // Organization access is a separate, unconfigured boundary here.
        XCTAssertEqual(appState.authenticatedSupabaseUser?.id, fake.user.id)
        XCTAssertEqual(currentUserReadCount, 1)
        XCTAssertEqual(token, "fake-access-token")
    }
}
