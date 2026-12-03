import Foundation

struct FastRuntimeOriginalFileInfo: Sendable {
    let exists: Bool
    let byteSize: Int?
}

/// Persists a fast capture's original and local shot index before cloud upload.
protocol FastRuntimeCaptureRecordStoring: Sendable {
    func writeOriginal(_ data: Data, to url: URL) throws
    func loadShotsForAppend(at url: URL) throws -> [FastRuntimeShotRecord]
    func saveShots(_ shots: [FastRuntimeShotRecord], at url: URL) throws
    func loadShotsForCheckpoint(at url: URL) throws -> [FastRuntimeShotRecord]
    func copyOriginalIfAbsent(from source: URL, to destination: URL) throws
    func originalFileInfo(at url: URL) -> FastRuntimeOriginalFileInfo
}

struct FileFastRuntimeCaptureRecordStore: FastRuntimeCaptureRecordStoring {
    func writeOriginal(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
    }

    func loadShotsForAppend(at url: URL) throws -> [FastRuntimeShotRecord] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        return (try? decoder.decode([FastRuntimeShotRecord].self, from: data)) ?? []
    }

    func saveShots(_ shots: [FastRuntimeShotRecord], at url: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(shots).write(to: url, options: .atomic)
    }

    func loadShotsForCheckpoint(at url: URL) throws -> [FastRuntimeShotRecord] {
        try decoder.decode([FastRuntimeShotRecord].self, from: Data(contentsOf: url))
    }

    func copyOriginalIfAbsent(from source: URL, to destination: URL) throws {
        guard !FileManager.default.fileExists(atPath: destination.path) else { return }
        try FileManager.default.copyItem(at: source, to: destination)
    }

    func originalFileInfo(at url: URL) -> FastRuntimeOriginalFileInfo {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path) else {
            return FastRuntimeOriginalFileInfo(exists: false, byteSize: nil)
        }
        let byteSize = (try? fileManager.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue
        return FastRuntimeOriginalFileInfo(exists: true, byteSize: byteSize)
    }

    private var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
