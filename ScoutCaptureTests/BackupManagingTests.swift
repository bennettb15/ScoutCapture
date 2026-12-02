import Combine
import XCTest
@testable import ScoutCapture

private final class FakeBackupManager: BackupManaging {
    let status = CloudBackupStatus(
        state: .unavailable, isRunning: false, lastSuccessfulBackupAt: nil,
        lastFailureMessage: nil, iCloudAvailable: false, hasBackup: false,
        progressPhase: nil, progressCompleted: nil, progressTotal: nil,
        snapshotFileCount: nil, snapshotByteCount: nil,
        lastRunChangedCount: nil, lastRunUnchangedCount: nil,
        lastRunChangedByteCount: nil, lastRunAddedCount: nil,
        lastRunUpdatedCount: nil, lastRunSourceFileCount: nil,
        lastRunPrunedCount: nil, lastRunNewBlobsWrittenCount: nil,
        lastRunReusedBlobsReferencedCount: nil,
        lastRunBlobBytesWritten: nil, lastRunBlobBytesReused: nil,
        lastRunChangedPathsSample: nil, lastRunPrunedPathsSample: nil,
        safetyPauseUntil: nil, safetyPauseReason: nil
    )
    private lazy var subject = CurrentValueSubject<CloudBackupStatus, Never>(status)
    var statusPublisher: AnyPublisher<CloudBackupStatus, Never> { subject.eraseToAnyPublisher() }
    private(set) var refreshCount = 0
    private(set) var backupNowCount = 0

    func refreshStatus() { refreshCount += 1 }
    func markDataChanged(scheduleBackupAfter delay: TimeInterval) {}
    func scheduleAutomaticBackup(after delay: TimeInterval) {}
    func shutdown() {}
    func backupNow() { backupNowCount += 1 }
    func setCaptureModeActive(_ active: Bool) {}
    func restoreLatestBackup(mode: CloudBackupRestoreMode) throws -> UUID? { nil }
}

@MainActor
final class BackupManagingTests: XCTestCase {
    func testAppStateUsesInjectedBackupManagerWithoutCloudService() throws {
        let suite = "BackupManaging-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let manager = FakeBackupManager()
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults,
            backupManager: manager,
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertEqual(app.cloudBackupStatus, manager.status)
        let initialRefreshCount = manager.refreshCount
        app.refreshBackupStatus()
        app.backupNow()
        XCTAssertEqual(manager.refreshCount, initialRefreshCount + 1)
        XCTAssertEqual(manager.backupNowCount, 1)
    }
}
