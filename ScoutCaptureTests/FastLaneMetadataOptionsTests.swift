import XCTest
@testable import ScoutCapture

private final class RecordingBuildingOptionStore: FastLaneBuildingOptionStoring {
    var saved: [String] = []
    func load() -> [String]? { saved }
    func save(_ options: [String]) { saved = options }
}

private final class RecordingTradeOptionStore: FastLaneTradeOptionStoring {
    var saved: [String] = []
    func load() -> [String]? { saved }
    func save(_ options: [String]) { saved = options }
}

@MainActor
final class FastLaneMetadataOptionsTests: XCTestCase {
    func testBuildingSelectionFallsBackToFirstSavedCode() {
        let store = RecordingBuildingOptionStore()
        var selected = "B9"

        FastLaneMetadataOptions.persistBuildingOptions(
            ["  B1  ", "B2"], selectedBuilding: &selected, store: store
        )

        XCTAssertEqual(store.saved, ["B1", "B2"])
        XCTAssertEqual(selected, "B1")
    }

    func testTradeOptionsDeduplicateAndPreservePreferredCustomLabel() {
        let store = RecordingTradeOptionStore()
        var options = [" masonry ", "MASONRY", "Custom Trade"]
        var selected = "custom   trade"

        FastLaneMetadataOptions.persistTradeOptions(&options, selectedTrade: &selected, store: store)

        XCTAssertEqual(options, ["Masonry", "Custom Trade"])
        XCTAssertEqual(selected, "Custom Trade")
        XCTAssertEqual(store.saved, options)
    }
}
