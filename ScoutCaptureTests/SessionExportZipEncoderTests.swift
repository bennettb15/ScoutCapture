import XCTest
@testable import ScoutCapture

private struct RecordingSessionExportZipEncoder: SessionExportZipEncoding {
    func encode(entries: [StorageRoot.ExportZipEntry], timestampMode: SessionExportZipTimestampMode) -> Data {
        Data("replacement-encoder".utf8)
    }
}

@MainActor
final class SessionExportZipEncoderTests: XCTestCase {
    func testStoredEncoderProducesStandardUncompressedEntry() {
        let entry = StorageRoot.ExportZipEntry(
            path: "file.txt",
            data: Data("abc".utf8),
            modifiedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let archive = [UInt8](StoredSessionExportZipEncoder().encode(entries: [entry]))

        func u16(_ offset: Int) -> Int {
            Int(archive[offset]) | (Int(archive[offset + 1]) << 8)
        }
        func u32(_ offset: Int) -> UInt32 {
            UInt32(archive[offset]) | (UInt32(archive[offset + 1]) << 8) |
                (UInt32(archive[offset + 2]) << 16) | (UInt32(archive[offset + 3]) << 24)
        }

        XCTAssertEqual(u32(0), 0x04034B50)
        XCTAssertEqual(u16(8), 0) // stored, no compression
        XCTAssertEqual(u32(14), 0x352441C2) // CRC-32 for "abc"
        XCTAssertEqual(u32(18), 3)
        XCTAssertEqual(u32(22), 3)
        XCTAssertEqual(String(decoding: archive[30..<38], as: UTF8.self), "file.txt")
        XCTAssertEqual(String(decoding: archive[38..<41], as: UTF8.self), "abc")
        XCTAssertEqual(u32(41), 0x02014B50)
        XCTAssertEqual(u32(archive.count - 22), 0x06054B50)
        XCTAssertEqual(u16(archive.count - 12), 1)
    }

    func testGalleryModeOmitsBothZIPTimestampFields() {
        let entry = StorageRoot.ExportZipEntry(
            path: "file.txt",
            data: Data("abc".utf8),
            modifiedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let archive = [UInt8](StoredSessionExportZipEncoder().encode(entries: [entry], timestampMode: .omit))
        func u16(_ offset: Int) -> Int {
            Int(archive[offset]) | (Int(archive[offset + 1]) << 8)
        }

        XCTAssertEqual(u16(10), 0) // local DOS time
        XCTAssertEqual(u16(12), 0) // local DOS date
        XCTAssertEqual(u16(51), 0) // central-directory DOS time
        XCTAssertEqual(u16(53), 0) // central-directory DOS date
        XCTAssertEqual(String(decoding: archive[38..<41], as: UTF8.self), "abc")
    }

    func testAppStateSuppliesInjectedEncoder() throws {
        let suite = "SessionExportZipEncoder-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            sessionExportZipEncoder: RecordingSessionExportZipEncoder(),
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }

        XCTAssertEqual(app.makeSessionExportZipEncoder().encode(entries: []), Data("replacement-encoder".utf8))
    }
}
