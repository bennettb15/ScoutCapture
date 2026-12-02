import XCTest
@testable import ScoutCapture

private final class FakeConnectivityMonitor: ConnectivityMonitoring {
    private var onChange: (@Sendable (Bool) -> Void)?
    private(set) var started = false
    private(set) var cancelled = false

    func start(onChange: @escaping @Sendable (Bool) -> Void) {
        started = true
        self.onChange = onChange
    }

    func emit(_ available: Bool) {
        onChange?(available)
    }

    func cancel() {
        cancelled = true
    }
}

@MainActor
final class ConnectivityMonitoringTests: XCTestCase {
    func testInjectedMonitorUpdatesAppConnectivityWithoutNetworkFramework() async throws {
        let suite = "ConnectivityMonitoring-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let monitor = FakeConnectivityMonitor()
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults,
            connectivityMonitor: monitor,
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        XCTAssertTrue(monitor.started)
        monitor.emit(false)
        try await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertFalse(app.isNetworkAvailable)
        monitor.emit(true)
        try await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertTrue(app.isNetworkAvailable)
    }
}
