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
        let artifacts = try data.validatedSessionExportArtifacts(for: session)
        let folderName = try data.exportPropertyFolderName(propertyID: session.propertyID)
        let staged = try stager.stage(
            SessionExportArtifactStagingRequest(
                propertyFolderName: folderName,
                sessionID: session.id,
                originalFiles: artifacts.originalFiles,
                sessionData: artifacts.sessionData,
                validationData: artifacts.validationData,
                csvFiles: data.exportCSVFiles(for: artifacts.metadata),
                validationPassed: artifacts.prewritePassed && artifacts.postwritePassed
            ),
            progress: progress
        )
        return SessionExportStagingOutput(artifacts: artifacts, staged: staged)
    }
}
