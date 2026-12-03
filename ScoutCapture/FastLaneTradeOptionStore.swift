import SwiftUI

/// Stores the editable trade list used by fast capture issue screens.
protocol FastLaneTradeOptionStoring {
    func load() -> [String]?
    func save(_ options: [String])
}

struct UserDefaultsFastLaneTradeOptionStore: FastLaneTradeOptionStoring {
    let defaults: UserDefaults
    private let key = "scout.capture.trade.options.v1"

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

private struct FastLaneTradeOptionStoreKey: EnvironmentKey {
    static let defaultValue: any FastLaneTradeOptionStoring = UserDefaultsFastLaneTradeOptionStore()
}

extension EnvironmentValues {
    var fastLaneTradeOptionStore: any FastLaneTradeOptionStoring {
        get { self[FastLaneTradeOptionStoreKey.self] }
        set { self[FastLaneTradeOptionStoreKey.self] = newValue }
    }
}
