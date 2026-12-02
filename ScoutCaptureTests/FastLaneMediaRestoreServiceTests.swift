import XCTest
@testable import ScoutCapture

@MainActor
final class FastLaneMediaRestoreServiceTests: XCTestCase {
    private final class Backend: FastLaneMediaRestoreBackend {
        var galleryRequests: [FastLaneMediaRestoreRequest] = []
        var guidedRequests: [FastLaneMediaRestoreRequest] = []
        var galleryResult = true
        var guidedResult = false

        func restoreGallery(_ requests: [FastLaneMediaRestoreRequest]) async -> Bool {
            galleryRequests = requests
            return galleryResult
        }

        func restoreGuidedHistorical(_ requests: [FastLaneMediaRestoreRequest]) async -> Bool {
            guidedRequests = requests
            return guidedResult
        }
    }

    private func request() -> FastLaneMediaRestoreRequest {
        FastLaneMediaRestoreRequest(
            propertyID: UUID(), sessionID: UUID(), shotID: UUID(),
            relativePathOverride: "Originals/photo.jpg"
        )
    }

    func testGalleryRestoreDeduplicatesAndReturnsBackendResult() async {
        let backend = Backend()
        let service = FastLaneMediaRestoreService(backend: backend)
        let item = request()
        let result = await service.restore([item, item], source: .gallery)
        XCTAssertTrue(result)
        XCTAssertEqual(backend.galleryRequests, [item])
        XCTAssertTrue(backend.guidedRequests.isEmpty)
    }

    func testGuidedHistoricalRestoreUsesItsOwnBackendPath() async {
        let backend = Backend()
        let service = FastLaneMediaRestoreService(backend: backend)
        let item = request()
        let result = await service.restore([item], source: .guidedHistorical)
        XCTAssertFalse(result)
        XCTAssertEqual(backend.guidedRequests, [item])
        XCTAssertTrue(backend.galleryRequests.isEmpty)
    }

    func testEmptyRequestDoesNotCallBackend() async {
        let backend = Backend()
        let service = FastLaneMediaRestoreService(backend: backend)
        let result = await service.restore([], source: .gallery)
        XCTAssertFalse(result)
        XCTAssertTrue(backend.galleryRequests.isEmpty)
        XCTAssertTrue(backend.guidedRequests.isEmpty)
    }
}
