import Foundation

enum FastRuntimePrototypeStoragePaths {
    static func draftsRootURL() throws -> URL {
        try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        .appendingPathComponent("ScoutCaptureFastRuntimeDrafts", isDirectory: true)
    }

    static func temporaryRootURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("ScoutCaptureFastRuntimePrototype", isDirectory: true)
    }
}
