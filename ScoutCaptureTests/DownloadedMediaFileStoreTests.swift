import XCTest
@testable import ScoutCapture

private final class FakeDownloadedMediaFileStore: DownloadedMediaFileStoring {
    let root: URL
    var presentPaths: Set<String> = []
    private(set) var cacheLookups = 0

    init(root: URL) { self.root = root }

    func galleryCacheURL(propertyID: UUID, sessionID: UUID, shotID: UUID, filename: String) -> URL {
        cacheLookups += 1
        return root.appendingPathComponent("gallery/\(shotID.uuidString).jpg")
    }

    func exists(at url: URL) -> Bool { presentPaths.contains(url.path) }
    func hasBytes(at url: URL) -> Bool { presentPaths.contains(url.path) }
    func byteSizeIfPresent(at url: URL) -> Int? { presentPaths.contains(url.path) ? 1 : nil }
    func loadMapped(at url: URL) throws -> Data { Data() }
    func save(_ data: Data, to url: URL) throws { presentPaths.insert(url.path) }
}

@MainActor
final class DownloadedMediaFileStoreTests: XCTestCase {
    func testLocalAdapterCreatesParentAndChecksNonemptyDownload() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("DownloadedMediaStore-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let destination = root.appendingPathComponent("nested/gallery/photo.jpg")
        let store = LocalDownloadedMediaFileStore()
        XCTAssertFalse(store.exists(at: destination))
        XCTAssertFalse(store.hasBytes(at: destination))
        try store.save(Data([1, 2, 3]), to: destination)
        XCTAssertTrue(store.exists(at: destination))
        XCTAssertTrue(store.hasBytes(at: destination))
        XCTAssertEqual(store.byteSizeIfPresent(at: destination), 3)
        XCTAssertEqual(try Data(contentsOf: destination), Data([1, 2, 3]))
        XCTAssertEqual(try store.loadMapped(at: destination), Data([1, 2, 3]))
        try store.save(Data(), to: destination)
        XCTAssertTrue(store.exists(at: destination))
        XCTAssertFalse(store.hasBytes(at: destination))
        XCTAssertEqual(store.byteSizeIfPresent(at: destination), 0)
    }

    func testInjectedCacheStoreControlsGalleryHydrationRequests() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("DownloadedMediaInjection-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let localStore = LocalStore(testStorageRootURL: root)
        let orgID = UUID()
        _ = try localStore.createOrganization(Organization(id: orgID, name: "Gallery Test"))
        let property = try localStore.createProperty(Property(
            orgId: orgID, folderId: "gallery-test", name: "Gallery Test", address: "100 Test Way"
        ))
        let session = try localStore.upsertSession(Session(propertyID: property.id, status: .draft))
        let fake = FakeDownloadedMediaFileStore(root: root)
        let suite = "DownloadedMediaInjection-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let app = AppState(
            localStore: localStore,
            userDefaults: defaults,
            downloadedMediaFileStore: fake,
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        app._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(id: orgID, name: "Gallery Test", role: "owner")],
            activeOrganizationID: orgID, ready: true
        )
        app._debugRefreshPropertiesLocallyForTests()
        let shot = FastRuntimeShotRecord(
            id: UUID(), sessionID: session.id, propertyID: property.id, orgID: orgID,
            sessionType: .fullDocumentation, capturedAt: Date(), localFilePath: "/missing/photo.jpg",
            originalRelativePath: "Originals/photo.jpg", captureKind: "captured",
            firstCaptureKind: "captured", captureLocationMode: "Exterior", metadataContext: nil
        )
        let request = try XCTUnwrap(app.fastRuntimeGalleryMediaHydrationRequests(
            propertyID: property.id, sessionID: session.id, shots: [shot]
        ).first)
        XCTAssertEqual(request.shotID, shot.id)
        XCTAssertGreaterThan(fake.cacheLookups, 0)
        let cached = fake.galleryCacheURL(
            propertyID: property.id, sessionID: session.id, shotID: shot.id, filename: shot.originalRelativePath
        )
        fake.presentPaths.insert(cached.path)
        XCTAssertTrue(app.fastRuntimeGalleryMediaHydrationRequests(
            propertyID: property.id, sessionID: session.id, shots: [shot]
        ).isEmpty)
    }
}
