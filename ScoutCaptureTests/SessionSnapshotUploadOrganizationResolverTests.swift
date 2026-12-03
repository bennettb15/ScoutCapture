import Foundation
import XCTest
@testable import ScoutCapture

private final class SnapshotOrganizationMetadataReader: SessionMetadataReading {
    var metadata: SessionMetadata?
    var shouldThrow = false
    private(set) var reads = 0

    func loadSessionMetadata(
        propertyID: UUID, sessionID: UUID, observations: [Observation]?
    ) throws -> SessionMetadata {
        reads += 1
        if shouldThrow || metadata == nil { throw NSError(domain: "SnapshotOrganizationTest", code: 1) }
        return metadata!
    }

    func fetchSessionMetadataIDs(propertyID: UUID) throws -> [UUID] { [] }
}

private final class SnapshotOrganizationPropertyCache: PropertyCacheStoring {
    var properties: [Property] = []
    var shouldThrow = false
    private(set) var reads = 0

    func fetchProperties() throws -> [Property] {
        reads += 1
        if shouldThrow { throw NSError(domain: "SnapshotOrganizationTest", code: 2) }
        return properties
    }

    func fetchOrganizations() throws -> [Organization] { [] }
    func fetchHubIndex(downloadTimeout: TimeInterval) throws -> PropertyCacheSnapshot? { nil }
    func fetchLocalHubIndex() throws -> PropertyCacheSnapshot? { nil }
    func replace(properties: [Property], organizations: [Organization]) throws {}
    func fingerprint() -> String { "" }
}

final class SessionSnapshotUploadOrganizationResolverTests: XCTestCase {
    private func metadata(for session: Session, orgID: UUID?) -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12, propertyID: session.propertyID, sessionID: session.id,
            orgID: orgID, propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: nil, status: .draft,
            isBaselineSession: false, exportedAt: nil, appVersion: "2.0",
            deviceModel: "Test", osVersion: "Test", shots: [], issues: []
        )
    }

    func testSavedSessionOrganizationTakesPrecedenceOverPropertyCache() {
        let session = Session(propertyID: UUID())
        let savedOrgID = UUID()
        let reader = SnapshotOrganizationMetadataReader()
        reader.metadata = metadata(for: session, orgID: savedOrgID)
        let cache = SnapshotOrganizationPropertyCache()
        cache.properties = [Property(id: session.propertyID, orgId: UUID(), name: "Property")]

        let resolved = SessionSnapshotUploadOrganizationResolver(
            metadataReader: reader, propertyCacheStore: cache
        ).organizationID(for: session)

        XCTAssertEqual(resolved, savedOrgID)
        XCTAssertEqual(reader.reads, 1)
        XCTAssertEqual(cache.reads, 0)
    }

    func testPropertyCacheFallbackUsesOnlyMatchingPropertyWhenMetadataHasNoOrganization() {
        let session = Session(propertyID: UUID())
        let cachedOrgID = UUID()
        let reader = SnapshotOrganizationMetadataReader()
        reader.metadata = metadata(for: session, orgID: nil)
        let cache = SnapshotOrganizationPropertyCache()
        cache.properties = [
            Property(orgId: UUID(), name: "Other"),
            Property(id: session.propertyID, orgId: cachedOrgID, name: "Target")
        ]

        XCTAssertEqual(SessionSnapshotUploadOrganizationResolver(
            metadataReader: reader, propertyCacheStore: cache
        ).organizationID(for: session), cachedOrgID)
        XCTAssertEqual(cache.reads, 1)
    }

    func testUnreadableMetadataFallsBackAndUnavailableSourcesReturnNil() {
        let session = Session(propertyID: UUID())
        let cachedOrgID = UUID()
        let reader = SnapshotOrganizationMetadataReader()
        reader.shouldThrow = true
        let cache = SnapshotOrganizationPropertyCache()
        cache.properties = [Property(id: session.propertyID, orgId: cachedOrgID, name: "Target")]
        let resolver = SessionSnapshotUploadOrganizationResolver(
            metadataReader: reader, propertyCacheStore: cache
        )

        XCTAssertEqual(resolver.organizationID(for: session), cachedOrgID)
        cache.shouldThrow = true
        XCTAssertNil(resolver.organizationID(for: session))
    }
}
