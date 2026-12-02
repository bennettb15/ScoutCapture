import Foundation

/// Tracks recent property use so local media cleanup can spare active work.
protocol PropertyActivationTracking {
    func markActive(propertyID: UUID, at date: Date, retentionWindow: TimeInterval)
    func isRecentlyActive(propertyID: UUID, now: Date, within window: TimeInterval) -> Bool
    func clear()
}

struct UserDefaultsPropertyActivationTracker: PropertyActivationTracking {
    let userDefaults: UserDefaults
    private let key = "scoutcapture.propertyActivationTimestamps.v1"

    func markActive(propertyID: UUID, at date: Date, retentionWindow: TimeInterval) {
        var timestamps = load()
        timestamps[propertyID.uuidString] = date.timeIntervalSince1970
        let cutoff = date.timeIntervalSince1970 - retentionWindow
        userDefaults.set(timestamps.filter { $0.value >= cutoff }, forKey: key)
    }

    func isRecentlyActive(propertyID: UUID, now: Date, within window: TimeInterval) -> Bool {
        guard let timestamp = load()[propertyID.uuidString] else { return false }
        return now.timeIntervalSince1970 - timestamp < window
    }

    func clear() {
        userDefaults.removeObject(forKey: key)
    }

    private func load() -> [String: TimeInterval] {
        guard let raw = userDefaults.dictionary(forKey: key) else { return [:] }
        var mapped: [String: TimeInterval] = [:]
        mapped.reserveCapacity(raw.count)
        for (propertyID, value) in raw {
            if let time = value as? TimeInterval {
                mapped[propertyID] = time
            } else if let number = value as? NSNumber {
                mapped[propertyID] = number.doubleValue
            }
        }
        return mapped
    }
}
