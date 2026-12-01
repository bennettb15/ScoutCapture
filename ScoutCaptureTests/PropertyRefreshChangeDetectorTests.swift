import XCTest
@testable import ScoutCapture

final class PropertyRefreshChangeDetectorTests: XCTestCase {
    private func property(
        id: UUID = UUID(), name: String = "Test",
        archived: Bool = false,
        createdAt: TimeInterval = 1,
        updatedAt: TimeInterval = 1
    ) -> Property {
        Property(
            id: id, name: name, isArchived: archived,
            createdAt: Date(timeIntervalSince1970: createdAt),
            updatedAt: Date(timeIntervalSince1970: updatedAt)
        )
    }

    private func meta(_ value: String) -> HubPropertyMeta {
        HubPropertyMeta(
            clientLine: value, addressLine: nil,
            normalizedNameToken: value, normalizedClientToken: value,
            normalizedOrganizationToken: "", normalizedAddressToken: ""
        )
    }

    private func caches(
        sessionIndex: [UUID: [Session]] = [:],
        drafts: [UUID: Session] = [:],
        pending: [UUID: Session] = [:],
        meta: [UUID: HubPropertyMeta] = [:],
        includesSessionDetails: Bool = false
    ) -> HubCachePayload {
        HubCachePayload(
            sessionIndex: sessionIndex, drafts: drafts, pending: pending,
            meta: meta, includesSessionDetails: includesSessionDetails
        )
    }

    private func changed(
        current: [Property], incoming: [Property],
        currentOrganizations: [Organization] = [],
        incomingOrganizations: [Organization] = [],
        currentCaches: HubCachePayload = HubCachePayload(
            sessionIndex: [:], drafts: [:], pending: [:], meta: [:],
            includesSessionDetails: true
        ),
        incomingCaches: HubCachePayload = HubCachePayload(
            sessionIndex: [:], drafts: [:], pending: [:], meta: [:],
            includesSessionDetails: false
        )
    ) -> Bool {
        PropertyRefreshChangeDetector().hasChanges(
            currentProperties: current,
            incomingProperties: incoming,
            currentOrganizations: currentOrganizations,
            incomingOrganizations: incomingOrganizations,
            currentCaches: currentCaches,
            incomingCaches: incomingCaches
        )
    }

    func testTimestampOnlyDifferenceIsNoOp() {
        let id = UUID()
        let old = property(id: id, createdAt: 1, updatedAt: 1)
        let new = property(id: id, createdAt: 2, updatedAt: 3)
        XCTAssertFalse(changed(current: [old], incoming: [new]))
    }

    func testVisiblePropertyAndArchiveChangesRequireRefresh() {
        let id = UUID()
        let old = property(id: id)
        XCTAssertTrue(changed(current: [old], incoming: [property(id: id, name: "New")]))
        XCTAssertTrue(changed(current: [old], incoming: [property(id: id, archived: true)]))
    }

    func testMetadataOnlyRefreshIgnoresMissingSessionDetails() {
        let id = UUID()
        let item = property(id: id)
        let draft = Session(propertyID: id, status: .draft)
        let currentCache = caches(
            sessionIndex: [id: [draft]], drafts: [id: draft], pending: [id: draft],
            meta: [id: meta("same")], includesSessionDetails: true
        )
        let incomingCache = caches(meta: [id: meta("same")])

        XCTAssertFalse(changed(
            current: [item], incoming: [item],
            currentCaches: currentCache, incomingCaches: incomingCache
        ))
    }

    func testFullRefreshChecksSessionDetails() {
        let id = UUID()
        let item = property(id: id)
        let draft = Session(propertyID: id, status: .draft)
        let currentCache = caches(
            sessionIndex: [id: [draft]], drafts: [id: draft],
            includesSessionDetails: true
        )
        let incomingCache = caches(includesSessionDetails: true)

        XCTAssertTrue(changed(
            current: [item], incoming: [item],
            currentCaches: currentCache, incomingCaches: incomingCache
        ))
    }

    func testOrganizationOrMetadataChangeRequiresRefresh() {
        let id = UUID()
        let item = property(id: id)
        let orgID = UUID()
        XCTAssertTrue(changed(
            current: [item], incoming: [item],
            currentOrganizations: [Organization(id: orgID, name: "Old")],
            incomingOrganizations: [Organization(id: orgID, name: "New")]
        ))
        XCTAssertTrue(changed(
            current: [item], incoming: [item],
            currentCaches: caches(meta: [id: meta("old")]),
            incomingCaches: caches(meta: [id: meta("new")])
        ))
    }
}
