import XCTest
@testable import ScoutCapture

final class ScopedSessionMetadataUseCaseTests: XCTestCase {
    private func metadata(propertyID: UUID, sessionID: UUID) -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12, propertyID: propertyID, sessionID: sessionID,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: Date(), endedAt: nil,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: [], issues: []
        )
    }

    func testReturnsOnlyMetadataForRequestedPropertyAndSession() {
        let propertyID = UUID()
        let sessionID = UUID()
        let reader = Reader(metadata: metadata(propertyID: propertyID, sessionID: sessionID))
        let useCase = ScopedSessionMetadataUseCase(reader: reader)

        XCTAssertEqual(useCase.load(propertyID: propertyID, sessionID: sessionID)?.sessionID, sessionID)
        XCTAssertNil(useCase.load(propertyID: UUID(), sessionID: sessionID))
        XCTAssertNil(useCase.load(propertyID: propertyID, sessionID: UUID()))
        XCTAssertNil(useCase.load(propertyID: propertyID, sessionID: nil))
        XCTAssertEqual(reader.requests.count, 3)
    }

    func testReadFailureReturnsNoMetadata() {
        let reader = Reader(metadata: nil)
        XCTAssertNil(ScopedSessionMetadataUseCase(reader: reader).load(
            propertyID: UUID(), sessionID: UUID()
        ))
    }
}

private final class Reader: ScopedSessionMetadataReading {
    enum Missing: Error { case metadata }

    let metadata: SessionMetadata?
    var requests: [(UUID, UUID)] = []

    init(metadata: SessionMetadata?) {
        self.metadata = metadata
    }

    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata {
        requests.append((propertyID, sessionID))
        guard let metadata else { throw Missing.metadata }
        return metadata
    }
}
