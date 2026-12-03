import Foundation

/// Stores the user's completion intent so upload can resume after interruption.
protocol FastRuntimeCompletionMarkerStoring: Sendable {
    func exists(at root: URL) -> Bool
    func loadDate(at root: URL) -> Date?
    func saveDate(_ date: Date, at root: URL)
}

struct FileFastRuntimeCompletionMarkerStore: FastRuntimeCompletionMarkerStoring {
    func exists(at root: URL) -> Bool {
        FileManager.default.fileExists(atPath: markerURL(root: root).path)
    }

    func loadDate(at root: URL) -> Date? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: markerURL(root: root)) else { return nil }
        return try? decoder.decode(Date.self, from: data)
    }

    func saveDate(_ date: Date, at root: URL) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(date) {
            try? data.write(to: markerURL(root: root), options: .atomic)
        }
    }

    private func markerURL(root: URL) -> URL {
        root.appendingPathComponent("Metadata", isDirectory: true)
            .appendingPathComponent("complete-requested-at.json", isDirectory: false)
    }
}
