import Foundation

/// Owns temporary candidate files used by Local Health's media restoration rehearsal.
protocol PackageCandidateFileStoring {
    func exists(at url: URL) -> Bool
    func loadIfPresent(at url: URL) -> Data?
    func prepareDirectory(at url: URL) throws
    func write(_ data: Data, to url: URL) throws
    func remove(at url: URL) throws
    func contents(at url: URL) -> [String]
}

struct LocalPackageCandidateFileStore: PackageCandidateFileStoring {
    var fileManager: FileManager = .default

    func exists(at url: URL) -> Bool {
        fileManager.fileExists(atPath: url.path)
    }

    func loadIfPresent(at url: URL) -> Data? {
        try? Data(contentsOf: url)
    }

    func prepareDirectory(at url: URL) throws {
        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: [.atomic])
    }

    func remove(at url: URL) throws {
        try fileManager.removeItem(at: url)
    }

    func contents(at url: URL) -> [String] {
        (try? fileManager.contentsOfDirectory(atPath: url.path)) ?? []
    }
}
