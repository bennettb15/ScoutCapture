import XCTest
@testable import ScoutCapture

private struct StubSavedShotPathResolver: FastLaneSavedShotPathResolving {
    func resolve(
        shot: FastRuntimeShotRecord,
        storageRoot: URL?,
        files: any SessionFileLocating
    ) -> String? {
        "/injected/photo.jpg"
    }
}

@MainActor
final class FastLaneSavedShotPathResolverTests: XCTestCase {
    func testLocalResolverFindsDirectAndSessionRelativeOriginal() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("SavedShotPath-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalStore(testStorageRootURL: root)
        let orgID = UUID()
        _ = try store.createOrganization(Organization(id: orgID, name: "Path Test"))
        let property = try store.createProperty(Property(
            orgId: orgID, folderId: "saved-path", name: "Path Test", address: "100 Test Way"
        ))
        let session = try store.upsertSession(Session(propertyID: property.id, status: .draft))
        try store.ensureSessionFileStorage(propertyID: property.id, sessionID: session.id)
        let original = store.originalsFolderURL(propertyID: property.id, sessionID: session.id)
            .appendingPathComponent("photo.jpg")
        try Data([1, 2, 3]).write(to: original)
        func shot(direct: String) -> FastRuntimeShotRecord {
            FastRuntimeShotRecord(
                id: UUID(), sessionID: session.id, propertyID: property.id, orgID: orgID,
                sessionType: .fullDocumentation, capturedAt: Date(timeIntervalSince1970: 100),
                localFilePath: direct, originalRelativePath: "Originals/photo.jpg",
                captureKind: "guided", firstCaptureKind: "guided",
                captureLocationMode: "Exterior", metadataContext: nil
            )
        }
        let resolver = LocalFastLaneSavedShotPathResolver()
        let files = LocalSessionFileLocator(store: store)

        XCTAssertEqual(resolver.resolve(shot: shot(direct: original.path), storageRoot: root, files: files), original.path)
        XCTAssertEqual(resolver.resolve(shot: shot(direct: ""), storageRoot: root, files: files), original.path)
    }

    func testAppStateSuppliesInjectedResolver() {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("InjectedSavedShotPath-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalStore(testStorageRootURL: root)
        let app = AppState(
            localStore: store,
            fastLaneSavedShotPathResolver: StubSavedShotPathResolver(),
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let shot = FastRuntimeShotRecord(
            id: UUID(), sessionID: UUID(), propertyID: UUID(), orgID: nil,
            sessionType: .fullDocumentation, capturedAt: Date(timeIntervalSince1970: 100),
            localFilePath: "", originalRelativePath: "Originals/photo.jpg",
            captureKind: "guided", firstCaptureKind: "guided",
            captureLocationMode: "Exterior", metadataContext: nil
        )

        XCTAssertEqual(app.makeFastLaneSavedShotPathResolver().resolve(
            shot: shot, storageRoot: root, files: LocalSessionFileLocator(store: store)
        ), "/injected/photo.jpg")
    }
}
