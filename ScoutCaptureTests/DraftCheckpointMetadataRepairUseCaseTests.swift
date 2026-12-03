import Foundation
import XCTest
@testable import ScoutCapture

final class DraftCheckpointMetadataRepairUseCaseTests: XCTestCase {
    private let propertyID = UUID()
    private let sessionID = UUID()
    private let canonicalOrganizationID = UUID()

    private struct Reader: SnapshotSessionFileReading {
        let data: Data
        func load(at url: URL) throws -> Data { data }
        func loadIfPresent(at url: URL) -> Data? { data }
    }

    private struct Locator: SessionFileLocating {
        func sessionsFolderURL(propertyID: UUID) -> URL { URL(fileURLWithPath: "/test") }
        func sessionFolderURL(propertyID: UUID, sessionID: UUID) -> URL { URL(fileURLWithPath: "/test") }
        func sessionJSONURL(propertyID: UUID, sessionID: UUID) -> URL { URL(fileURLWithPath: "/test/session.json") }
        func originalsFolderURL(propertyID: UUID, sessionID: UUID) -> URL { URL(fileURLWithPath: "/test") }
        func resolveSessionRelativeFileURL(propertyID: UUID, sessionID: UUID, relativePath: String) -> URL? { nil }
    }

    private final class Writer: SessionMetadataWriting {
        var saved: SessionMetadata?
        func ensureSessionMetadata(for session: Session) throws {}
        func saveSessionMetadataAtomically(propertyID: UUID, sessionID: UUID, metadata: SessionMetadata) throws {
            saved = metadata
        }
        func syncFlaggedObservationUpdateToSessionMetadata(
            propertyID: UUID, sessionID: UUID, observation: Observation, shotID: UUID?,
            trade: String?, activeCaptureKind: String, updatedAt: Date
        ) throws {}
    }

    private func metadata(orgID: UUID?) -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12,
            propertyID: propertyID,
            sessionID: sessionID,
            orgID: orgID,
            propertyNameAtCapture: "Test property",
            propertyNameAtExport: nil,
            startedAt: Date(timeIntervalSinceReferenceDate: 100),
            endedAt: nil,
            status: .draft,
            isBaselineSession: false,
            exportedAt: nil,
            appVersion: "test",
            deviceModel: "test",
            osVersion: "test",
            shots: [],
            issues: []
        )
    }

    private func encoded(_ metadata: SessionMetadata) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(metadata)
    }

    func testRepairsSavedOldOrganizationIDBeforeCheckpoint() throws {
        let oldOrganizationID = UUID()
        let writer = Writer()
        let useCase = DraftCheckpointMetadataRepairUseCase(
            sessionFileReader: Reader(data: try encoded(metadata(orgID: oldOrganizationID))),
            sessionFileLocator: Locator(),
            sessionMetadataWriter: writer
        )
        let result = try useCase.repairIfNeeded(
            propertyID: propertyID,
            sessionID: sessionID,
            canonicalOrganizationID: canonicalOrganizationID,
            metadata: metadata(orgID: oldOrganizationID)
        )
        XCTAssertEqual(result.orgID, canonicalOrganizationID)
        XCTAssertEqual(writer.saved?.orgID, canonicalOrganizationID)
        XCTAssertEqual(writer.saved?.propertyNameAtCapture, "Test property")
    }

    func testMatchingSavedOrganizationDoesNotRewriteFile() throws {
        let writer = Writer()
        let useCase = DraftCheckpointMetadataRepairUseCase(
            sessionFileReader: Reader(data: try encoded(metadata(orgID: canonicalOrganizationID))),
            sessionFileLocator: Locator(),
            sessionMetadataWriter: writer
        )
        let result = try useCase.repairIfNeeded(
            propertyID: propertyID,
            sessionID: sessionID,
            canonicalOrganizationID: canonicalOrganizationID,
            metadata: metadata(orgID: canonicalOrganizationID)
        )
        XCTAssertEqual(result.orgID, canonicalOrganizationID)
        XCTAssertNil(writer.saved)
    }

    func testUnreadableSavedMetadataDoesNotOverwriteIt() {
        let writer = Writer()
        let useCase = DraftCheckpointMetadataRepairUseCase(
            sessionFileReader: Reader(data: Data("not json".utf8)),
            sessionFileLocator: Locator(),
            sessionMetadataWriter: writer
        )
        XCTAssertThrowsError(try useCase.repairIfNeeded(
            propertyID: propertyID,
            sessionID: sessionID,
            canonicalOrganizationID: canonicalOrganizationID,
            metadata: metadata(orgID: nil)
        ))
        XCTAssertNil(writer.saved)
    }
}
