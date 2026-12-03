import XCTest
@testable import ScoutCapture

private struct FixedReportAssetImageDecoder: ReportAssetImageDecoding {
    let image: UIImage

    func thumbnail(at url: URL, pixelSize: CGFloat) -> UIImage? { image }
    func fullImage(at url: URL) -> UIImage? { image }
}

@MainActor
final class ReportAssetImageDecoderTests: XCTestCase {
    func testLocalDecoderReadsFullImageAndBoundedThumbnail() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ReportImageDecoder-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("photo.png")
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 80), format: format).image { context in
            UIColor.red.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 100, height: 80))
        }
        try XCTUnwrap(image.pngData()).write(to: url)
        let decoder = LocalReportAssetImageDecoder()

        XCTAssertEqual(decoder.fullImage(at: url)?.size.width, 100)
        let thumbnail = try XCTUnwrap(decoder.thumbnail(at: url, pixelSize: 40)?.cgImage)
        XCTAssertLessThanOrEqual(max(thumbnail.width, thumbnail.height), 40)
        XCTAssertNil(decoder.fullImage(at: root.appendingPathComponent("missing.png")))
    }

    func testAssetCacheUsesInjectedDecoderForFullImage() {
        let expected = UIImage()
        let cache = AssetImageCache(decoder: FixedReportAssetImageDecoder(image: expected))
        let asset = ReportAsset(
            localIdentifier: "injected",
            fileURL: URL(fileURLWithPath: "/missing/photo.jpg"),
            creationDate: nil,
            pixelWidth: 0,
            pixelHeight: 0,
            originalFilename: "photo.jpg"
        )
        let completion = expectation(description: "full image decoded")

        cache.requestFull(for: asset) { image in
            XCTAssertTrue(image === expected)
            completion.fulfill()
        }
        wait(for: [completion], timeout: 3)
    }
}
