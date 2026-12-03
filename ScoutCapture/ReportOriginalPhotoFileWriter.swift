import Foundation

/// Writes an encoded capture to the session's local Originals folder.
/// The encoder closure runs inside the same serialized file operation as before.
protocol ReportOriginalPhotoFileWriting {
    func writeOriginal(
        propertyID: UUID, sessionID: UUID, shotID: UUID,
        captureDate: Date, preferredFilename: String?,
        encode: () throws -> Data
    ) throws -> String
}

struct LocalReportOriginalPhotoFileWriter: ReportOriginalPhotoFileWriting {
    let store: LocalStore
    var fileManager: FileManager = .default

    func writeOriginal(
        propertyID: UUID, sessionID: UUID, shotID: UUID,
        captureDate: Date, preferredFilename: String?,
        encode: () throws -> Data
    ) throws -> String {
        try store.performFileIOSync {
            try store.ensureSessionFolders(propertyID: propertyID, sessionID: sessionID)
            let preferred = preferredFilename?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let preferredName = URL(fileURLWithPath: preferred).lastPathComponent
            let filename: String
            if preferred.isEmpty {
                filename = OriginalPhotoFormat.defaultFilename(for: shotID)
            } else {
                let sanitized = preferredName.replacingOccurrences(of: "/", with: "-")
                let stem = URL(fileURLWithPath: sanitized).deletingPathExtension().lastPathComponent
                filename = stem.isEmpty
                    ? OriginalPhotoFormat.defaultFilename(for: shotID)
                    : "\(stem).\(OriginalPhotoFormat.fileExtension)"
            }
            let output = store.sessionFolderURL(propertyID: propertyID, sessionID: sessionID)
                .appendingPathComponent("Originals", isDirectory: true)
                .appendingPathComponent(filename, isDirectory: false)
            let parent = output.deletingLastPathComponent()
            try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
            var isDirectory = ObjCBool(false)
            guard fileManager.fileExists(atPath: parent.path, isDirectory: &isDirectory),
                  isDirectory.boolValue else {
                throw ReportLibraryModel.SavePhotoError.writeFailed(NSError(
                    domain: "ScoutCapture.Storage", code: 1005,
                    userInfo: [NSLocalizedDescriptionKey: "Parent directory unavailable: \(parent.path)"]
                ))
            }
            let existingCreationDate = (try? fileManager.attributesOfItem(atPath: output.path))?[.creationDate] as? Date
            let data = try encode()
            if fileManager.fileExists(atPath: output.path) {
                try? fileManager.removeItem(at: output)
            }
            guard !output.hasDirectoryPath else {
                throw ReportLibraryModel.SavePhotoError.writeFailed(NSError(
                    domain: "SavePhoto", code: 99,
                    userInfo: [NSLocalizedDescriptionKey: "destinationURL is directory path"]
                ))
            }
            try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
            isDirectory = ObjCBool(false)
            guard fileManager.fileExists(atPath: parent.path, isDirectory: &isDirectory),
                  isDirectory.boolValue else {
                throw ReportLibraryModel.SavePhotoError.writeFailed(NSError(
                    domain: "SavePhoto", code: 97,
                    userInfo: [NSLocalizedDescriptionKey: "Parent directory unavailable after createDirectory"]
                ))
            }
            do {
                try data.write(to: output, options: .atomic)
            } catch {
                throw ReportLibraryModel.SavePhotoError.writeFailed(error)
            }
            var finalIsDirectory = ObjCBool(false)
            guard fileManager.fileExists(atPath: output.path, isDirectory: &finalIsDirectory) else {
                throw ReportLibraryModel.SavePhotoError.writeFailed(NSError(
                    domain: "SavePhoto", code: 3,
                    userInfo: [NSLocalizedDescriptionKey: "missing after write"]
                ))
            }
            let attributes = try fileManager.attributesOfItem(atPath: output.path)
            let byteSize = (attributes[.size] as? NSNumber)?.intValue ?? 0
            guard !finalIsDirectory.boolValue, byteSize > 0 else {
                throw ReportLibraryModel.SavePhotoError.writeFailed(NSError(
                    domain: "SavePhoto", code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "final write verify failed"]
                ))
            }
            try? fileManager.setAttributes(
                [.creationDate: existingCreationDate ?? captureDate, .modificationDate: captureDate],
                ofItemAtPath: output.path
            )
            return output.path
        }
    }
}
