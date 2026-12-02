import Foundation

/// Persists the local index used to reopen fast capture drafts.
protocol FastRuntimeDraftIndexStoring {
    func load() -> [UUID: FastRuntimeSavedDraftSummary]
    func save(_ summaries: [FastRuntimeSavedDraftSummary]) throws
    func delete() -> Bool
}

struct FileFastRuntimeDraftIndexStore: FastRuntimeDraftIndexStoring {
    var fileManager: FileManager = .default
    var indexURLOverride: URL? = nil

    func load() -> [UUID: FastRuntimeSavedDraftSummary] {
        do {
            let url = try indexURL()
            guard fileManager.fileExists(atPath: url.path) else { return [:] }
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let summaries = try decoder.decode([FastRuntimeSavedDraftSummary].self, from: data)
            return Dictionary(uniqueKeysWithValues: summaries.map { ($0.propertyID, $0) })
        } catch {
            return [:]
        }
    }

    func save(_ summaries: [FastRuntimeSavedDraftSummary]) throws {
        let url = try indexURL()
        try fileManager.createDirectory(at: url.deletingLastPathComponent(),
                                        withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let sorted = summaries.sorted {
            if $0.updatedAt == $1.updatedAt {
                return $0.propertyID.uuidString < $1.propertyID.uuidString
            }
            return $0.updatedAt > $1.updatedAt
        }
        try encoder.encode(sorted).write(to: url, options: .atomic)
    }

    func delete() -> Bool {
        guard let url = try? indexURL(), fileManager.fileExists(atPath: url.path) else { return false }
        return (try? fileManager.removeItem(at: url)) != nil
    }

    private func indexURL() throws -> URL {
        if let indexURLOverride { return indexURLOverride }
        return try fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                   appropriateFor: nil, create: true)
            .appendingPathComponent("ScoutCaptureFastRuntimeDrafts", isDirectory: true)
            .appendingPathComponent("fast-lane-draft-index.json", isDirectory: false)
    }
}
