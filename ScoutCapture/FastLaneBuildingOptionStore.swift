import SwiftUI

/// Stores the editable building list used by fast capture metadata screens.
protocol FastLaneBuildingOptionStoring {
    func load() -> [String]?
    func save(_ options: [String])
}

struct UserDefaultsFastLaneBuildingOptionStore: FastLaneBuildingOptionStoring {
    let defaults: UserDefaults
    private let key = "scout.capture.building.options.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> [String]? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode([String].self, from: data)
    }

    func save(_ options: [String]) {
        guard let data = try? JSONEncoder().encode(options) else { return }
        defaults.set(data, forKey: key)
    }
}

private struct FastLaneBuildingOptionStoreKey: EnvironmentKey {
    static let defaultValue: any FastLaneBuildingOptionStoring = UserDefaultsFastLaneBuildingOptionStore()
}

extension EnvironmentValues {
    var fastLaneBuildingOptionStore: any FastLaneBuildingOptionStoring {
        get { self[FastLaneBuildingOptionStoreKey.self] }
        set { self[FastLaneBuildingOptionStoreKey.self] = newValue }
    }
}
