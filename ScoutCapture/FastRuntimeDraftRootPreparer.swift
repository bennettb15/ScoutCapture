import Foundation

/// Prepares durable draft files before the draft summary is published.
protocol FastRuntimeDraftRootPreparing: Sendable {
    func prepare(stableRoot: URL, temporaryRoot: URL?) async throws
}

struct FileFastRuntimeDraftRootPreparer: FastRuntimeDraftRootPreparing {
    func prepare(stableRoot: URL, temporaryRoot: URL?) async throws {
        try await Task.detached(priority: .userInitiated) {
            let fileManager = FileManager.default
            let parent = stableRoot.deletingLastPathComponent()
            try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)

            if fileManager.fileExists(atPath: stableRoot.path) {
                let temporaryPath = temporaryRoot?.standardizedFileURL.path
                let stablePath = stableRoot.standardizedFileURL.path
                if temporaryPath != stablePath {
                    try fileManager.removeItem(at: stableRoot)
                }
            }

            if let temporaryRoot,
               fileManager.fileExists(atPath: temporaryRoot.path),
               temporaryRoot.standardizedFileURL.path != stableRoot.standardizedFileURL.path {
                do {
                    try fileManager.moveItem(at: temporaryRoot, to: stableRoot)
                } catch {
                    try fileManager.copyItem(at: temporaryRoot, to: stableRoot)
                    try? fileManager.removeItem(at: temporaryRoot)
                }
            } else {
                try fileManager.createDirectory(at: stableRoot, withIntermediateDirectories: true)
                try fileManager.createDirectory(
                    at: stableRoot.appendingPathComponent("Originals", isDirectory: true),
                    withIntermediateDirectories: true
                )
                try fileManager.createDirectory(
                    at: stableRoot.appendingPathComponent("Metadata", isDirectory: true),
                    withIntermediateDirectories: true
                )
            }
        }.value
    }
}
