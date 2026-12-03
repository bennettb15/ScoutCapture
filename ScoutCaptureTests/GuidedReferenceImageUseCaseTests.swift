import XCTest
@testable import ScoutCapture

final class GuidedReferenceImageUseCaseTests: XCTestCase {
    func testEncodesAndStoresReferenceForRequestedRow() {
        let rowID = UUID()
        let encoder = ReferenceEncoder(output: Data([4, 5]))
        let store = ReferenceStore()

        let path = GuidedReferenceImageUseCase(encoder: encoder, store: store).save(
            imageData: Data([1, 2, 3]), guidedShotID: rowID
        )

        XCTAssertEqual(path, "/reference.jpg")
        XCTAssertEqual(encoder.inputs, [Data([1, 2, 3])])
        XCTAssertEqual(store.savedData, Data([4, 5]))
        XCTAssertEqual(store.savedID, rowID)
    }

    func testInvalidImageSkipsFileWrite() {
        let store = ReferenceStore()
        XCTAssertNil(GuidedReferenceImageUseCase(
            encoder: ReferenceEncoder(output: nil), store: store
        ).save(imageData: Data(), guidedShotID: UUID()))
        XCTAssertNil(store.savedData)
    }
}

private final class ReferenceEncoder: GuidedReferenceJPEGEncoding {
    let output: Data?
    var inputs: [Data] = []

    init(output: Data?) { self.output = output }

    func jpegData(from imageData: Data) -> Data? {
        inputs.append(imageData)
        return output
    }
}

private final class ReferenceStore: GuidedReferenceImageStoring {
    var savedData: Data?
    var savedID: UUID?

    func saveJPEG(_ data: Data, guidedShotID: UUID) throws -> URL {
        savedData = data
        savedID = guidedShotID
        return URL(fileURLWithPath: "/reference.jpg")
    }
}
