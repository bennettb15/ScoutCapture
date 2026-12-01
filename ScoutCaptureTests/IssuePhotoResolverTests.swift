import XCTest
@testable import ScoutCapture

@MainActor
final class IssuePhotoResolverTests: XCTestCase {
    private let resolver = LocalIssuePhotoResolver()

    private func makePhotoFile() throws -> URL {
        let folder = URL(
            fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture",
            isDirectory: true
        ).appendingPathComponent("IssuePhotoView-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("photo.jpg")
        try Data([0x01]).write(to: file)
        return file
    }

    private func preview(_ result: IssuePhotoViewResolution) throws -> IssuePhotoPreview {
        guard case .preview(let preview) = result else {
            XCTFail("Expected a photo preview")
            throw NSError(domain: "IssuePhotoResolverTests", code: 1)
        }
        return preview
    }

    func testCapturedAndReferenceActionsOpenTheirOwnPhotos() throws {
        let currentFile = try makePhotoFile()
        let referenceFile = try makePhotoFile()
        defer {
            try? FileManager.default.removeItem(at: currentFile.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: referenceFile.deletingLastPathComponent())
        }
        let sessionID = UUID()
        let shot = Shot(id: UUID(), capturedAt: Date(), imageLocalIdentifier: currentFile.path)
        let issue = Observation(
            propertyID: UUID(), sessionID: UUID(), statement: "Crack",
            linkedShotID: shot.id, updatedInSessionID: sessionID,
            building: "B1", targetElevation: "North", detailType: "Overview",
            shots: [shot]
        )
        let context = IssuePhotoContext(
            currentSessionID: sessionID, sessionShotIDs: [shot.id],
            referencePath: referenceFile.path
        )
        XCTAssertEqual(resolver.availablePath(
            for: .captured, observation: issue, context: context
        ), currentFile.path)
        let captured = try preview(resolver.resolve(
            .captured, observation: issue, context: context
        ))
        XCTAssertEqual(captured.asset.fileURL.path, currentFile.path)
        XCTAssertEqual(captured.title, "Captured Image")
        XCTAssertEqual(captured.detailID, "B1 N Overview")
        XCTAssertEqual(captured.metadataSessionID, sessionID)
        let reference = try preview(resolver.resolve(
            .reference, observation: issue, context: context
        ))
        XCTAssertEqual(reference.asset.fileURL.path, referenceFile.path)
        XCTAssertEqual(reference.title, "Reference Image")
        XCTAssertEqual(reference.metadataSessionID, issue.sessionID)
    }

    func testOlderIssuePhotoCannotMasqueradeAsCurrentCapture() throws {
        let referenceFile = try makePhotoFile()
        defer { try? FileManager.default.removeItem(at: referenceFile.deletingLastPathComponent()) }
        let olderShot = Shot(
            id: UUID(), capturedAt: Date(), imageLocalIdentifier: referenceFile.path
        )
        let issue = Observation(
            propertyID: UUID(), sessionID: UUID(), statement: "Crack",
            linkedShotID: olderShot.id, updatedInSessionID: UUID(), shots: [olderShot]
        )
        let context = IssuePhotoContext(
            currentSessionID: UUID(), sessionShotIDs: [],
            referencePath: referenceFile.path
        )
        XCTAssertNil(resolver.availablePath(
            for: .captured, observation: issue, context: context
        ))
        if case .unavailable(let message) = resolver.resolve(
            .captured, observation: issue, context: context
        ) {
            XCTAssertEqual(message, "No captured image yet.")
        } else {
            XCTFail("Older reference photo must not appear as current capture")
        }
        let reference = try preview(resolver.resolve(
            .reference, observation: issue, context: context
        ))
        XCTAssertEqual(reference.asset.fileURL.path, referenceFile.path)
    }

    func testMissingReferenceAndMissingLocalCaptureAreUnavailable() {
        let sessionID = UUID(), shotID = UUID()
        let issue = Observation(
            propertyID: UUID(), statement: "Crack", linkedShotID: shotID,
            updatedInSessionID: sessionID,
            shots: [Shot(
                id: shotID, capturedAt: Date(),
                imageLocalIdentifier: "/missing/issue-photo.jpg"
            )]
        )
        let context = IssuePhotoContext(
            currentSessionID: sessionID, sessionShotIDs: [shotID],
            referencePath: " "
        )
        if case .unavailable(let message) = resolver.resolve(
            .captured, observation: issue, context: context
        ) {
            XCTAssertEqual(message, "No captured image yet.")
        } else {
            XCTFail("Missing local capture must not open a viewer")
        }
        if case .unavailable(let message) = resolver.resolve(
            .reference, observation: issue, context: context
        ) {
            XCTAssertEqual(message, "No reference available")
        } else {
            XCTFail("Missing reference must not open a viewer")
        }
    }
}
