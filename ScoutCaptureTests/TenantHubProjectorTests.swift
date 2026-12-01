import XCTest
@testable import ScoutCapture

final class TenantHubProjectorTests: XCTestCase {
    private let projector = TenantHubProjector()
    private let canonicalizer = PropertyCanonicalizer()

    private func property(id: UUID = UUID(), orgID: UUID? = nil,
                          isArchived: Bool = false,
                          deletedAt: Date? = nil) -> Property {
        Property(id: id, orgId: orgID, name: id.uuidString,
                 isArchived: isArchived, deletedAt: deletedAt)
    }

    private func backing(
        properties: [Property],
        organizations: [Organization] = [],
        sessionIndex: [UUID: [Session]] = [:],
        drafts: [UUID: Session] = [:],
        pending: [UUID: Session] = [:],
        meta: [UUID: HubPropertyMeta] = [:]
    ) -> HubBackingState {
        HubBackingState(
            properties: properties, organizations: organizations,
            sessionIndex: sessionIndex, drafts: drafts, pending: pending, meta: meta
        )
    }

    private func access(
        authenticated: Bool,
        orgID: UUID? = nil,
        propertyScoped: Bool = false,
        authorizedIDs: Set<UUID> = []
    ) -> TenantHubAccessScope {
        TenantHubAccessScope(
            requiresAuthentication: authenticated,
            organizationID: orgID,
            propertyScoped: propertyScoped,
            authorizedPropertyIDs: authorizedIDs
        )
    }

    func testUnauthenticatedProjectionShowsNondeletedPropertiesAndAllOrganizations() {
        let orgA = Organization(name: "A"), orgB = Organization(name: "B")
        let first = property(orgID: orgA.id)
        let second = property(orgID: orgB.id)
        let deleted = property(orgID: orgA.id, deletedAt: Date())
        let result = projector.project(
            backing: backing(properties: [first, deleted, second],
                             organizations: [orgA, orgB]),
            access: access(authenticated: false), canonicalizer: canonicalizer
        )

        XCTAssertEqual(result.organizations, [orgA, orgB])
        XCTAssertEqual(result.propertyIDs, Set([first.id, second.id]))
        XCTAssertFalse(result.propertyIDs.contains(deleted.id))
    }

    func testAuthenticatedProjectionScopesOrganizationPropertiesAndCaches() {
        let orgA = Organization(name: "A"), orgB = Organization(name: "B")
        let first = property(orgID: orgA.id)
        let second = property(orgID: orgB.id)
        let firstSession = Session(propertyID: first.id)
        let otherSession = Session(propertyID: second.id)
        let result = projector.project(
            backing: backing(
                properties: [first, second], organizations: [orgA, orgB],
                sessionIndex: [first.id: [firstSession], second.id: [otherSession]],
                drafts: [first.id: firstSession, second.id: otherSession],
                pending: [second.id: otherSession]
            ),
            access: access(authenticated: true, orgID: orgA.id),
            canonicalizer: canonicalizer
        )

        XCTAssertEqual(result.organizations, [orgA])
        XCTAssertEqual(result.propertyIDs, Set([first.id]))
        XCTAssertEqual(result.sessionIDs, Set([firstSession.id]))
        XCTAssertEqual(result.drafts[first.id], firstSession)
        XCTAssertNil(result.drafts[second.id])
        XCTAssertTrue(result.pending.isEmpty)
    }

    func testPropertyScopedAccessIncludesOnlyAuthorizedProperty() {
        let orgID = UUID()
        let allowed = property(orgID: orgID)
        let denied = property(orgID: orgID)
        let result = projector.project(
            backing: backing(properties: [allowed, denied]),
            access: access(authenticated: true, orgID: orgID,
                           propertyScoped: true, authorizedIDs: [allowed.id]),
            canonicalizer: canonicalizer
        )
        XCTAssertEqual(result.propertyIDs, Set([allowed.id]))
    }

    func testMissingAuthenticatedOrganizationClearsProjection() {
        let item = property()
        let result = projector.project(
            backing: backing(properties: [item],
                             organizations: [Organization(name: "A")]),
            access: access(authenticated: true),
            canonicalizer: canonicalizer
        )
        XCTAssertTrue(result.organizations.isEmpty)
        XCTAssertTrue(result.properties.isEmpty)
    }

    func testProjectionDeduplicatesSessionsAndDropsDeletedBadges() {
        let item = property()
        let sessionID = UUID()
        let old = Session(id: sessionID, propertyID: item.id)
        let latest = Session(id: sessionID, propertyID: item.id, status: .completed)
        let deleted = Session(propertyID: item.id, deletedAt: Date())
        let result = projector.project(
            backing: backing(
                properties: [item],
                sessionIndex: [item.id: [old, latest, deleted]],
                drafts: [item.id: deleted],
                pending: [item.id: deleted]
            ),
            access: access(authenticated: false),
            canonicalizer: canonicalizer
        )
        XCTAssertEqual(result.sessionIndex[item.id], [latest])
        XCTAssertTrue(result.drafts.isEmpty)
        XCTAssertTrue(result.pending.isEmpty)
    }

    func testArchivedProjectionRetainsLegacyRecoveryWithoutLeakingAccessibleOtherOrganization() {
        let active = Organization(name: "Active")
        let other = Organization(name: "Other")
        let legacy = Organization(name: " individual ")
        let activeArchived = property(orgID: active.id, isArchived: true)
        let deniedInActive = property(orgID: active.id, isArchived: true)
        let accessibleOther = property(orgID: other.id, isArchived: true)
        let legacyArchived = property(orgID: legacy.id, isArchived: true)
        let orphanedArchived = property(orgID: UUID(), isArchived: true)
        let noOrganization = property(isArchived: true)
        let deletedArchived = property(orgID: active.id, isArchived: true, deletedAt: Date())
        let activeUnarchived = property(orgID: active.id)
        let result = projector.archivedProperties(
            from: [activeArchived, deniedInActive, accessibleOther, legacyArchived,
                   orphanedArchived, noOrganization, deletedArchived, activeUnarchived],
            access: access(authenticated: true, orgID: active.id,
                           propertyScoped: true, authorizedIDs: [activeArchived.id]),
            allOrganizations: [active, other, legacy],
            accessibleOrganizationIDs: [active.id, other.id, legacy.id],
            canonicalizer: canonicalizer
        )
        XCTAssertEqual(Set(result.map(\.id)), Set([
            activeArchived.id, legacyArchived.id, orphanedArchived.id, noOrganization.id
        ]))
        XCTAssertEqual(result.count, 4)
    }

    func testArchivedProjectionUnauthenticatedUsesCanonicalVisibleProperties() {
        let first = property(isArchived: true)
        let newer = Property(id: first.id, name: "Updated", isArchived: true,
                             updatedAt: first.updatedAt.addingTimeInterval(1))
        let deleted = property(isArchived: true, deletedAt: Date())
        let result = projector.archivedProperties(
            from: [first, newer, deleted, property()],
            access: access(authenticated: false), allOrganizations: [],
            accessibleOrganizationIDs: [], canonicalizer: canonicalizer
        )
        XCTAssertEqual(result.map(\.id), [first.id])
        XCTAssertEqual(result.first?.name, "Updated")
    }

    func testRecentlyDeletedProjectionScopesToActiveOrganizationAndAuthorization() {
        let orgID = UUID()
        let deletedAllowed = property(orgID: orgID, deletedAt: Date())
        let deletedDenied = property(orgID: orgID, deletedAt: Date())
        let deletedOther = property(orgID: UUID(), deletedAt: Date())
        let active = property(orgID: orgID)
        let rows = [deletedAllowed, deletedDenied, deletedOther, active]

        XCTAssertEqual(
            projector.recentlyDeletedProperties(
                from: rows, access: access(authenticated: false)
            ).map(\.id),
            [deletedAllowed.id, deletedDenied.id, deletedOther.id]
        )
        XCTAssertEqual(
            projector.recentlyDeletedProperties(
                from: rows, access: access(authenticated: true, orgID: orgID)
            ).map(\.id),
            [deletedAllowed.id, deletedDenied.id]
        )
        XCTAssertEqual(
            projector.recentlyDeletedProperties(
                from: rows,
                access: access(authenticated: true, orgID: orgID,
                               propertyScoped: true, authorizedIDs: [deletedAllowed.id])
            ).map(\.id),
            [deletedAllowed.id]
        )
        XCTAssertTrue(projector.recentlyDeletedProperties(
            from: rows, access: access(authenticated: true)
        ).isEmpty)
    }

}
