import XCTest
@testable import ScoutCapture

final class FastRuntimeCaptureContextStoreTests: XCTestCase {
    func testPreparedContextRecoversFromNestedFolderAndSkipsCorruptFile() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("FastCaptureContext-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let context = ActiveCaptureContext(
            sessionID: UUID(), propertyID: UUID(), orgID: UUID(),
            sessionType: .fullDocumentation, fullDocumentationMode: .completeCapture,
            ownerUserID: UUID(), ownerEmail: "test@example.com", ownerDeviceID: "device-test",
            createdAt: Date(timeIntervalSinceReferenceDate: 1_000), status: .draft,
            statusReason: "capture"
        )
        let store = FileFastRuntimeCaptureContextStore()
        let draftRoot = root.appendingPathComponent("property/session", isDirectory: true)
        try store.prepare(at: draftRoot, context: context)
        XCTAssertTrue(FileManager.default.fileExists(atPath: draftRoot.appendingPathComponent("Originals").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: draftRoot.appendingPathComponent("Stamped").path))
        XCTAssertEqual(store.loadTempContexts(at: root), [context])

        let corrupt = root.appendingPathComponent("other/Metadata/active-capture-context.json")
        try FileManager.default.createDirectory(at: corrupt.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Data("not-json".utf8).write(to: corrupt)
        XCTAssertEqual(store.countContextFiles(at: root), 2)
        XCTAssertEqual(store.loadTempContexts(at: root), [context])
    }
}
