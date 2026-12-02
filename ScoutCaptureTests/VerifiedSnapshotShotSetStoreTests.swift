import XCTest
@testable import ScoutCapture

private final class FakeVerifiedSnapshotShotSetStore: VerifiedSnapshotShotSetStoring {
    let shotSet: VerifiedSnapshotShotSet
    private(set) var loadedSessionIDs: [UUID] = []

    init(shotSet: VerifiedSnapshotShotSet) { self.shotSet = shotSet }

    func load(sessionID: UUID) -> VerifiedSnapshotShotSet? {
        loadedSessionIDs.append(sessionID)
        return shotSet
    }

    func save(_ shotSet: VerifiedSnapshotShotSet, sessionID: UUID) {}
}

@MainActor
final class VerifiedSnapshotShotSetStoreTests: XCTestCase {
    func testLegacySavedSetLoadsAndPreservesSnapshotBoundary() throws {
        let suite = "VerifiedSnapshotShotSet-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let sessionID = UUID()
        let includedShotID = UUID()
        let olderShotID = UUID()
        let newerShotID = UUID()
        let generatedAt = Date(timeIntervalSinceReferenceDate: 1000)
        let legacyPayload = VerifiedSnapshotShotSet(generatedAt: generatedAt, shotIDs: [includedShotID])
        defaults.set(try JSONEncoder().encode(legacyPayload),
                     forKey: "verified_snapshot_shot_set_\(sessionID.uuidString)")

        let store = UserDefaultsVerifiedSnapshotShotSetStore(userDefaults: defaults)
        let loaded = try XCTUnwrap(store.load(sessionID: sessionID))
        XCTAssertEqual(loaded, legacyPayload)
        XCTAssertTrue(loaded.allows(shotID: includedShotID, createdAt: nil))
        XCTAssertFalse(loaded.allows(shotID: olderShotID, createdAt: generatedAt))
        XCTAssertFalse(loaded.allows(shotID: olderShotID, createdAt: nil))
        XCTAssertTrue(loaded.allows(shotID: newerShotID, createdAt: generatedAt.addingTimeInterval(1)))

        store.save(loaded, sessionID: sessionID)
        XCTAssertEqual(store.load(sessionID: sessionID), legacyPayload)
        XCTAssertNotNil(defaults.data(forKey: "verified_snapshot_shot_set_\(sessionID.uuidString)"))
    }

    func testInjectedStoreBlocksHistoricalRemoteShot() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("VerifiedShotSet-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "VerifiedShotSetInjection-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let sessionID = UUID()
        let propertyID = UUID()
        let shotID = UUID()
        let fake = FakeVerifiedSnapshotShotSetStore(
            shotSet: VerifiedSnapshotShotSet(
                generatedAt: Date(timeIntervalSince1970: 1_000_000_000), shotIDs: []
            )
        )
        let localStore = LocalStore(testStorageRootURL: root)
        let app = AppState(
            localStore: localStore, userDefaults: defaults,
            verifiedSnapshotShotSetStore: fake, environment: [:], disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let staleRow = """
        [{"id":"\(shotID.uuidString)","property_id":"\(propertyID.uuidString)",
          "session_id":"\(sessionID.uuidString)","created_at":"2001-01-01T00:00:00Z",
          "is_guided":false,"is_flagged":false}]
        """
        XCTAssertEqual(app._debugApplyRemoteShotMetadataJSONForTests(
            staleRow, propertyID: propertyID, sessionID: sessionID
        ), 1)
        XCTAssertEqual(fake.loadedSessionIDs, [sessionID])
        XCTAssertTrue(try localStore.loadSessionMetadata(propertyID: propertyID, sessionID: sessionID).shots.isEmpty)
    }
}
