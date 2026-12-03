import XCTest
@testable import ScoutCapture

private final class RecordingCameraOptionsPreferenceStore: CameraOptionsPreferenceStoring {
    var buildings: [String]?
    var trades: [String]?

    func buildingOptions() -> [String]? { buildings }
    func tradeOptions() -> [String]? { trades }
    func saveBuildingOptions(_ options: [String]) { buildings = options }
    func saveTradeOptions(_ options: [String]) { trades = options }
}

@MainActor
final class CameraOptionsPreferenceStoreTests: XCTestCase {
    func testDefaultAdapterKeepsExistingKeysAndArrayFormat() throws {
        let suite = "CameraOptionsPreferences-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsCameraOptionsPreferenceStore(userDefaults: defaults)

        store.saveBuildingOptions(["B1", "B2"])
        store.saveTradeOptions(["Masonry", "Roofing"])
        XCTAssertEqual(store.buildingOptions(), ["B1", "B2"])
        XCTAssertEqual(store.tradeOptions(), ["Masonry", "Roofing"])
        XCTAssertNotNil(defaults.data(forKey: "scout.capture.building.options.v1"))
        XCTAssertNotNil(defaults.data(forKey: "scout.capture.trade.options.v1"))

        defaults.set(Data("invalid".utf8), forKey: "scout.capture.trade.options.v1")
        XCTAssertNil(store.tradeOptions())
    }

    func testAppStateCameraRoutesThroughInjectedStore() throws {
        let suite = "CameraOptionsPreferences-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let fake = RecordingCameraOptionsPreferenceStore()
        fake.buildings = ["B3"]
        fake.trades = ["Masonry"]
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            cameraOptionsPreferenceStore: fake,
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertEqual(app.cameraSavedBuildingOptions(), ["B3"])
        XCTAssertEqual(app.cameraSavedTradeOptions(), ["Masonry"])
        app.cameraSaveBuildingOptions(["B1", "B2"])
        app.cameraSaveTradeOptions(["Electrical"])
        XCTAssertEqual(fake.buildings, ["B1", "B2"])
        XCTAssertEqual(fake.trades, ["Electrical"])
    }
}
