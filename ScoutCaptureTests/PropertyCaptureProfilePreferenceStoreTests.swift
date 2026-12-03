import XCTest
@testable import ScoutCapture

private final class RecordingCaptureProfilePreferenceStore: PropertyCaptureProfilePreferenceStoring {
    var stored: [UUID: CaptureProfile] = [:]
    private(set) var saves: [(UUID, CaptureProfile)] = []

    func profile(for propertyID: UUID) -> CaptureProfile? { stored[propertyID] }

    func saveProfile(_ profile: CaptureProfile, for propertyID: UUID) {
        stored[propertyID] = profile
        saves.append((propertyID, profile))
    }
}

@MainActor
final class PropertyCaptureProfilePreferenceStoreTests: XCTestCase {
    func testDefaultAdapterPreservesExistingPropertyKey() throws {
        let suite = "CaptureProfilePreference-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let propertyID = UUID()
        let key = "scout.captureProfile.property.\(propertyID.uuidString)"
        let store = UserDefaultsPropertyCaptureProfilePreferenceStore(userDefaults: defaults)

        defaults.set(CaptureProfile.residential.rawValue, forKey: key)
        XCTAssertEqual(store.profile(for: propertyID), .residential)
        store.saveProfile(.commercial, for: propertyID)
        XCTAssertEqual(defaults.string(forKey: key), CaptureProfile.commercial.rawValue)
        defaults.set("unknown-profile", forKey: key)
        XCTAssertNil(store.profile(for: propertyID))
    }

    func testCameraUsesInjectedPreferenceStore() throws {
        let suite = "CaptureProfilePreference-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let fake = RecordingCaptureProfilePreferenceStore()
        let propertyID = UUID()
        fake.stored[propertyID] = .commercial
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            propertyCaptureProfilePreferenceStore: fake,
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertEqual(app.cameraPropertyCaptureProfilePreference(for: propertyID), .commercial)
        app.cameraSavePropertyCaptureProfilePreference(.residential, for: propertyID)
        XCTAssertEqual(fake.saves.count, 1)
        XCTAssertEqual(fake.saves.first?.0, propertyID)
        XCTAssertEqual(fake.saves.first?.1, .residential)
        XCTAssertEqual(app.cameraPropertyCaptureProfilePreference(for: propertyID), .residential)
    }
}
