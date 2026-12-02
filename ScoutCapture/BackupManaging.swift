import Combine
import Foundation

/// The app's backup controls can use another implementation without changing AppState.
protocol BackupManaging: AnyObject {
    var status: CloudBackupStatus { get }
    var statusPublisher: AnyPublisher<CloudBackupStatus, Never> { get }

    func refreshStatus()
    func markDataChanged(scheduleBackupAfter delay: TimeInterval)
    func scheduleAutomaticBackup(after delay: TimeInterval)
    func shutdown()
    func backupNow()
    func setCaptureModeActive(_ active: Bool)
    func restoreLatestBackup(mode: CloudBackupRestoreMode) throws -> UUID?
}

extension CloudBackupManager: BackupManaging {
    var statusPublisher: AnyPublisher<CloudBackupStatus, Never> {
        $status.eraseToAnyPublisher()
    }
}
