import Foundation

@MainActor
protocol OriginalUploadProgressStoring {
    func progress(for propertyID: UUID) -> OriginalUploadProgressRecord?
    func propertyIDs() -> [UUID]
    func save(_ progress: OriginalUploadProgressRecord)
    func remove(for propertyID: UUID)
}

@MainActor
struct UserDefaultsOriginalUploadProgressStore: OriginalUploadProgressStoring {
    static let keyPrefix = "scoutcapture.fast-original-upload-progress."

    let userDefaults: UserDefaults

    private func key(for propertyID: UUID) -> String {
        Self.keyPrefix + propertyID.uuidString.lowercased()
    }

    func progress(for propertyID: UUID) -> OriginalUploadProgressRecord? {
        guard let data = userDefaults.data(forKey: key(for: propertyID)) else { return nil }
        return try? JSONDecoder().decode(OriginalUploadProgressRecord.self, from: data)
    }

    func propertyIDs() -> [UUID] {
        userDefaults.dictionaryRepresentation().keys.compactMap { key in
            guard key.hasPrefix(Self.keyPrefix) else { return nil }
            return UUID(uuidString: String(key.dropFirst(Self.keyPrefix.count)))
        }
    }

    func save(_ progress: OriginalUploadProgressRecord) {
        guard let data = try? JSONEncoder().encode(progress) else { return }
        userDefaults.set(data, forKey: key(for: progress.propertyID))
    }

    func remove(for propertyID: UUID) {
        userDefaults.removeObject(forKey: key(for: propertyID))
    }
}
