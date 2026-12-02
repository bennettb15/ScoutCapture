import XCTest
@testable import ScoutCapture

@MainActor
final class FastLaneLocalImagePathResolverTests: XCTestCase {
    private func fixture() throws -> (URL, LocalStore, UUID, UUID, UUID) {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("LocalImagePathResolver-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = LocalStore(testStorageRootURL: root)
        let orgID = UUID()
        _ = try store.createOrganization(Organization(id: orgID, name: "Path Test"))
        let property = try store.createProperty(Property(
            orgId: orgID, folderId: "path-test", name: "Path Test", address: "100 Test Way"
        ))
        let current = try store.upsertSession(Session(propertyID: property.id, status: .draft))
        let previous = try store.upsertSession(Session(
            propertyID: property.id,
            startedAt: Date(timeIntervalSinceReferenceDate: 10),
            status: .completed
        ))
        try store.ensureSessionFileStorage(propertyID: property.id, sessionID: current.id)
        try store.ensureSessionFileStorage(propertyID: property.id, sessionID: previous.id)
        return (root, store, property.id, current.id, previous.id)
    }

    func testKeepsReadableDirectPathAndFindsCurrentRelativePath() throws {
        let (root, store, propertyID, currentID, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = store.originalsFolderURL(propertyID: propertyID, sessionID: currentID)
            .appendingPathComponent("current.jpg")
        try Data([1, 2, 3]).write(to: original)
        let resolver = LocalFastLaneImagePathResolver()
        XCTAssertEqual(resolver.resolve(
            original.path, propertyID: propertyID, currentSessionID: currentID,
            sources: FastLaneImagePathSources(
                sessions: LocalSessionCatalogReader(store: store),
                files: LocalSessionFileLocator(store: store)
            ), indexedPathForFilename: { _ in nil }
        ), original.path)
        XCTAssertEqual(resolver.resolve(
            "Originals/current.jpg", propertyID: propertyID, currentSessionID: currentID,
            sources: FastLaneImagePathSources(
                sessions: LocalSessionCatalogReader(store: store),
                files: LocalSessionFileLocator(store: store)
            ), indexedPathForFilename: { _ in nil }
        ), original.path)
    }

    func testRepairsStaleHistoricalSessionPath() throws {
        let (root, store, propertyID, currentID, previousID) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = store.originalsFolderURL(propertyID: propertyID, sessionID: previousID)
            .appendingPathComponent("historic.jpg")
        try Data([1]).write(to: original)
        let stale = "/old/device/Sessions/\(previousID.uuidString)/Originals/historic.jpg"
        XCTAssertEqual(LocalFastLaneImagePathResolver().resolve(
            stale, propertyID: propertyID, currentSessionID: currentID,
            sources: FastLaneImagePathSources(
                sessions: LocalSessionCatalogReader(store: store),
                files: LocalSessionFileLocator(store: store)
            ), indexedPathForFilename: { _ in nil }
        ), original.path)
    }

    func testUsesIndexedFallbackButRejectsUnreadableFiles() throws {
        let (root, store, propertyID, currentID, _) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let indexed = root.appendingPathComponent("indexed.jpg")
        try Data([1, 2]).write(to: indexed)
        let resolver = LocalFastLaneImagePathResolver()
        XCTAssertEqual(resolver.resolve(
            "/missing/indexed.jpg", propertyID: propertyID, currentSessionID: currentID,
            sources: FastLaneImagePathSources(
                sessions: LocalSessionCatalogReader(store: store),
                files: LocalSessionFileLocator(store: store)
            ), indexedPathForFilename: { $0 == "indexed.jpg" ? indexed.path : nil }
        ), indexed.path)
        try Data().write(to: indexed)
        XCTAssertNil(resolver.resolve(
            "/missing/indexed.jpg", propertyID: propertyID, currentSessionID: currentID,
            sources: FastLaneImagePathSources(
                sessions: LocalSessionCatalogReader(store: store),
                files: LocalSessionFileLocator(store: store)
            ), indexedPathForFilename: { _ in indexed.path }
        ))
        XCTAssertNil(resolver.resolve(
            "  ", propertyID: propertyID, currentSessionID: currentID,
            sources: FastLaneImagePathSources(
                sessions: LocalSessionCatalogReader(store: store),
                files: LocalSessionFileLocator(store: store)
            ), indexedPathForFilename: { _ in indexed.path }
        ))
    }
}
