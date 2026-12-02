import XCTest
@testable import ScoutCapture

final class DraftCheckpointFingerprintStoreTests: XCTestCase {
    func testLegacyFingerprintLoadsAndSessionsStayIsolated() throws {
        let suite = "DraftFingerprint-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let firstSession = UUID()
        let secondSession = UUID()
        defaults.set("old-checkpoint", forKey: "scout.draftCheckpoint.v1.\(firstSession.uuidString)")
        let store = UserDefaultsDraftCheckpointFingerprintStore(userDefaults: defaults)

        XCTAssertEqual(store.load(sessionID: firstSession), "old-checkpoint")
        XCTAssertNil(store.load(sessionID: secondSession))
        store.save("new-checkpoint", sessionID: secondSession)
        XCTAssertEqual(store.load(sessionID: firstSession), "old-checkpoint")
        XCTAssertEqual(store.load(sessionID: secondSession), "new-checkpoint")
        XCTAssertEqual(defaults.string(forKey: "scout.draftCheckpoint.v1.\(secondSession.uuidString)"),
                       "new-checkpoint")
    }
}
