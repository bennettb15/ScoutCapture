import XCTest
@testable import ScoutCapture

final class FastLanePhotoAssetFactoryTests: XCTestCase {
    func testCreatesViewerAssetOnlyForExistingLocalOriginal() {
        let path = "/draft/Originals/photo.jpg"
        let capturedAt = Date(timeIntervalSince1970: 123)
        let factory = FastLanePhotoAssetFactory(fileExists: { $0 == path })
        let asset = factory.asset(localPath: path, creationDate: capturedAt)
        XCTAssertEqual(asset?.localIdentifier, path)
        XCTAssertEqual(asset?.fileURL.path, path)
        XCTAssertEqual(asset?.originalFilename, "photo.jpg")
        XCTAssertEqual(asset?.creationDate, capturedAt)
        XCTAssertNil(factory.asset(localPath: "/draft/Originals/missing.jpg", creationDate: nil))
    }
}
