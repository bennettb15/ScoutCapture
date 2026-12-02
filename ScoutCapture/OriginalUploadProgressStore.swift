import Foundation

@MainActor
protocol OriginalUploadProgressStoring {
    func data(for propertyID: UUID) -> Data?
    func propertyIDs() -> [UUID]
    func save(_ data: Data, for propertyID: UUID)
    func remove(for propertyID: UUID)
}

@MainActor
struct UserDefaultsOriginalUploadProgressStore: OriginalUploadProgressStoring {
    static let keyPrefix = "scoutcapture.fast-original-upload-progress."

    let userDefaults: UserDefaults

    private func key(for propertyID: UUID) -> String {
        Self.keyPrefix + propertyID.uuidString.lowercased()
    }

    func data(for propertyID: UUID) -> Data? {
        userDefaults.data(forKey: key(for: propertyID))
    }

    func propertyIDs() -> [UUID] {
        userDefaults.dictionaryRepresentation().keys.compactMap { key in
            guard key.hasPrefix(Self.keyPrefix) else { return nil }
            return UUID(uuidString: String(key.dropFirst(Self.keyPrefix.count)))
        }
    }

    func save(_ data: Data, for propertyID: UUID) {
        userDefaults.set(data, forKey: key(for: propertyID))
    }

    func remove(for propertyID: UUID) {
        userDefaults.removeObject(forKey: key(for: propertyID))
    }
}
