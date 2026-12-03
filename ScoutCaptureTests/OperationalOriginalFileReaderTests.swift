import XCTest
@testable import ScoutCapture

final class OperationalOriginalFileReaderTests: XCTestCase {
    func testPreflightCanReadPresenceSizeAndMappedBytes() throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("OriginalReader-\(UUID().uuidString).jpg")
        let bytes = Data([0x01, 0x02, 0x03, 0x04])
        try bytes.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }

        let reader = LocalOperationalOriginalFileReader()
        XCTAssertTrue(reader.exists(at: file))
        XCTAssertEqual(reader.byteSizeIfPresent(at: file), Int64(bytes.count))
        XCTAssertEqual(try reader.loadMapped(at: file), bytes)

        try FileManager.default.removeItem(at: file)
        XCTAssertFalse(reader.exists(at: file))
        XCTAssertNil(reader.byteSizeIfPresent(at: file))
        XCTAssertThrowsError(try reader.loadMapped(at: file))
    }
}
