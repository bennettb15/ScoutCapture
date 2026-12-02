import XCTest
@testable import ScoutCapture

@MainActor
final class FastRuntimeOriginalFileHandlerTests: XCTestCase {
    private func fixture() throws -> (root: URL, store: LocalStore, propertyID: UUID, sessionID: UUID) {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("OriginalFileHandler-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = LocalStore(testStorageRootURL: root)
        let orgID = UUID()
        _ = try store.createOrganization(Organization(id: orgID, name: "Original Test"))
        let property = try store.createProperty(Property(
            orgId: orgID, folderId: "original-test", name: "Original Test", address: "100 Test Way"
        ))
        let session = try store.upsertSession(Session(propertyID: property.id, status: .draft))
        try store.ensureSessionFileStorage(propertyID: property.id, sessionID: session.id)
        return (root, store, property.id, session.id)
    }

    private func shot(propertyID: UUID, sessionID: UUID, path: String, relative: String) -> FastRuntimeShotRecord {
        FastRuntimeShotRecord(
            id: UUID(), sessionID: sessionID, propertyID: propertyID, orgID: UUID(),
            sessionType: .fullDocumentation, capturedAt: Date(), localFilePath: path,
            originalRelativePath: relative, captureKind: "captured",
            firstCaptureKind: "captured", captureLocationMode: "Exterior",
            metadataContext: nil
        )
    }

    func testDirectPathWinsAndCopiesOnceToDurableOriginals() throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let source = fixture.root.appendingPathComponent("camera.jpg")
        try Data([1, 2, 3]).write(to: source)
        let record = shot(propertyID: fixture.propertyID, sessionID: fixture.sessionID,
                          path: source.path, relative: "Originals/shot.jpg")
        let handler = LocalFastRuntimeOriginalFileHandler(store: fixture.store)
        XCTAssertEqual(handler.resolve(record), source.path)
        let destination = try XCTUnwrap(handler.ensureDurableProjection(record))
        XCTAssertEqual(destination, fixture.store.originalsFolderURL(
            propertyID: fixture.propertyID, sessionID: fixture.sessionID
        ).appendingPathComponent("shot.jpg").path)
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: destination)), Data([1, 2, 3]))
        try Data([9]).write(to: source)
        XCTAssertEqual(handler.ensureDurableProjection(record), destination)
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: destination)), Data([1, 2, 3]))
    }

    func testStaleDirectPathResolvesSavedOriginalWithoutCopying() throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let saved = fixture.store.originalsFolderURL(
            propertyID: fixture.propertyID, sessionID: fixture.sessionID
        ).appendingPathComponent("saved.jpg")
        try Data([4, 5]).write(to: saved)
        let record = shot(propertyID: fixture.propertyID, sessionID: fixture.sessionID,
                          path: "/old/device/saved.jpg", relative: "Originals/saved.jpg")
        let handler = LocalFastRuntimeOriginalFileHandler(store: fixture.store)
        XCTAssertEqual(handler.resolve(record), saved.path)
        XCTAssertEqual(handler.ensureDurableProjection(record), saved.path)
    }

    func testMissingOriginalDoesNotCreateProjection() throws {
        let fixture = try fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let record = shot(propertyID: fixture.propertyID, sessionID: fixture.sessionID,
                          path: "/old/device/missing.jpg", relative: "Originals/missing.jpg")
        let handler = LocalFastRuntimeOriginalFileHandler(store: fixture.store)
        XCTAssertEqual(handler.resolve(record), record.localFilePath)
        XCTAssertNil(handler.ensureDurableProjection(record))
    }
}
