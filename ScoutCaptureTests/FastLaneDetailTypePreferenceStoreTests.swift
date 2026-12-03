import XCTest
@testable import ScoutCapture

@MainActor
final class FastLaneDetailTypePreferenceStoreTests: XCTestCase {
    func testLegacyDetailTypesAndSelectionSurvivePreferenceBoundary() throws {
        let suite = "ScoutCapture.DetailTypeTest.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data("invalid".utf8), forKey: "scout.detailTypes.residential.interior.list.v1")
        defaults.set(try JSONEncoder().encode(["Overview", "Custom Room"]),
                     forKey: "scout.detailTypes.interior.list.v2")
        defaults.set("Custom Room", forKey: "scout.detailTypes.interior.selected.v2")
        let model = FastLaneDetailTypesModel(
            preferences: UserDefaultsFastLaneDetailTypePreferenceStore(defaults: defaults)
        )

        XCTAssertTrue(model.names(for: .interior, profile: .residential).contains("Custom Room"))
        XCTAssertEqual(model.selected(for: .interior, profile: .residential), "Custom Room")
        model.setSelected("Overview", for: .interior, profile: .residential)
        XCTAssertEqual(defaults.string(forKey: "scout.detailTypes.residential.interior.selected.v1"), "Overview")
    }
}
