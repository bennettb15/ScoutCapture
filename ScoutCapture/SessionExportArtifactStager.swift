import Foundation

enum SessionExportArtifactStagingPhase: Equatable {
    case originals
    case sessionData
}

enum SessionExportArtifactStagingError: Error {
    case validationFailed(String)
}

struct SessionExportArtifactStagingRequest {
    let propertyFolderName: String
    let sessionID: UUID
    let originalFiles: [SessionExportOriginalFile]
    let sessionData: Data
    let validationData: Data
    let csvFiles: [(filename: String, data: Data)]
    let validationPassed: Bool
}

struct SessionExportArtifactStagingResult {
    let root: URL
    let expectedPaths: Set<String>
}

/// Prepares the standard camera and pending-session export files before ZIP packaging.
protocol SessionExportArtifactStaging {
    func stage(
        _ request: SessionExportArtifactStagingRequest,
        progress: ((SessionExportArtifactStagingPhase) -> Void)?
    ) throws -> SessionExportArtifactStagingResult
    func stageGallery(_ request: SessionExportArtifactStagingRequest) throws -> SessionExportArtifactStagingResult
}

struct DefaultSessionExportArtifactStager: SessionExportArtifactStaging {
    let rootPreparer: any SessionExportRootPreparing
    let originalStager: any SessionExportOriginalFileStaging
    let artifactWriter: any SessionExportArtifactFileWriting

    func stage(
        _ request: SessionExportArtifactStagingRequest,
        progress: ((SessionExportArtifactStagingPhase) -> Void)? = nil
    ) throws -> SessionExportArtifactStagingResult {
        let root = try rootPreparer.createRoot(
            propertyFolderName: request.propertyFolderName,
            sessionID: request.sessionID
        )
        let expectedPaths: Set<String> = [
            "session.json", "validation.txt", "sessions.csv", "shots.csv",
            "issues.csv", "issue_history.csv", "guided_rows.csv"
        ]
        let originalPaths = try originalStager.stage(request.originalFiles, in: root)
        progress?(.originals)
        try artifactWriter.write(
            sessionData: request.sessionData,
            validationData: request.validationData,
            csvFiles: request.csvFiles,
            in: root
        )
        guard request.validationPassed else {
            let message = String(data: request.validationData, encoding: .utf8) ?? "Export validation failed."
            throw SessionExportArtifactStagingError.validationFailed(message)
        }
        progress?(.sessionData)
        return SessionExportArtifactStagingResult(root: root, expectedPaths: expectedPaths.union(originalPaths))
    }

    func stageGallery(_ request: SessionExportArtifactStagingRequest) throws -> SessionExportArtifactStagingResult {
        let root = try rootPreparer.createRoot(
            propertyFolderName: request.propertyFolderName,
            sessionID: request.sessionID
        )
        let directories = try rootPreparer.prepareGalleryDirectories(in: root)
        try artifactWriter.write(
            sessionData: request.sessionData,
            validationData: request.validationData,
            csvFiles: request.csvFiles,
            in: root
        )
        guard request.validationPassed else {
            let message = String(data: request.validationData, encoding: .utf8) ?? "Export validation failed."
            throw SessionExportArtifactStagingError.validationFailed(message)
        }
        try originalStager.stageGalleryCopies(
            request.originalFiles,
            originalsRoot: directories.originals,
            stampedRoot: directories.stamped
        )
        let photoPaths = request.originalFiles.flatMap { original in
            ["Originals/\(original.filename)", "Stamped/\(original.filename)"]
        }
        let expectedPaths = Set([
            "session.json", "validation.txt", "sessions.csv", "shots.csv",
            "issues.csv", "issue_history.csv", "guided_rows.csv", "Originals/", "Stamped/"
        ] + photoPaths)
        return SessionExportArtifactStagingResult(root: root, expectedPaths: expectedPaths)
    }
}
