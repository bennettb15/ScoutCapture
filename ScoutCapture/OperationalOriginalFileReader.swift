import Foundation

/// Reads saved originals for an operational media upload or retry.
protocol OperationalOriginalFileReading {
    func exists(at url: URL) -> Bool
    func loadMapped(at url: URL) throws -> Data
}

struct LocalOperationalOriginalFileReader: OperationalOriginalFileReading {
    var fileManager: FileManager = .default

    func exists(at url: URL) -> Bool {
        fileManager.fileExists(atPath: url.path)
    }

    func loadMapped(at url: URL) throws -> Data {
        try Data(contentsOf: url, options: [.mappedIfSafe])
    }
}
