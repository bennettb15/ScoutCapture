import Foundation

enum SessionExportZipPackageError: Error {
    case temporaryWriteFailed
    case finalWriteFailed
    case endRecordMissing
    case endRecordTruncated
    case integrityFailed
}

struct SessionExportZipPackage {
    let file: SessionExportZipFileWriteReceipt
    let entryPaths: [String]
    let actualPaths: Set<String>
}

/// Composes ZIP collection, encoding, checked writing, inspection, and integrity verification.
protocol SessionExportZipPackaging {
    func package(exportRoot: URL, filename: String, expectedPaths: Set<String>) throws -> SessionExportZipPackage
    func packageGallery(exportRoot: URL, filename: String) throws -> URL
}

struct DefaultSessionExportZipPackager: SessionExportZipPackaging {
    let collector: any SessionExportZipEntryCollecting
    let encoder: any SessionExportZipEncoding
    let writer: any SessionExportZipFileWriting
    let inspector: any SessionExportZipInspecting
    let integrityChecker: any SessionExportZipIntegrityChecking

    func package(exportRoot: URL, filename: String, expectedPaths: Set<String>) throws -> SessionExportZipPackage {
        let entries = try collector.entries(in: exportRoot)
        let data = encoder.encode(entries: entries)
        let file: SessionExportZipFileWriteReceipt
        do {
            file = try writer.write(data, filename: filename)
        } catch SessionExportZipFileWriteError.temporaryWriteFailed {
            throw SessionExportZipPackageError.temporaryWriteFailed
        } catch SessionExportZipFileWriteError.finalWriteFailed {
            throw SessionExportZipPackageError.finalWriteFailed
        }

        let entryPaths: [String]
        do {
            entryPaths = try inspector.entryPaths(at: file.finalURL)
        } catch SessionExportZipInspectionError.endRecordMissing {
            throw SessionExportZipPackageError.endRecordMissing
        } catch SessionExportZipInspectionError.endRecordTruncated {
            throw SessionExportZipPackageError.endRecordTruncated
        }
        let rootFolderName = exportRoot.deletingLastPathComponent().lastPathComponent
        let integrity = integrityChecker.check(
            entryPaths: entryPaths,
            expectedPaths: expectedPaths,
            rootFolderName: rootFolderName
        )
        guard integrity.missingPaths.isEmpty else {
            throw SessionExportZipPackageError.integrityFailed
        }
        return SessionExportZipPackage(file: file, entryPaths: entryPaths, actualPaths: integrity.actualPaths)
    }

    func packageGallery(exportRoot: URL, filename: String) throws -> URL {
        let entries = try collector.entries(in: exportRoot)
        let data = encoder.encode(entries: entries, timestampMode: .omit)
        do {
            return try writer.writeAtomically(data, filename: filename)
        } catch SessionExportZipFileWriteError.finalWriteFailed {
            throw SessionExportZipPackageError.finalWriteFailed
        }
    }
}
