import Foundation

enum SessionExportZipInspectionError: Error {
    case endRecordMissing
    case endRecordTruncated
}

/// Reads entry names from a finished stored ZIP archive for export verification.
protocol SessionExportZipInspecting {
    func entryPaths(at url: URL) throws -> [String]
}

struct StoredSessionExportZipInspector: SessionExportZipInspecting {
    func entryPaths(at url: URL) throws -> [String] {
        let bytes = [UInt8](try Data(contentsOf: url))
        let signature: [UInt8] = [0x50, 0x4B, 0x05, 0x06]
        guard let endIndex = bytes.lastIndex(of: signature[0]).flatMap({ last -> Int? in
            var cursor = last
            while cursor >= 0 {
                if cursor + 3 < bytes.count,
                   bytes[cursor...cursor + 3].elementsEqual(signature) {
                    return cursor
                }
                if cursor == 0 { break }
                cursor -= 1
            }
            return nil
        }) else {
            throw SessionExportZipInspectionError.endRecordMissing
        }
        guard endIndex + 22 <= bytes.count else {
            throw SessionExportZipInspectionError.endRecordTruncated
        }

        func u16(_ offset: Int) -> Int {
            Int(bytes[offset]) | (Int(bytes[offset + 1]) << 8)
        }
        func u32(_ offset: Int) -> Int {
            Int(bytes[offset]) |
                (Int(bytes[offset + 1]) << 8) |
                (Int(bytes[offset + 2]) << 16) |
                (Int(bytes[offset + 3]) << 24)
        }

        let totalEntries = u16(endIndex + 10)
        var cursor = u32(endIndex + 16)
        var paths: [String] = []
        paths.reserveCapacity(totalEntries)
        while paths.count < totalEntries, cursor + 46 <= bytes.count {
            guard u32(cursor) == 0x02014B50 else { break }
            let nameLength = u16(cursor + 28)
            let extraLength = u16(cursor + 30)
            let commentLength = u16(cursor + 32)
            let nameStart = cursor + 46
            let nameEnd = nameStart + nameLength
            guard nameEnd <= bytes.count else { break }
            paths.append(String(bytes: bytes[nameStart..<nameEnd], encoding: .utf8) ?? "")
            cursor = nameEnd + extraLength + commentLength
        }
        return paths
    }
}
