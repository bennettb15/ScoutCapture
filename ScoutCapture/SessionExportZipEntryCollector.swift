import Foundation

/// Collects the staged export files and directories into ordered ZIP entries.
protocol SessionExportZipEntryCollecting {
    func entries(in exportRoot: URL) throws -> [StorageRoot.ExportZipEntry]
}

struct LocalSessionExportZipEntryCollector: SessionExportZipEntryCollecting {
    func entries(in exportRoot: URL) throws -> [StorageRoot.ExportZipEntry] {
        try StorageRoot.zipEntriesForExportRoot(exportRoot)
    }
}
