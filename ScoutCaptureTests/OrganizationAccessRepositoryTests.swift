import XCTest
@testable import ScoutCapture

@MainActor
final class FakeOrganizationAccessRepository: OrganizationAccessRepository {
    let ownerID: UUID
    let orgID: UUID
    let propertyID: UUID
    private(set) var invitations: [(String, String, UUID)] = []
    private(set) var membershipReadCount = 0
    var membershipError: Error?
    var membershipOverride: [ActiveOrganizationMembership]?
    var pauseFirstMembership = false
    private(set) var firstMembershipWaiting = false
    private var resumeFirstMembership: CheckedContinuation<Void, Never>?
    private(set) var grantReadCount = 0
    private(set) var acceptedInvitationID: UUID?
    private(set) var scopeSet: String?
    private(set) var grantedPropertyID: UUID?
    private(set) var revokedPropertyID: UUID?

    init(ownerID: UUID, orgID: UUID, propertyID: UUID) {
        self.ownerID = ownerID
        self.orgID = orgID
        self.propertyID = propertyID
    }

    func organizationExists(id: UUID) async throws -> Bool { id == orgID }

    func memberships(for userID: UUID) async throws -> [ActiveOrganizationMembership] {
        membershipReadCount += 1
        if pauseFirstMembership && membershipReadCount == 1 {
            firstMembershipWaiting = true
            await withCheckedContinuation { resumeFirstMembership = $0 }
            try Task.checkCancellation()
        }
        if let membershipError { throw membershipError }
        if let membershipOverride { return membershipOverride }
        guard userID == ownerID else { return [] }
        return [ActiveOrganizationMembership(id: orgID, name: "Test Organization",
            role: "owner", accessScope: "property")]
    }

    func releaseFirstMembership() {
        resumeFirstMembership?.resume()
        resumeFirstMembership = nil
    }

    func pendingInvitations() async throws -> [PendingOrganizationInvitation] { [] }
    func members(orgID: UUID) async throws -> [OrganizationAccessMember] {
        guard orgID == self.orgID else { return [] }
        return [OrganizationAccessMember(id: ownerID, email: "owner@example.com",
            fullName: "Owner", role: "owner", accessScope: "property")]
    }
    func invite(email: String, role: String, orgID: UUID) async throws {
        invitations.append((email, role, orgID))
    }
    func acceptInvitation(id: UUID) async throws -> UUID {
        acceptedInvitationID = id
        return orgID
    }
    func revokeMembership(userID: UUID, orgID: UUID) async throws { }
    func propertyGrants(userID: UUID, orgID: UUID) async throws -> Set<UUID> {
        grantReadCount += 1
        return [propertyID]
    }
    func setAccessScope(userID: UUID, orgID: UUID, scope: String, actorID: UUID) async throws {
        scopeSet = scope
    }
    func grantProperty(userID: UUID, orgID: UUID, propertyID: UUID, actorID: UUID) async throws -> Bool {
        grantedPropertyID = propertyID
        return true
    }
    func revokeProperty(userID: UUID, orgID: UUID, propertyID: UUID) async throws -> Bool {
        revokedPropertyID = propertyID
        return true
    }
}

@MainActor
final class OrganizationAccessRepositoryTests: XCTestCase {
    private func makeStartupApp(
        auth: FakeAuthenticationRepository,
        access: FakeOrganizationAccessRepository
    ) -> AppState {
        let suiteName = "OrganizationAccessStartupTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.set(true, forKey: "supabase_enabled")
        return AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suiteName)),
            userDefaults: defaults,
            environment: [:],
            authenticationRepository: auth,
            organizationAccessRepository: access,
            disableCloudBackupForTests: true
        )
    }

    func testCancelledStartupLookupDoesNotShowOrganizationError() async throws {
        let userID = UUID()
        let orgID = UUID()
        let auth = FakeAuthenticationRepository(user: AuthenticatedUser(id: userID, email: "owner@example.com"))
        let access = FakeOrganizationAccessRepository(ownerID: userID, orgID: orgID, propertyID: UUID())
        access.pauseFirstMembership = true
        let app = makeStartupApp(auth: auth, access: access)
        defer { app.shutdown() }

        let restore = Task { await app.restoreAuthenticatedStartupAfterNetworkReconnect() }
        for _ in 0..<100 where !access.firstMembershipWaiting {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(access.firstMembershipWaiting)
        restore.cancel()
        access.releaseFirstMembership()
        _ = await restore.value

        XCTAssertFalse(app.isOrganizationContextReady)
        XCTAssertFalse(app.organizationAccessLoadFailed)

        await app.retryOrganizationAccess()
        XCTAssertTrue(app.isOrganizationContextReady)
        XCTAssertFalse(app.organizationAccessLoadFailed)
        XCTAssertEqual(app.activeOrganizationID, orgID)
    }

    func testTransientStartupFailureKeepsAccessUnresolvedUntilRetrySucceeds() async {
        let userID = UUID()
        let orgID = UUID()
        let auth = FakeAuthenticationRepository(user: AuthenticatedUser(id: userID, email: "owner@example.com"))
        let access = FakeOrganizationAccessRepository(ownerID: userID, orgID: orgID, propertyID: UUID())
        access.membershipError = URLError(.timedOut)
        let app = makeStartupApp(auth: auth, access: access)
        defer { app.shutdown() }

        let restoredAfterFailure = await app.restoreAuthenticatedStartupAfterNetworkReconnect()
        XCTAssertFalse(restoredAfterFailure)
        XCTAssertFalse(app.isOrganizationContextReady)
        XCTAssertTrue(app.organizationAccessLoadFailed)
        XCTAssertNil(app.activeOrganizationID)

        access.membershipError = nil
        await app.retryOrganizationAccess()
        XCTAssertTrue(app.isOrganizationContextReady)
        XCTAssertFalse(app.organizationAccessLoadFailed)
        XCTAssertEqual(app.activeOrganizationID, orgID)

        access.membershipError = URLError(.timedOut)
        await app.retryOrganizationAccess()
        XCTAssertTrue(app.isOrganizationContextReady)
        XCTAssertEqual(app.activeOrganizationID, orgID)
        XCTAssertFalse(app.organizationAccessLoadFailed)
    }

    func testConfirmedEmptyAccessStaysConfirmedDuringLaterLookupFailure() async {
        let userID = UUID()
        let auth = FakeAuthenticationRepository(user: AuthenticatedUser(id: userID, email: "owner@example.com"))
        let access = FakeOrganizationAccessRepository(ownerID: userID, orgID: UUID(), propertyID: UUID())
        access.membershipOverride = []
        let app = makeStartupApp(auth: auth, access: access)
        defer { app.shutdown() }

        let restoredWithEmptyAccess = await app.restoreAuthenticatedStartupAfterNetworkReconnect()
        XCTAssertTrue(restoredWithEmptyAccess)
        XCTAssertTrue(app.isOrganizationContextReady)
        XCTAssertNil(app.activeOrganizationID)
        XCTAssertFalse(app.organizationAccessLoadFailed)

        access.membershipError = URLError(.timedOut)
        await app.retryOrganizationAccess()
        XCTAssertTrue(app.isOrganizationContextReady)
        XCTAssertNil(app.activeOrganizationID)
        XCTAssertFalse(app.organizationAccessLoadFailed)
    }

    func testInjectedOrganizationAccessWorksWithoutSupabaseClient() async throws {
        let ownerID = UUID()
        let orgID = UUID()
        let propertyID = UUID()
        let auth = FakeAuthenticationRepository(user: AuthenticatedUser(id: ownerID,
            email: "owner@example.com"))
        let access = FakeOrganizationAccessRepository(ownerID: ownerID,
            orgID: orgID, propertyID: propertyID)
        let suiteName = "OrganizationAccessRepositoryTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.set(true, forKey: "supabase_enabled")
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suiteName)),
            userDefaults: defaults,
            environment: [:],
            authenticationRepository: auth,
            organizationAccessRepository: access,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        let ready = await app.restoreAuthenticatedStartupAfterNetworkReconnect()
        XCTAssertTrue(ready)
        XCTAssertEqual(app.activeOrganizationID, orgID)
        XCTAssertEqual(app.accessibleOrganizations.map(\.name), ["Test Organization"])
        let membershipReadCount = access.membershipReadCount
        XCTAssertGreaterThanOrEqual(membershipReadCount, 1)

        let grants = try await app.fetchPropertyAccessGrants(for: ownerID, orgID: orgID)
        XCTAssertEqual(grants, [propertyID])
        let grantReadCount = access.grantReadCount
        XCTAssertEqual(grantReadCount, 1)

        try await app.inviteUserToOrganization(email: "  MEMBER@EXAMPLE.COM  ",
            role: " VIEWER ", orgID: orgID)
        let invitations = access.invitations
        XCTAssertEqual(invitations.count, 1)
        XCTAssertEqual(invitations.first?.0, "member@example.com")
        XCTAssertEqual(invitations.first?.1, "viewer")
        XCTAssertEqual(invitations.first?.2, orgID)

        let addedPropertyID = UUID()
        try await app.setMemberAccessScope(userID: ownerID, orgID: orgID,
            accessScope: " PROPERTY ")
        try await app.grantPropertyAccess(userID: ownerID, orgID: orgID,
            propertyID: addedPropertyID)
        try await app.revokePropertyAccess(userID: ownerID, orgID: orgID,
            propertyID: propertyID)
        XCTAssertEqual(access.scopeSet, "property")
        XCTAssertEqual(access.grantedPropertyID, addedPropertyID)
        XCTAssertEqual(access.revokedPropertyID, propertyID)
    }
}
