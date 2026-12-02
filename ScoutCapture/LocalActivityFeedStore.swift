import Foundation

/// Stores the local activity feed's encoded cache without fixing its storage provider.
protocol LocalActivityFeedStoring {
    func load() -> Data?
    func save(_ data: Data)
}

struct UserDefaultsLocalActivityFeedStore: LocalActivityFeedStoring {
    let userDefaults: UserDefaults
    private let key = "scoutcapture.localActivityFeed.v1"

    func load() -> Data? {
        userDefaults.data(forKey: key)
    }

    func save(_ data: Data) {
        userDefaults.set(data, forKey: key)
    }
}
