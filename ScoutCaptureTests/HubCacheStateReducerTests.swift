import XCTest
@testable import ScoutCapture

final class HubCacheStateReducerTests: XCTestCase {
    private func property(_ id: UUID, name: String) -> Property {
        Property(id: id, name: name)
    }

    private func meta(_ name: String) -> HubPropertyMeta {
        HubPropertyMeta(
            clientLine: name, addressLine: nil,
            normalizedNameToken: name, normalizedClientToken: name,
            normalizedOrganizationToken: "", normalizedAddressToken: ""
        )
    }

    func testMetadataOnlyRefreshPreservesSessionDraftAndPendingCaches() {
        let propertyID = UUID()
        let oldProperty = property(propertyID, name: "Old")
        let newProperty = property(propertyID, name: "New")
        let draft = Session(propertyID: propertyID, status: .draft)
        let pending = Session(propertyID: propertyID, status: .completed)
        let current = HubBackingState(
            properties: [oldProperty],
            organizations: [Organization(name: "Old org")],
            sessionIndex: [propertyID: [draft, pending]],
            drafts: [propertyID: draft],
            pending: [propertyID: pending],
            meta: [propertyID: meta("old")]
        )
        let incomingOrganization = Organization(name: "New org")
        let incoming = HubCachePayload(
            sessionIndex: [:], drafts: [:], pending: [:],
            meta: [propertyID: meta("new")], includesSessionDetails: false
        )

        let next = HubCacheStateReducer().reduce(
            current: current, properties: [newProperty],
            organizations: [incomingOrganization], caches: incoming
        )

        XCTAssertEqual(next.properties, [newProperty])
        XCTAssertEqual(next.organizations, [incomingOrganization])
        XCTAssertEqual(next.sessionIndex, current.sessionIndex)
        XCTAssertEqual(next.drafts, current.drafts)
        XCTAssertEqual(next.pending, current.pending)
        XCTAssertEqual(next.meta, incoming.meta)
    }

    func testFullRefreshReplacesSessionDraftAndPendingCaches() {
        let propertyID = UUID()
        let oldSession = Session(propertyID: propertyID, status: .draft)
        let current = HubBackingState(
            properties: [], organizations: [],
            sessionIndex: [propertyID: [oldSession]],
            drafts: [propertyID: oldSession],
            pending: [propertyID: oldSession],
            meta: [propertyID: meta("old")]
        )
        let incoming = HubCachePayload(
            sessionIndex: [propertyID: []], drafts: [:], pending: [:],
            meta: [propertyID: meta("new")], includesSessionDetails: true
        )

        let next = HubCacheStateReducer().reduce(
            current: current, properties: [], organizations: [], caches: incoming
        )

        XCTAssertEqual(next.sessionIndex, incoming.sessionIndex)
        XCTAssertTrue(next.drafts.isEmpty)
        XCTAssertTrue(next.pending.isEmpty)
        XCTAssertEqual(next.meta, incoming.meta)
    }
}
