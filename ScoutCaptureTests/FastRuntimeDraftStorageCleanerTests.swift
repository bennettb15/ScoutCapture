import XCTest
@testable import ScoutCapture

final class FastRuntimeDraftStorageCleanerTests: XCTestCase {
    func testPrototypeRootRemovalHandlesMissingRootAndLeavesSibling() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("PrototypeCleanup-\(UUID().uuidString)", isDirectory: true)
        let draft = root.appendingPathComponent("draft", isDirectory: true)
        let sibling = root.appendingPathComponent("sibling", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: draft, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: sibling, withIntermediateDirectories: true)

        let cleaner = FileFastRuntimeDraftStorageCleaner()
        XCTAssertTrue(cleaner.exists(at: draft))
        XCTAssertTrue(try cleaner.removeRootIfPresent(at: draft))
        XCTAssertFalse(cleaner.exists(at: draft))
        XCTAssertFalse(try cleaner.removeRootIfPresent(at: draft))
        XCTAssertTrue(cleaner.exists(at: sibling))
    }

    private func context(propertyID: UUID, sessionID: UUID) -> ActiveCaptureContext {
        ActiveCaptureContext(
            sessionID: sessionID, propertyID: propertyID, orgID: UUID(),
            sessionType: .fullDocumentation, fullDocumentationMode: .completeCapture,
            ownerUserID: nil, ownerEmail: nil, ownerDeviceID: "test-device",
            createdAt: Date(), status: .completed, statusReason: "test"
        )
    }

    func testCompletionRemovesOnlyExactOwnedSessionRoots() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("DraftCleanup-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let draftsRoot = root.appendingPathComponent("drafts", isDirectory: true)
        let tempRoot = root.appendingPathComponent("temp", isDirectory: true)
        let propertyID = UUID()
        let sessionID = UUID()
        let stable = draftsRoot.appendingPathComponent("Drafts/\(propertyID.uuidString)/\(sessionID.uuidString)")
        let temp = tempRoot.appendingPathComponent("\(propertyID.uuidString)/\(sessionID.uuidString)")
        let outside = root.appendingPathComponent("unrelated", isDirectory: true)
        for folder in [stable, temp, outside] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let saved = FastRuntimeSavedDraftSummary(
            propertyID: propertyID, sessionID: sessionID, orgID: nil,
            sessionType: .fullDocumentation, fullDocumentationMode: .completeCapture,
            ownerUserID: nil, ownerEmail: nil, ownerDeviceID: nil,
            createdAt: Date(), updatedAt: Date(), photoCount: 1,
            lastLocationMode: nil, lastMetadataContext: nil,
            draftRootPath: outside.path, metadataPath: outside.appendingPathComponent("shots.json").path
        )
        let cleaner = FileFastRuntimeDraftStorageCleaner()
        XCTAssertEqual(cleaner.removeCompletionRoots(
            storageRoot: temp, summary: saved, context: context(propertyID: propertyID, sessionID: sessionID),
            draftsRoot: draftsRoot, tempRoot: tempRoot
        ), 2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: stable.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: temp.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: outside.path))
    }

    func testPruneSparesCompletionMarkerExcludedSessionAndRecentFolder() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("DraftPrune-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let tempRoot = root.appendingPathComponent("temp", isDirectory: true)
        let propertyRoot = tempRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let old = propertyRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let protected = propertyRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let excludedID = UUID()
        let excluded = propertyRoot.appendingPathComponent(excludedID.uuidString, isDirectory: true)
        let recent = propertyRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        for folder in [old, protected, excluded, recent] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let marker = protected.appendingPathComponent("Metadata/complete-requested-at.json")
        try FileManager.default.createDirectory(at: marker.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Data("complete".utf8).write(to: marker)
        let now = Date()
        for folder in [old, protected, excluded] {
            try FileManager.default.setAttributes(
                [.modificationDate: now.addingTimeInterval(-500)], ofItemAtPath: folder.path
            )
        }
        let cleaner = FileFastRuntimeDraftStorageCleaner()
        XCTAssertEqual(cleaner.pruneStaleTempRoots(
            at: tempRoot, now: now, excludingSessionID: excludedID, olderThan: 100
        ), 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: old.path))
        for folder in [protected, excluded, recent] {
            XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path))
        }
    }
}
