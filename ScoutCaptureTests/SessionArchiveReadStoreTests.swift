import XCTest
@testable import ScoutCapture

private struct AlternateSessionArchiveReader: SessionArchiveReading {
    let summary: SessionArchiveSummaryRecord

    func fetchSessionArchiveSummaries() throws -> [SessionArchiveSummaryRecord] {
        [summary]
    }

    func sessionArchivePackageAvailability(
        propertyID: UUID, sessionID: UUID, requireDelivered: Bool, expectedDeviceID: String?
    ) throws -> SessionArchivePackageAvailabilityRecord {
        SessionArchivePackageAvailabilityRecord(
            available: false, pathExists: false, checksumVerified: false,
            archivePath: nil, originatingDeviceID: nil, reason: "alternate_store"
        )
    }

    func missingOriginalArchiveProvenance(
        propertyID: UUID, sessionID: UUID, originalFilename: String?, originalRelativePath: String?
    ) -> MissingOriginalArchiveProvenanceRecord {
        MissingOriginalArchiveProvenanceRecord(
            snapshotExists: false, snapshotCount: 0,
            latestSnapshotDate: nil, payloadOriginalsCandidateHit: false
        )
    }
}

@MainActor
final class SessionArchiveReadStoreTests: XCTestCase {
    func testAppStateReadsArchiveSummariesFromInjectedReader() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCapture-ArchiveReader-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let defaultsName = "ScoutCapture-ArchiveReader-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: defaultsName))
        defer { defaults.removePersistentDomain(forName: defaultsName) }
        let localStore = LocalStore(testStorageRootURL: root)
        let summary = SessionArchiveSummaryRecord(
            id: "alternate-archive", propertyID: UUID(), sessionID: UUID(),
            snapshotName: "alternate-snapshot", createdAt: Date(timeIntervalSince1970: 0),
            trigger: "test", clientNameAtCapture: nil, orgNameAtCapture: nil,
            propertyNameAtCapture: nil, propertyAddressAtCapture: nil,
            isSealedCheckpoint: true, isDeliveredCheckpoint: false,
            fileCount: 0, totalBytes: 0
        )
        let appState = AppState(
            localStore: localStore,
            userDefaults: defaults,
            sessionArchiveReader: AlternateSessionArchiveReader(summary: summary),
            disableCloudBackupForTests: true
        )

        XCTAssertTrue(try localStore.fetchSessionArchiveSummaries().isEmpty)
        XCTAssertEqual(appState.sessionArchiveSummaries().map(\.id), ["alternate-archive"])
    }
}
