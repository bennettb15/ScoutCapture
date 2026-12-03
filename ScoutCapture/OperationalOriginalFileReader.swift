import Foundation

/// Reads saved originals for an operational media upload or retry.
protocol OperationalOriginalFileReading {
    func exists(at url: URL) -> Bool
    func byteSizeIfPresent(at url: URL) -> Int64?
    func loadMapped(at url: URL) throws -> Data
}

struct LocalOperationalOriginalFileReader: OperationalOriginalFileReading {
    var fileManager: FileManager = .default

    func exists(at url: URL) -> Bool {
        fileManager.fileExists(atPath: url.path)
    }

    func byteSizeIfPresent(at url: URL) -> Int64? {
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber else { return nil }
        return size.int64Value
    }

    func loadMapped(at url: URL) throws -> Data {
        try Data(contentsOf: url, options: [.mappedIfSafe])
    }
}
