import Foundation

/// Reads the raw session metadata used to build cloud snapshot packages.
protocol SnapshotSessionFileReading {
    func loadIfPresent(at url: URL) -> Data?
}

struct LocalSnapshotSessionFileReader: SnapshotSessionFileReading {
    var fileManager: FileManager = .default

    func loadIfPresent(at url: URL) -> Data? {
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        return try? Data(contentsOf: url)
    }
}
