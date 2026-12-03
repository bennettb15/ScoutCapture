import XCTest
@testable import ScoutCapture

@MainActor
final class FastRuntimeClaimTransferMarkerStoreTests: XCTestCase {
    func testMarkAndClearTransferredDraft() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FastClaimTransfer-\(UUID().uuidString)", isDirectory: true)
        let metadata = root.appendingPathComponent("Metadata", isDirectory: true)
        try FileManager.default.createDirectory(at: metadata, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = FileFastRuntimeClaimTransferMarkerStore()
        let marker = metadata.appendingPathComponent("claim-transferred")

        XCTAssertFalse(store.exists(at: root.path))
        try store.mark(at: root)
        XCTAssertTrue(store.exists(at: root.path))
        let timestamp = try String(contentsOf: marker, encoding: .utf8)
        XCTAssertNotNil(ISO8601DateFormatter().date(from: timestamp))
        try store.clear(at: root)
        XCTAssertFalse(store.exists(at: root.path))
    }

    func testAppStateSuppliesInjectedMarkerStore() {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InjectedClaimTransfer-\(UUID().uuidString)", isDirectory: true)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            fastRuntimeClaimTransferMarkerStore: FileFastRuntimeClaimTransferMarkerStore(),
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertFalse(app.makeFastRuntimeClaimTransferMarkerStore().exists(at: root.path))
    }
}
