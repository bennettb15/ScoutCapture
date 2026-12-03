import Foundation

/// Marks a local draft whose cloud claim moved to another device.
protocol FastRuntimeClaimTransferMarkerStoring {
    func exists(at rootPath: String) -> Bool
    func mark(at root: URL) throws
    func clear(at root: URL) throws
}

struct FileFastRuntimeClaimTransferMarkerStore: FastRuntimeClaimTransferMarkerStoring {
    func exists(at rootPath: String) -> Bool {
        FileManager.default.fileExists(atPath: markerURL(root: URL(fileURLWithPath: rootPath, isDirectory: true)).path)
    }

    func mark(at root: URL) throws {
        try Data(Date().ISO8601Format().utf8).write(to: markerURL(root: root), options: .atomic)
    }

    func clear(at root: URL) throws {
        try FileManager.default.removeItem(at: markerURL(root: root))
    }

    private func markerURL(root: URL) -> URL {
        root.appendingPathComponent("Metadata/claim-transferred", isDirectory: false)
    }
}
