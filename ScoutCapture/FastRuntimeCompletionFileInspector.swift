import Foundation

struct FastRuntimeOriginalInspection: Sendable {
    let resolvedURL: URL?
    let byteSize: Int64?
    let usedRelativePath: Bool
}

/// Resolves originals and file sizes for the completion preflight.
protocol FastRuntimeCompletionFileInspecting: Sendable {
    func inspectOriginal(localPath: String, relativePath: String, root: URL?) -> FastRuntimeOriginalInspection
    func pathExists(_ url: URL) -> Bool
    func modificationDate(_ url: URL) -> Date?
}

struct LocalFastRuntimeCompletionFileInspector: FastRuntimeCompletionFileInspecting {
    func pathExists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    func modificationDate(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    func inspectOriginal(localPath: String, relativePath: String, root: URL?) -> FastRuntimeOriginalInspection {
        let fileManager = FileManager.default
        let directURL = URL(fileURLWithPath: localPath, isDirectory: false)
        let relativeURL = root?.appendingPathComponent(relativePath, isDirectory: false)
        let resolvedURL: URL?
        let usedRelativePath: Bool
        if fileManager.fileExists(atPath: directURL.path) {
            resolvedURL = directURL
            usedRelativePath = false
        } else if let relativeURL, fileManager.fileExists(atPath: relativeURL.path) {
            resolvedURL = relativeURL
            usedRelativePath = directURL.path != relativeURL.path
        } else {
            resolvedURL = nil
            usedRelativePath = false
        }
        let byteSize: Int64? = resolvedURL.flatMap { url in
            let attributes = try? fileManager.attributesOfItem(atPath: url.path)
            return attributes?[.size] as? Int64
        }
        return FastRuntimeOriginalInspection(
            resolvedURL: resolvedURL,
            byteSize: byteSize,
            usedRelativePath: usedRelativePath
        )
    }
}
