import XCTest
@testable import ScoutCapture

private final class FakeFastRuntimeDraftIndexStore: FastRuntimeDraftIndexStoring {
    let entries: [UUID: FastRuntimeSavedDraftSummary]
    private(set) var loadCount = 0

    init(entries: [UUID: FastRuntimeSavedDraftSummary]) { self.entries = entries }
    func load() -> [UUID: FastRuntimeSavedDraftSummary] {
        loadCount += 1
        return entries
    }
    func save(_ summaries: [FastRuntimeSavedDraftSummary]) throws {}
    func delete() -> Bool { false }
}

@MainActor
final class FastRuntimeDraftIndexStoreTests: XCTestCase {
    private func summary(propertyID: UUID, updatedAt: Date) -> FastRuntimeSavedDraftSummary {
        FastRuntimeSavedDraftSummary(
            propertyID: propertyID, sessionID: UUID(), orgID: nil,
            sessionType: .fullDocumentation, fullDocumentationMode: .completeCapture,
            ownerUserID: nil, ownerEmail: nil, ownerDeviceID: nil,
            createdAt: updatedAt.addingTimeInterval(-60), updatedAt: updatedAt,
            photoCount: 2, lastLocationMode: "exterior", lastMetadataContext: nil,
            draftRootPath: "/test/draft", metadataPath: "/test/draft/Metadata/fast-lane-shots.json"
        )
    }

    func testFileAdapterKeepsLegacyJSONOrderingAndDeletesIndex() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("FastDraftIndex-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let indexURL = root.appendingPathComponent("fast-lane-draft-index.json")
        let store = FileFastRuntimeDraftIndexStore(indexURLOverride: indexURL)
        let older = summary(propertyID: UUID(), updatedAt: Date(timeIntervalSinceReferenceDate: 100))
        let newer = summary(propertyID: UUID(), updatedAt: Date(timeIntervalSinceReferenceDate: 200))

        XCTAssertTrue(store.load().isEmpty)
        try store.save([older, newer])
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let saved = try decoder.decode([FastRuntimeSavedDraftSummary].self, from: Data(contentsOf: indexURL))
        XCTAssertEqual(saved.map(\.propertyID), [newer.propertyID, older.propertyID])
        XCTAssertEqual(store.load()[older.propertyID], older)
        XCTAssertEqual(store.load()[newer.propertyID], newer)
        XCTAssertTrue(store.delete())
        XCTAssertTrue(store.load().isEmpty)
        XCTAssertFalse(store.delete())
    }

    func testAppStateLoadsInjectedDraftIndex() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("FastDraftIndexInjection-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "FastDraftIndexInjection-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let entry = summary(propertyID: UUID(), updatedAt: Date())
        let fake = FakeFastRuntimeDraftIndexStore(entries: [entry.propertyID: entry])
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root), userDefaults: defaults,
            fastRuntimeDraftIndexStore: fake, environment: [:], disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        XCTAssertEqual(fake.loadCount, 1)
        XCTAssertEqual(app.fastRuntimeDraftsByPropertyID[entry.propertyID], entry)
    }
}
