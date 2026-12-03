import Foundation

/// Copies source photos into a session export while preserving their file dates.
protocol SessionExportOriginalFileStaging {
    func stage(_ originals: [SessionExportOriginalFile], in exportRoot: URL) throws -> Set<String>
    func stageGalleryCopies(_ originals: [SessionExportOriginalFile], originalsRoot: URL, stampedRoot: URL) throws
}

struct LocalSessionExportOriginalFileStager: SessionExportOriginalFileStaging {
    func stage(_ originals: [SessionExportOriginalFile], in exportRoot: URL) throws -> Set<String> {
        let fileManager = FileManager.default
        let originalsRoot = exportRoot.appendingPathComponent("Originals", isDirectory: true)
        try fileManager.createDirectory(at: originalsRoot, withIntermediateDirectories: true)
        var paths: Set<String> = ["Originals/"]
        for original in originals {
            let data = try Data(contentsOf: original.sourceURL)
            let attributes = try? fileManager.attributesOfItem(atPath: original.sourceURL.path)
            let modifiedAt = (attributes?[.modificationDate] as? Date) ?? (attributes?[.creationDate] as? Date)
            let destination = originalsRoot.appendingPathComponent(original.filename)
            try data.write(to: destination, options: .atomic)
            if let modifiedAt {
                try? fileManager.setAttributes([.modificationDate: modifiedAt], ofItemAtPath: destination.path)
            }
            paths.insert("Originals/\(original.filename)")
        }
        return paths
    }

    func stageGalleryCopies(_ originals: [SessionExportOriginalFile], originalsRoot: URL, stampedRoot: URL) throws {
        for original in originals {
            let data = try Data(contentsOf: original.sourceURL)
            try data.write(to: originalsRoot.appendingPathComponent(original.filename), options: .atomic)
            try data.write(to: stampedRoot.appendingPathComponent(original.filename), options: .atomic)
        }
    }
}
