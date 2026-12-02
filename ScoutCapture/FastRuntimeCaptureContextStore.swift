import Foundation

/// Persists the context needed to resume fast capture after an interrupted session.
protocol FastRuntimeCaptureContextStoring {
    func prepare(at root: URL, context: ActiveCaptureContext) throws
    func loadTempContexts(at root: URL) -> [ActiveCaptureContext]
    func countContextFiles(at root: URL) -> Int
}

struct FileFastRuntimeCaptureContextStore: FastRuntimeCaptureContextStoring {
    var fileManager: FileManager = .default

    func prepare(at root: URL, context: ActiveCaptureContext) throws {
        let originals = root.appendingPathComponent("Originals", isDirectory: true)
        let stamped = root.appendingPathComponent("Stamped", isDirectory: true)
        let metadata = root.appendingPathComponent("Metadata", isDirectory: true)
        try fileManager.createDirectory(at: originals, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: stamped, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: metadata, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(context)
        try data.write(to: metadata.appendingPathComponent("active-capture-context.json"), options: .atomic)
    }

    func loadTempContexts(at root: URL) -> [ActiveCaptureContext] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return contextURLs(at: root).compactMap { url in
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? decoder.decode(ActiveCaptureContext.self, from: data)
        }
    }

    func countContextFiles(at root: URL) -> Int {
        contextURLs(at: root).count
    }

    private func contextURLs(at root: URL) -> [URL] {
        guard let enumerator = fileManager.enumerator(
            at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]
        ) else { return [] }
        var urls: [URL] = []
        for case let url as URL in enumerator where url.lastPathComponent == "active-capture-context.json" {
            urls.append(url)
        }
        return urls
    }
}
