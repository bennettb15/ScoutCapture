import XCTest
@testable import ScoutCapture

@MainActor
final class FastRuntimeCompletionMarkerStoreTests: XCTestCase {
    func testDateRoundTripAndCorruptMarkerRecovery() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FastCompletionMarker-\(UUID().uuidString)", isDirectory: true)
        let metadata = root.appendingPathComponent("Metadata", isDirectory: true)
        try FileManager.default.createDirectory(at: metadata, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let marker = metadata.appendingPathComponent("complete-requested-at.json")
        let store = FileFastRuntimeCompletionMarkerStore()
        let requestedAt = Date(timeIntervalSince1970: 1_700_000_000)

        XCTAssertFalse(store.exists(at: root))
        XCTAssertNil(store.loadDate(at: root))
        store.saveDate(requestedAt, at: root)
        XCTAssertTrue(store.exists(at: root))
        XCTAssertEqual(store.loadDate(at: root), requestedAt)

        try Data("not json".utf8).write(to: marker, options: .atomic)
        XCTAssertTrue(store.exists(at: root))
        XCTAssertNil(store.loadDate(at: root))
        store.saveDate(requestedAt, at: root)
        XCTAssertEqual(store.loadDate(at: root), requestedAt)
    }

    func testAppStateSuppliesInjectedMarkerStore() {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InjectedCompletionMarker-\(UUID().uuidString)", isDirectory: true)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            fastRuntimeCompletionMarkerStore: FileFastRuntimeCompletionMarkerStore(),
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertFalse(app.makeFastRuntimeCompletionMarkerStore().exists(at: root))
    }
}
