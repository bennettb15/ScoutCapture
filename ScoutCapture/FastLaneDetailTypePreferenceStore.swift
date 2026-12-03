import Foundation

/// Reads and writes current and legacy detail-type preferences for the camera model.
protocol FastLaneDetailTypePreferenceStoring {
    func data(forKey key: String) -> Data?
    func string(forKey key: String) -> String?
    func bool(forKey key: String) -> Bool
    func set(_ value: Data, forKey key: String)
    func set(_ value: String, forKey key: String)
    func set(_ value: Bool, forKey key: String)
}

struct UserDefaultsFastLaneDetailTypePreferenceStore: FastLaneDetailTypePreferenceStoring {
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func data(forKey key: String) -> Data? { defaults.data(forKey: key) }
    func string(forKey key: String) -> String? { defaults.string(forKey: key) }
    func bool(forKey key: String) -> Bool { defaults.bool(forKey: key) }
    func set(_ value: Data, forKey key: String) { defaults.set(value, forKey: key) }
    func set(_ value: String, forKey key: String) { defaults.set(value, forKey: key) }
    func set(_ value: Bool, forKey key: String) { defaults.set(value, forKey: key) }
}
