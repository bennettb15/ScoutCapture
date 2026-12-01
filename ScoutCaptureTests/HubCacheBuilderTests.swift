import XCTest
@testable import ScoutCapture

final class HubCacheBuilderTests: XCTestCase {
    private func property(id: UUID = UUID(), orgID: UUID = UUID()) -> Property {
        Property(
            id: id, orgId: orgID, clientName: "  Client Name  ",
            name: "  Test Home  ", address: "  123 Main St, United States  "
        )
    }

    private func session(propertyID: UUID, startedAt: TimeInterval,
                         status: Session.Status = .draft) -> Session {
        Session(propertyID: propertyID,
                startedAt: Date(timeIntervalSince1970: startedAt),
                status: status)
    }

    func testBuildSelectsLatestEligibleDraftAndPendingSession() {
        let item = property()
        let oldDraft = session(propertyID: item.id, startedAt: 1)
        let latestDraft = session(propertyID: item.id, startedAt: 3)
        let oldPending = session(propertyID: item.id, startedAt: 2, status: .completed)
        let latestPending = session(propertyID: item.id, startedAt: 4, status: .completed)
        let row = HubCacheBuildRow(
            property: item,
            sessions: [oldDraft, latestDraft, oldPending, latestPending],
            visibleDraftCandidates: [oldDraft, latestDraft],
            pendingDeliveryCandidates: [oldPending, latestPending]
        )

        let result = HubCacheBuilder().build(
            rows: [row], organizations: [Organization(id: item.orgId!, name: "  Scout Dev 2  ")],
            includeSessionDetails: true
        )

        XCTAssertEqual(result.sessionIndex[item.id], row.sessions)
        XCTAssertEqual(result.drafts[item.id], latestDraft)
        XCTAssertEqual(result.pending[item.id], latestPending)
        XCTAssertTrue(result.includesSessionDetails)
        XCTAssertEqual(result.meta[item.id]?.normalizedNameToken, "test home")
        XCTAssertEqual(result.meta[item.id]?.normalizedOrganizationToken, "scout dev 2")
    }

    func testMetadataOnlyBuildDoesNotCreateSessionEntries() {
        let item = property()
        let draft = session(propertyID: item.id, startedAt: 1)
        let row = HubCacheBuildRow(
            property: item, sessions: [draft],
            visibleDraftCandidates: [draft],
            pendingDeliveryCandidates: [draft]
        )

        let result = HubCacheBuilder().build(
            rows: [row], organizations: [], includeSessionDetails: false
        )

        XCTAssertTrue(result.sessionIndex.isEmpty)
        XCTAssertTrue(result.drafts.isEmpty)
        XCTAssertTrue(result.pending.isEmpty)
        XCTAssertFalse(result.includesSessionDetails)
        XCTAssertNotNil(result.meta[item.id])
    }

    func testPropertyMetadataTrimsClientAndCountrySuffix() {
        let item = property()
        let result = HubCacheBuilder().meta(for: item, organizations: [])

        XCTAssertEqual(result.clientLine, "Client Name")
        XCTAssertEqual(result.addressLine, "123 Main St")
        XCTAssertEqual(result.normalizedClientToken, "client name")
        XCTAssertEqual(result.normalizedAddressToken, "123 main st")
        XCTAssertEqual(result.normalizedOrganizationToken, "")
    }
}
