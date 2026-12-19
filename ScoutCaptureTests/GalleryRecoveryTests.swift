import XCTest
@testable import ScoutCapture

@MainActor
final class GalleryRecoveryTests: XCTestCase {
    func testRetryAndReadbackBeforeRetirement() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        for dir in ["Originals","Metadata"] {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(dir), withIntermediateDirectories: true)
        }
        let key = DraftIdentity(propertyID: UUID(), sessionID: UUID())
        let photo = FastRuntimeShotRecord(id: UUID(), sessionID: key.sessionID, propertyID: key.propertyID,
            orgID: UUID(), sessionType: .fullDocumentation, capturedAt: Date(), localFilePath: "",
            originalRelativePath: "Originals/test.jpg", captureKind: "regular", firstCaptureKind: "regular")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode([photo]).write(to: root.appendingPathComponent("Metadata/fast-lane-shots.json"))
        let bytes = Data([255,216,255,1,2,3])
        let url = root.appendingPathComponent(photo.originalRelativePath)
        try bytes.write(to: url)
        var actions = [String]()
        func run(_ readback: Data) async throws {
            try await GalleryRecovery.archive(folder: root, key: key, count: 1, request: { action, manifest in
                actions.append(action)
                XCTAssertEqual(manifest.first?.id, photo.id.uuidString.lowercased())
                return action == "stage" ? "staged" : "stored"
            }, upload: { _,_ in throw URLError(.timedOut) }, download: { _ in readback })
        }
        do { try await run(Data([255,216,255,1,2,4])); XCTFail("Bad checksum") } catch {}
        XCTAssertEqual(actions, ["stage"])
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        try await run(bytes)
        XCTAssertEqual(actions, ["stage","stage","finish"])
        let hash = GalleryOriginal.hash(bytes)
        let path = "sessions/\(key.sessionID.uuidString.lowercased())/shots/\(photo.id.uuidString.lowercased())/test.jpg"
        try await GalleryRecovery.archive(folder: root, key: key, count: 1,
            preserved: ["\(photo.id.uuidString.lowercased())-\(hash)": path],
            request: { action, _ in action == "stage" ? "staged" : "stored" },
            upload: { _, _ in XCTFail("Already uploaded original must be reused") },
            download: { requested in XCTAssertEqual(requested, path); return bytes })
        try bytes.write(to: root.appendingPathComponent("Originals/extra.jpg"))
        XCTAssertThrowsError(try GalleryRecovery.inventory(folder: root, key: key, expected: 1))
    }
}
