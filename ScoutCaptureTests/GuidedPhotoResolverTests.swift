import XCTest
@testable import ScoutCapture

@MainActor
final class GuidedPhotoResolverTests: XCTestCase {
    private let resolver = LocalGuidedPhotoResolver()

    private func makePhotoFile() throws -> URL {
        let folder = URL(
            fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture",
            isDirectory: true
        ).appendingPathComponent("GuidedPhotoView-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("photo.jpg")
        try Data([0x01]).write(to: file)
        return file
    }

    private func preview(_ result: GuidedPhotoViewResolution) throws -> GuidedPhotoPreview {
        guard case .preview(let preview) = result else {
            XCTFail("Expected a photo preview")
            throw NSError(domain: "GuidedPhotoResolverTests", code: 1)
        }
        return preview
    }

    func testCapturedViewUsesCurrentRetakeInsteadOfReference() throws {
        let currentFile = try makePhotoFile()
        let referenceFile = try makePhotoFile()
        defer {
            try? FileManager.default.removeItem(at: currentFile.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: referenceFile.deletingLastPathComponent())
        }
        let capturedAt = Date()
        let currentShot = Shot(
            id: UUID(), capturedAt: capturedAt,
            imageLocalIdentifier: currentFile.path
        )
        let row = GuidedShot(
            title: "B1 North Overview", shot: currentShot, isCompleted: true
        )
        let context = GuidedPhotoCaptureContext(
            sessionShotIDs: [currentShot.id],
            sessionStartedAt: capturedAt.addingTimeInterval(-1),
            sessionEndedAt: nil
        )

        XCTAssertTrue(resolver.isCapturedInCurrentSession(row, context: context))
        let captured = try preview(resolver.resolve(
            .captured, guidedShot: row, referencePath: referenceFile.path,
            detailID: "B1 N Overview", context: context
        ))
        XCTAssertEqual(captured.asset.fileURL.path, currentFile.path)
        XCTAssertEqual(captured.title, "Captured Image")
        XCTAssertEqual(captured.detailID, "B1 N Overview")

        let reference = try preview(resolver.resolve(
            .reference, guidedShot: row, referencePath: referenceFile.path,
            detailID: "B1 N Overview", context: context
        ))
        XCTAssertEqual(reference.asset.fileURL.path, referenceFile.path)
        XCTAssertEqual(reference.title, "Reference Image")
    }

    func testMissingLocalPhotoDoesNotShowAnOlderReferenceAsCaptured() throws {
        let referenceFile = try makePhotoFile()
        defer { try? FileManager.default.removeItem(at: referenceFile.deletingLastPathComponent()) }
        let capturedAt = Date()
        let shot = Shot(id: UUID(), capturedAt: capturedAt,
                        imageLocalIdentifier: referenceFile.deletingLastPathComponent()
                            .appendingPathComponent("missing.jpg").path)
        let row = GuidedShot(title: "B1 North Overview", shot: shot, isCompleted: true)
        let context = GuidedPhotoCaptureContext(
            sessionShotIDs: [shot.id], sessionStartedAt: capturedAt.addingTimeInterval(-1),
            sessionEndedAt: nil
        )

        XCTAssertFalse(resolver.isCapturedInCurrentSession(row, context: context))
        if case .unavailable(let message) = resolver.resolve(
            .captured, guidedShot: row, referencePath: referenceFile.path,
            detailID: "B1 N Overview", context: context
        ) {
            XCTAssertEqual(message, "No captured image yet.")
        } else {
            XCTFail("A missing current photo must not show the older reference")
        }
    }

    func testSeededCarryoverAndOutOfWindowShotsAreNotCurrentCaptures() throws {
        let file = try makePhotoFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let oldShot = Shot(
            id: UUID(), capturedAt: Date(timeIntervalSince1970: 10),
            imageLocalIdentifier: file.path
        )
        let lateShot = Shot(
            id: UUID(), capturedAt: Date(timeIntervalSince1970: 40),
            imageLocalIdentifier: file.path
        )
        let context = GuidedPhotoCaptureContext(
            sessionShotIDs: [oldShot.id, lateShot.id],
            sessionStartedAt: Date(timeIntervalSince1970: 20),
            sessionEndedAt: Date(timeIntervalSince1970: 30)
        )

        XCTAssertFalse(resolver.isCapturedInCurrentSession(oldShot, context: context))
        XCTAssertFalse(resolver.isCapturedInCurrentSession(lateShot, context: context))
        XCTAssertFalse(resolver.isCapturedInCurrentSession(nil, context: context))
    }

    func testRetiredViewOpensPreservedPhoto() throws {
        let file = try makePhotoFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let row = GuidedShot(
            title: "B1 North Overview",
            shot: Shot(id: UUID(), capturedAt: Date(), imageLocalIdentifier: file.path),
            isCompleted: true, isRetired: true
        )
        let context = GuidedPhotoCaptureContext(
            sessionShotIDs: [], sessionStartedAt: nil, sessionEndedAt: nil
        )

        let result = try preview(resolver.resolve(
            .retired, guidedShot: row, referencePath: nil,
            detailID: "B1 N Overview", context: context
        ))
        XCTAssertEqual(result.asset.fileURL.path, file.path)
        XCTAssertEqual(result.title, "Retired Image")
    }
}
