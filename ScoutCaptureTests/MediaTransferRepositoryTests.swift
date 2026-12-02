import XCTest
@testable import ScoutCapture

private final class EmptyMediaTestBundle: Bundle {
    override func object(forInfoDictionaryKey key: String) -> Any? { nil }
}

@MainActor
private final class RecordingMediaTransferRepository: MediaTransferRepository {
    private(set) var downloaded: (bucket: String, path: String)?
    let downloadedData = Data("snapshot".utf8)

    func uploadFile(bucket: String, path: String, fileURL: URL, contentType: String, upsert: Bool) async throws {}
    func uploadData(bucket: String, path: String, data: Data, contentType: String, upsert: Bool) async throws {}
    func download(bucket: String, path: String) async throws -> Data {
        downloaded = (bucket, path)
        return downloadedData
    }
    func enqueueBackgroundOriginals(_ uploads: [BackgroundOriginalTransfer]) async throws -> [String] { [] }
    func backgroundOutcome(for key: String) async -> BackgroundOriginalTransferOutcome {
        BackgroundOriginalTransferOutcome(succeeded: false, statusCode: nil, message: nil)
    }
    func clearBackgroundOutcome(for key: String) {}
    func setBackgroundEventsProcessor(_ processor: @escaping @MainActor () async -> Void) {}
}

final class MediaTransferRepositoryTests: XCTestCase {
    @MainActor
    func testMediaRestoreAcceptsInjectedTransferWithoutSupabaseClient() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("MediaRestoreRepositoryTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "MediaRestoreRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "supabase_enabled")
        defaults.set(true, forKey: "media_supabase_upload_enabled")

        let transfer = RecordingMediaTransferRepository()
        let appState = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults, environment: [:],
            bundle: EmptyMediaTestBundle(),
            mediaTransferRepository: transfer,
            disableCloudBackupForTests: true
        )
        defer { appState.shutdown() }
        XCTAssertFalse(appState.supabaseConfiguration.isConfigured)
        let request = FastLaneMediaRestoreRequest(
            propertyID: UUID(), sessionID: UUID(), shotID: UUID(),
            relativePathOverride: nil
        )
        let operationalStarted = await appState.ensureOperationalMediaAvailableForRequests([request])
        let historicalStarted = await appState.ensureFlaggedHistoricalMediaAvailableForRequests([request])
        XCTAssertTrue(operationalStarted)
        XCTAssertTrue(historicalStarted)
    }

    @MainActor
    func testSnapshotDownloadUsesInjectedTransferWithoutSupabaseClient() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("MediaTransferRepositoryTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "MediaTransferRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        defaults.set(false, forKey: "supabase_read_enabled")
        defaults.set(false, forKey: "supabase_property_read_enabled")

        let transfer = RecordingMediaTransferRepository()
        let appState = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            environment: [:],
            mediaTransferRepository: transfer,
            disableCloudBackupForTests: true
        )
        defer { appState.shutdown() }

        let data = try await appState.downloadSessionSnapshotPayload(
            bucket: "scoutcapture-session-snapshots",
            path: "sessions/test/snapshot.json"
        )
        XCTAssertEqual(data, transfer.downloadedData)
        XCTAssertEqual(transfer.downloaded?.bucket, "scoutcapture-session-snapshots")
        XCTAssertEqual(transfer.downloaded?.path, "sessions/test/snapshot.json")
    }
}
