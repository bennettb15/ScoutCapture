import Foundation

/// Persists the camera's editable building and trade lists.
protocol CameraOptionsPreferenceStoring {
    func buildingOptions() -> [String]?
    func saveBuildingOptions(_ options: [String])
    func tradeOptions() -> [String]?
    func saveTradeOptions(_ options: [String])
}

struct UserDefaultsCameraOptionsPreferenceStore: CameraOptionsPreferenceStoring {
    let userDefaults: UserDefaults

    private let buildingKey = "scout.capture.building.options.v1"
    private let tradeKey = "scout.capture.trade.options.v1"

    func buildingOptions() -> [String]? { readOptions(forKey: buildingKey) }
    func tradeOptions() -> [String]? { readOptions(forKey: tradeKey) }

    func saveBuildingOptions(_ options: [String]) { saveOptions(options, forKey: buildingKey) }
    func saveTradeOptions(_ options: [String]) { saveOptions(options, forKey: tradeKey) }

    private func readOptions(forKey key: String) -> [String]? {
        guard let data = userDefaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode([String].self, from: data)
    }

    private func saveOptions(_ options: [String], forKey key: String) {
        guard let data = try? JSONEncoder().encode(options) else { return }
        userDefaults.set(data, forKey: key)
    }
}
