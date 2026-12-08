import XCTest
@testable import ScoutCapture

final class PropertyRefreshMergeUseCaseTests: XCTestCase {
    private func property(
        id: UUID = UUID(), orgID: UUID, name: String,
        archived: Bool = false, deletedAt: Date? = nil, updatedAt: Date
    ) -> Property {
        Property(id: id, orgId: orgID, name: name, isArchived: archived,
                 deletedAt: deletedAt, createdAt: Date(timeIntervalSince1970: 1_600_000_000),
                 updatedAt: updatedAt)
    }

    func testPendingArchiveStateWinsRemoteRefresh() {
        let orgID = UUID(), id = UUID()
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let local = property(id: id, orgID: orgID, name: "Local", archived: true,
                             updatedAt: now.addingTimeInterval(-20))
        let remote = property(id: id, orgID: orgID, name: "Remote", archived: false,
                              updatedAt: now)
        let merged = PropertyRefreshMergeUseCase().mergeProperties(
            organizationID: orgID, remoteProperties: [remote], localProperties: [local],
            pendingArchiveStateByPropertyID: [id: true], now: now,
            archivePreservationInterval: 120
        )
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged.first?.name, "Remote")
        XCTAssertEqual(merged.first?.isArchived, true)
        XCTAssertEqual(merged.first?.updatedAt, now)
    }

    func testRecentLocalArchiveAndOtherOrganizationArePreserved() {
        let orgID = UUID(), otherOrgID = UUID(), id = UUID()
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let local = property(id: id, orgID: orgID, name: "Local", archived: true,
                             updatedAt: now.addingTimeInterval(-10))
        let remote = property(id: id, orgID: orgID, name: "Remote", archived: false,
                              updatedAt: now.addingTimeInterval(-30))
        let otherOrg = property(orgID: otherOrgID, name: "Other org", updatedAt: now)
        let missingArchived = property(orgID: orgID, name: "Archived missing", archived: true,
                                       updatedAt: now)
        let missingActive = property(orgID: orgID, name: "Active missing", updatedAt: now)
        let merged = PropertyRefreshMergeUseCase().mergeProperties(
            organizationID: orgID, remoteProperties: [remote],
            localProperties: [local, otherOrg, missingArchived, missingActive],
            pendingArchiveStateByPropertyID: [:], now: now,
            archivePreservationInterval: 120
        )
        XCTAssertEqual(merged.first(where: { $0.id == id })?.isArchived, true)
        XCTAssertEqual(merged.first(where: { $0.id == id })?.updatedAt, local.updatedAt)
        XCTAssertTrue(merged.contains(where: { $0.id == otherOrg.id }))
        XCTAssertTrue(merged.contains(where: { $0.id == missingArchived.id }))
        XCTAssertFalse(merged.contains(where: { $0.id == missingActive.id }))
    }

    func testRemotePropertyReplacesLegacyCopyWithSameIDInAnotherOrganization() {
        let legacyOrgID = UUID(), canonicalOrgID = UUID(), id = UUID()
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let local = property(id: id, orgID: legacyOrgID, name: "Legacy",
                             archived: true, updatedAt: now.addingTimeInterval(-20))
        let remote = property(id: id, orgID: canonicalOrgID, name: "Canonical",
                              archived: true, updatedAt: now)
        let merged = PropertyRefreshMergeUseCase().mergeProperties(
            organizationID: canonicalOrgID, remoteProperties: [remote],
            localProperties: [local], pendingArchiveStateByPropertyID: [:], now: now,
            archivePreservationInterval: 120
        )
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged.first?.orgId, canonicalOrgID)
        XCTAssertEqual(merged.first?.name, "Canonical")
        XCTAssertTrue(merged.first?.isArchived == true)
    }

    func testOrganizationMergeReplacesOnlySelectedOrganization() {
        let orgID = UUID(), otherID = UUID()
        let local = [Organization(id: orgID, name: "Old"), Organization(id: otherID, name: "Other")]
        let remote = [Organization(id: orgID, name: "New")]
        let merged = PropertyRefreshMergeUseCase().mergeOrganizations(
            organizationID: orgID, remoteOrganizations: remote, localOrganizations: local
        )
        XCTAssertEqual(merged.first(where: { $0.id == orgID })?.name, "New")
        XCTAssertEqual(merged.first(where: { $0.id == otherID })?.name, "Other")
    }
}
