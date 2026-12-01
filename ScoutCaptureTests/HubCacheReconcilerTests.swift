import XCTest
@testable import ScoutCapture

final class HubCacheReconcilerTests: XCTestCase {
    private func property(_ id: UUID, orgID: UUID) -> Property {
        Property(id: id, orgId: orgID, name: "Property")
    }

    private func session(_ id: UUID = UUID(), propertyID: UUID,
                         startedAt: TimeInterval = 1,
                         deletedAt: Date? = nil) -> Session {
        Session(id: id, propertyID: propertyID,
                startedAt: Date(timeIntervalSince1970: startedAt),
                status: .draft, deletedAt: deletedAt)
    }

    private func meta(_ value: String) -> HubPropertyMeta {
        HubPropertyMeta(clientLine: value, addressLine: nil,
                        normalizedNameToken: value, normalizedClientToken: value,
                        normalizedOrganizationToken: "", normalizedAddressToken: "")
    }

    private func payload(
        sessions: [UUID: [Session]] = [:],
        drafts: [UUID: Session] = [:],
        pending: [UUID: Session] = [:],
        meta: [UUID: HubPropertyMeta] = [:],
        includesSessionDetails: Bool = true
    ) -> HubCachePayload {
        HubCachePayload(sessionIndex: sessions, drafts: drafts, pending: pending,
                        meta: meta, includesSessionDetails: includesSessionDetails)
    }

    func testMergeReplacesOnlySelectedOrganizationAndPreservesOtherOrganization() {
        let orgID = UUID(), otherOrgID = UUID()
        let replacedID = UUID(), removedID = UUID(), addedID = UUID(), otherID = UUID()
        let oldSession = session(propertyID: replacedID)
        let removedSession = session(propertyID: removedID)
        let otherSession = session(propertyID: otherID)
        let newSession = session(propertyID: replacedID)
        let current = payload(
            sessions: [replacedID: [oldSession], removedID: [removedSession],
                       otherID: [otherSession]],
            drafts: [replacedID: oldSession, removedID: removedSession, otherID: otherSession],
            pending: [removedID: removedSession, otherID: otherSession],
            meta: [replacedID: meta("old"), removedID: meta("removed"), otherID: meta("other")]
        )
        let remote = payload(
            sessions: [replacedID: [newSession]],
            drafts: [replacedID: newSession],
            meta: [replacedID: meta("new"), addedID: meta("added")],
            includesSessionDetails: false
        )

        let result = HubCacheReconciler().merge(
            replacingOrganizationID: orgID,
            currentProperties: [property(replacedID, orgID: orgID),
                                property(removedID, orgID: orgID),
                                property(otherID, orgID: otherOrgID)],
            mergedProperties: [property(replacedID, orgID: orgID),
                               property(addedID, orgID: orgID),
                               property(otherID, orgID: otherOrgID)],
            currentCaches: current,
            remoteCaches: remote
        )

        XCTAssertEqual(result.sessionIndex[replacedID], [newSession])
        XCTAssertNil(result.sessionIndex[removedID])
        XCTAssertEqual(result.sessionIndex[otherID], [otherSession])
        XCTAssertEqual(result.drafts[replacedID], newSession)
        XCTAssertNil(result.drafts[removedID])
        XCTAssertEqual(result.drafts[otherID], otherSession)
        XCTAssertNil(result.pending[removedID])
        XCTAssertEqual(result.pending[otherID], otherSession)
        XCTAssertEqual(result.meta[replacedID], meta("new"))
        XCTAssertNil(result.meta[removedID])
        XCTAssertEqual(result.meta[otherID], meta("other"))
        XCTAssertEqual(result.meta[addedID], meta("added"))
        XCTAssertFalse(result.includesSessionDetails)
    }

    func testNormalizeKeepsLastDuplicateAndSortsSessions() {
        let propertyID = UUID(), duplicateID = UUID()
        let older = session(duplicateID, propertyID: propertyID, startedAt: 1)
        let newer = session(duplicateID, propertyID: propertyID, startedAt: 3)
        let middle = session(propertyID: propertyID, startedAt: 2)
        let result = HubCacheReconciler().normalize(
            payload(sessions: [propertyID: [older, middle, newer]],
                    drafts: [propertyID: newer], meta: [propertyID: meta("keep")])
        )
        XCTAssertEqual(result.sessionIndex[propertyID], [middle, newer])
        XCTAssertEqual(result.drafts[propertyID], newer)
        XCTAssertEqual(result.meta[propertyID], meta("keep"))
    }

    func testNormalizeDropsOrphanAndDeletedDraftAndPendingEntries() {
        let validID = UUID(), orphanID = UUID(), deletedID = UUID()
        let valid = session(propertyID: validID)
        let orphan = session(propertyID: orphanID)
        let deleted = session(propertyID: deletedID, deletedAt: Date())
        let result = HubCacheReconciler().normalize(
            payload(sessions: [validID: [valid], deletedID: [deleted]],
                    drafts: [validID: valid, orphanID: orphan, deletedID: deleted],
                    pending: [validID: valid, orphanID: orphan, deletedID: deleted])
        )
        XCTAssertEqual(result.drafts[validID], valid)
        XCTAssertEqual(result.pending[validID], valid)
        XCTAssertNil(result.drafts[orphanID])
        XCTAssertNil(result.pending[orphanID])
        XCTAssertNil(result.drafts[deletedID])
        XCTAssertNil(result.pending[deletedID])
    }
}
