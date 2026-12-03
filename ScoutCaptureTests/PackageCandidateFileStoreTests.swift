import XCTest
@testable import ScoutCapture

final class PackageCandidateFileStoreTests: XCTestCase {
    func testCandidatePlacementAndCleanupStayInsideSuppliedRoot() throws {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("PackageCandidate-\(UUID().uuidString)", isDirectory: true)
        let candidate = root.appendingPathComponent("Candidate", isDirectory: true)
        let file = candidate.appendingPathComponent("photo.jpg")
        defer { try? FileManager.default.removeItem(at: root) }

        let store = LocalPackageCandidateFileStore()
        XCTAssertFalse(store.exists(at: file))
        XCTAssertNil(store.loadIfPresent(at: file))

        try store.prepareDirectory(at: candidate)
        try store.write(Data([1, 2, 3]), to: file)
        XCTAssertTrue(store.exists(at: file))
        XCTAssertEqual(store.loadIfPresent(at: file), Data([1, 2, 3]))
        XCTAssertEqual(store.contents(at: candidate), ["photo.jpg"])

        try store.remove(at: file)
        XCTAssertEqual(store.contents(at: candidate), [])
        try store.remove(at: candidate)
        XCTAssertFalse(store.exists(at: candidate))
    }
}
