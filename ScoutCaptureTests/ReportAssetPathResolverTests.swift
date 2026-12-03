import XCTest
@testable import ScoutCapture

final class ReportAssetPathResolverTests: XCTestCase {
    func testLocalPathResolvesReportAssetAndMissingPathDoesNot() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ReportAssetPath-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let photo = root.appendingPathComponent("photo.jpg")
        try Data([1, 2, 3]).write(to: photo)

        let asset = try XCTUnwrap(ReportAssetPathResolver.reportAsset(from: photo.path))
        XCTAssertEqual(asset.fileURL, photo)
        XCTAssertEqual(asset.originalFilename, "photo.jpg")
        XCTAssertNil(ReportAssetPathResolver.reportAsset(fromPath: root.appendingPathComponent("missing.jpg").path))
    }
}
