import XCTest
@testable import ScoutCapture

private struct StubPropertyImageIndexer: FastLanePropertyImageIndexing {
    func index(propertyID: UUID, sessionsURL: URL) -> [String: String] {
        ["test.jpg": "/injected/test.jpg"]
    }
}

@MainActor
final class FastLanePropertyImageIndexerTests: XCTestCase {
    func testLocalIndexerFindsReadableOriginalsAndCachedPhotos() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("PropertyImageIndex-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let propertyID = UUID()
        let sessionsURL = root.appendingPathComponent("Sessions", isDirectory: true)
        let originals = sessionsURL.appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("Originals", isDirectory: true)
        let cacheRoot = root.appendingPathComponent("Cache", isDirectory: true)
        let cachedSession = cacheRoot.appendingPathComponent(propertyID.uuidString, isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: cachedSession, withIntermediateDirectories: true)
        let original = originals.appendingPathComponent("Front.JPG")
        let cached = cachedSession.appendingPathComponent("Rear.JPG")
        try Data([1]).write(to: original)
        try Data([2]).write(to: cached)
        try Data().write(to: originals.appendingPathComponent("empty.jpg"))

        let indexed = LocalFastLanePropertyImageIndexer(cacheRootURL: cacheRoot)
            .index(propertyID: propertyID, sessionsURL: sessionsURL)

        XCTAssertEqual(indexed, ["front.jpg": original.path, "rear.jpg": cached.path])
    }

    func testAppStateSuppliesInjectedIndexer() {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("InjectedPropertyImageIndex-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            fastLanePropertyImageIndexer: StubPropertyImageIndexer(),
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertEqual(app.makeFastLanePropertyImageIndexer().index(
            propertyID: UUID(), sessionsURL: root
        ), ["test.jpg": "/injected/test.jpg"])
    }
}
