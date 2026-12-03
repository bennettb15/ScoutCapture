import Foundation

struct SessionExportStagingOutput {
    let artifacts: PreparedSessionExportArtifacts
    let staged: SessionExportArtifactStagingResult
}

struct SessionExportStagingUseCase {
    let data: any PendingExportDataPreparing
    let stager: any SessionExportArtifactStaging

    func stage(
        session: Session,
        progress: ((SessionExportArtifactStagingPhase) -> Void)?
    ) throws -> SessionExportStagingOutput {
        let prepared = try prepareRequest(session: session)
        let staged = try stager.stage(prepared.request, progress: progress)
        return SessionExportStagingOutput(artifacts: prepared.artifacts, staged: staged)
    }

    func stageGallery(session: Session) throws -> SessionExportStagingOutput {
        let prepared = try prepareRequest(session: session)
        let staged = try stager.stageGallery(prepared.request)
        return SessionExportStagingOutput(artifacts: prepared.artifacts, staged: staged)
    }

    private func prepareRequest(
        session: Session
    ) throws -> (artifacts: PreparedSessionExportArtifacts, request: SessionExportArtifactStagingRequest) {
        let artifacts = try data.validatedSessionExportArtifacts(for: session)
        let folderName = try data.exportPropertyFolderName(propertyID: session.propertyID)
        let request = SessionExportArtifactStagingRequest(
            propertyFolderName: folderName,
            sessionID: session.id,
            originalFiles: artifacts.originalFiles,
            sessionData: artifacts.sessionData,
            validationData: artifacts.validationData,
            csvFiles: data.exportCSVFiles(for: artifacts.metadata),
            validationPassed: artifacts.prewritePassed && artifacts.postwritePassed
        )
        return (artifacts, request)
    }
}
