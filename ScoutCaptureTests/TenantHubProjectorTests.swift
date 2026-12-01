import XCTest
@testable import ScoutCapture

final class TenantHubProjectorTests: XCTestCase {
    private let projector = TenantHubProjector()
    private let canonicalizer = PropertyCanonicalizer()

    private func property(id: UUID = UUID(), orgID: UUID? = nil,
                          deletedAt: Date? = nil) -> Property {
        Property(id: id, orgId: orgID, name: id.uuidString,
                 deletedAt: deletedAt)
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
}
