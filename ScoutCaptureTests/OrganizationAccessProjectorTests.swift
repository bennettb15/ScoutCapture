import XCTest
@testable import ScoutCapture

private struct ReplacementOrganizationAccessProjector: OrganizationAccessProjecting {
    let replacement = Organization(name: "Replacement Organization")

    func decision(
        for organizationID: UUID?,
        memberships: [ActiveOrganizationMembership]
    ) -> OrganizationAccessDecision {
        OrganizationAccessDecision(
            membership: nil,
            isOwner: true,
            canRecoverDeletedProperties: true,
            isPropertyScoped: false
        )
    }

    func selectionOptions(
        requiresAuthentication: Bool,
        memberships: [ActiveOrganizationMembership],
        localOrganizations: [Organization],
        visibleOrganizations: [Organization]
    ) -> [Organization] {
        [replacement]
    }

    func deduplicated(_ organizations: [Organization]) -> [Organization] { organizations }
    func normalizedAccessScope(_ rawValue: String?) -> String { "org" }
    func roleSortIndex(_ role: String) -> Int { 0 }
}

@MainActor
final class OrganizationAccessProjectorTests: XCTestCase {
    private let projector = OrganizationAccessProjector()

    func testPickerDeduplicatesMembershipsAndKeepsLocalContacts() {
        let orgID = UUID()
        let contact = OrganizationContact(name: "Test")
        let options = projector.selectionOptions(
            requiresAuthentication: true,
            memberships: [
                ActiveOrganizationMembership(id: orgID, name: "Cloud Name", role: "owner"),
                ActiveOrganizationMembership(id: orgID, name: "Duplicate", role: "viewer")
            ],
            localOrganizations: [Organization(id: orgID, name: "Local Name", contacts: [contact])],
            visibleOrganizations: [Organization(name: "Hidden")]
        )
        XCTAssertEqual(options.count, 1)
        XCTAssertEqual(options.first?.name, "Cloud Name")
        XCTAssertEqual(options.first?.contacts, [contact])
    }

    func testOfflinePickerDeduplicatesVisibleOrganizations() {
        let first = Organization(name: "First")
        let options = projector.selectionOptions(
            requiresAuthentication: false,
            memberships: [], localOrganizations: [],
            visibleOrganizations: [first, first, Organization(name: "Second")]
        )
        XCTAssertEqual(options.count, 2)
        XCTAssertEqual(options.first?.id, first.id)
    }

    func testActiveRolesAndScopesUseCurrentMembership() {
        let orgID = UUID()
        let owner = ActiveOrganizationMembership(
            id: orgID, name: "Test", role: " Owner ", accessScope: " Property "
        )
        let ownerDecision = projector.decision(for: orgID, memberships: [owner])
        XCTAssertEqual(ownerDecision.membership, owner)
        XCTAssertTrue(ownerDecision.isOwner)
        XCTAssertTrue(ownerDecision.canRecoverDeletedProperties)
        XCTAssertTrue(ownerDecision.isPropertyScoped)

        let managerDecision = projector.decision(
            for: orgID,
            memberships: [ActiveOrganizationMembership(id: orgID, name: "Test", role: "manager")]
        )
        XCTAssertFalse(managerDecision.isOwner)
        XCTAssertTrue(managerDecision.canRecoverDeletedProperties)
        XCTAssertFalse(managerDecision.isPropertyScoped)
        XCTAssertFalse(projector.decision(for: nil, memberships: [owner]).isOwner)
        XCTAssertEqual(projector.normalizedAccessScope(" UNKNOWN "), "org")
        XCTAssertLessThan(projector.roleSortIndex("owner"), projector.roleSortIndex("viewer"))
    }

    func testAppStateUsesInjectedOrganizationAccessPolicy() {
        let suite = "OrganizationAccessProjectorTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defer { defaults.removePersistentDomain(forName: suite) }
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("OrganizationAccessProjectorTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let appState = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            organizationAccessProjector: ReplacementOrganizationAccessProjector(),
            disableCloudBackupForTests: true
        )
        XCTAssertEqual(appState.organizationSelectionOptions.map(\.name), ["Replacement Organization"])
        XCTAssertTrue(appState.isOwnerOfActiveOrganization)
        XCTAssertTrue(appState.canRecoverDeletedPropertiesInActiveOrganization)
    }
}
