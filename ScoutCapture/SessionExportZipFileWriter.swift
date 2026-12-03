import Foundation

enum SessionExportZipFileWriteError: Error {
    case temporaryWriteFailed
    case finalWriteFailed
}

struct SessionExportZipFileWriteReceipt {
    let temporaryURL: URL
    let finalURL: URL
    let temporarySize: Int
    let finalSize: Int
}

/// Writes a completed session ZIP through a checked temporary file before exposing it to sharing.
protocol SessionExportZipFileWriting {
    func write(_ data: Data, filename: String) throws -> SessionExportZipFileWriteReceipt
    func writeAtomically(_ data: Data, filename: String) throws -> URL
}

struct StagedSessionExportZipFileWriter: SessionExportZipFileWriting {
    let directory: URL

    init(directory: URL = FileManager.default.temporaryDirectory) {
        self.directory = directory
    }

    func write(_ data: Data, filename: String) throws -> SessionExportZipFileWriteReceipt {
        let fileManager = FileManager.default
        let finalURL = directory.appendingPathComponent(filename)
        let temporaryURL = directory.appendingPathComponent("\(UUID().uuidString).tmp.zip")
        if fileManager.fileExists(atPath: temporaryURL.path) {
            try fileManager.removeItem(at: temporaryURL)
        }
        if fileManager.fileExists(atPath: finalURL.path) {
            try fileManager.removeItem(at: finalURL)
        }
        try data.write(to: temporaryURL, options: [.atomic])
        let temporarySize = ((try? fileManager.attributesOfItem(atPath: temporaryURL.path)[.size] as? NSNumber) ?? nil)?.intValue ?? 0
        guard fileManager.fileExists(atPath: temporaryURL.path), temporarySize > 0 else {
            throw SessionExportZipFileWriteError.temporaryWriteFailed
        }
        try fileManager.moveItem(at: temporaryURL, to: finalURL)
        let finalSize = ((try? fileManager.attributesOfItem(atPath: finalURL.path)[.size] as? NSNumber) ?? nil)?.intValue ?? 0
        guard fileManager.fileExists(atPath: finalURL.path), finalSize > 0 else {
            throw SessionExportZipFileWriteError.finalWriteFailed
        }
        return SessionExportZipFileWriteReceipt(
            temporaryURL: temporaryURL,
            finalURL: finalURL,
            temporarySize: temporarySize,
            finalSize: finalSize
        )
    }

    func writeAtomically(_ data: Data, filename: String) throws -> URL {
        let fileManager = FileManager.default
        let url = directory.appendingPathComponent(filename)
        if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
        try data.write(to: url, options: .atomic)
        guard fileManager.fileExists(atPath: url.path) else {
            throw SessionExportZipFileWriteError.finalWriteFailed
        }
        return url
    }
}
