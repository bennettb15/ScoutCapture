import XCTest
@testable import ScoutCapture

private final class RecordingLocalDataLifecycle: LocalDataLifecycleManaging {
    private(set) var resetCount = 0
    private(set) var shutdownCount = 0

    func wipeAllLocalData() throws { resetCount += 1 }
    func shutdown() { shutdownCount += 1 }
}

@MainActor
final class LocalDataLifecycleTests: XCTestCase {
    func testDiagnosticResetAndShutdownUseInjectedLifecycleWithoutWipingStore() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("LocalDataLifecycle-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "LocalDataLifecycle-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let store = LocalStore(testStorageRootURL: root)
        let property = try store.createProperty(Property(orgId: UUID(), name: "Retained Fixture"))
        let lifecycle = RecordingLocalDataLifecycle()
        let app = AppState(
            localStore: store, userDefaults: defaults,
            localDataLifecycle: lifecycle, environment: [:], disableCloudBackupForTests: true
        )

        app.nuclearResetLocalOnly()
        app.shutdown()

        XCTAssertEqual(lifecycle.resetCount, 1)
        XCTAssertEqual(lifecycle.shutdownCount, 1)
        XCTAssertEqual(try store.fetchProperties().map(\.id), [property.id])
    }
}
