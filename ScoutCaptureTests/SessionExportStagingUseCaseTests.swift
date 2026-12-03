import XCTest
@testable import ScoutCapture

final class SessionExportStagingUseCaseTests: XCTestCase {
    func testStagesValidatedSessionInputsAndForwardsProgress() throws {
        let session = Session(propertyID: UUID())
        let metadata = SessionMetadata(
            schemaVersion: 12, propertyID: session.propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: nil, status: .draft,
            isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [], issues: []
        )
        let artifacts = PreparedSessionExportArtifacts(
            metadata: metadata, sessionData: Data([1]), validationData: Data([2]),
            originalFiles: [], prewritePassed: true, postwritePassed: true
        )
        let data = StagingDataPreparer(artifacts: artifacts)
        let stager = RecordingExportStager()
        var phases: [SessionExportArtifactStagingPhase] = []

        let result = try SessionExportStagingUseCase(data: data, stager: stager).stage(
            session: session, progress: { phases.append($0) }
        )

        XCTAssertEqual(data.requestedSessionIDs, [session.id])
        XCTAssertEqual(data.requestedPropertyIDs, [session.propertyID])
        XCTAssertEqual(stager.request?.propertyFolderName, "Test Folder")
        XCTAssertEqual(stager.request?.sessionID, session.id)
        XCTAssertEqual(stager.request?.sessionData, Data([1]))
        XCTAssertEqual(stager.request?.validationData, Data([2]))
        XCTAssertEqual(stager.request?.validationPassed, true)
        XCTAssertEqual(stager.request?.csvFiles.first?.filename, "shots.csv")
        XCTAssertEqual(phases, [.originals])
        XCTAssertEqual(result.staged.expectedPaths, ["session.json"])

        let galleryResult = try SessionExportStagingUseCase(data: data, stager: stager)
            .stageGallery(session: session)
        XCTAssertEqual(stager.galleryRequest?.sessionID, session.id)
        XCTAssertEqual(stager.galleryRequest?.sessionData, Data([1]))
        XCTAssertEqual(stager.galleryRequest?.validationPassed, true)
        XCTAssertEqual(galleryResult.staged.expectedPaths, ["session.json"])
    }
}

private final class StagingDataPreparer: PendingExportDataPreparing {
    let artifacts: PreparedSessionExportArtifacts
    var requestedSessionIDs: [UUID] = []
    var requestedPropertyIDs: [UUID] = []

    init(artifacts: PreparedSessionExportArtifacts) { self.artifacts = artifacts }

    func validatedSessionExportArtifacts(for session: Session) throws -> PreparedSessionExportArtifacts {
        requestedSessionIDs.append(session.id)
        return artifacts
    }

    func exportPropertyFolderName(propertyID: UUID) throws -> String {
        requestedPropertyIDs.append(propertyID)
        return "Test Folder"
    }

    func loadSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        artifacts.metadata
    }

    func exportCSVFiles(for metadata: SessionMetadata) -> [(filename: String, data: Data)] {
        [("shots.csv", Data([3]))]
    }
}

private final class RecordingExportStager: SessionExportArtifactStaging {
    var request: SessionExportArtifactStagingRequest?
    var galleryRequest: SessionExportArtifactStagingRequest?

    func stage(
        _ request: SessionExportArtifactStagingRequest,
        progress: ((SessionExportArtifactStagingPhase) -> Void)?
    ) throws -> SessionExportArtifactStagingResult {
        self.request = request
        progress?(.originals)
        return SessionExportArtifactStagingResult(
            root: URL(fileURLWithPath: "/export"), expectedPaths: ["session.json"]
        )
    }

    func stageGallery(_ request: SessionExportArtifactStagingRequest) throws -> SessionExportArtifactStagingResult {
        galleryRequest = request
        return SessionExportArtifactStagingResult(
            root: URL(fileURLWithPath: "/gallery-export"), expectedPaths: ["session.json"]
        )
    }
}
