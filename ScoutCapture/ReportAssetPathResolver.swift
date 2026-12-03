import Foundation

/// Resolves local report photo paths used by camera panels and gallery previews.
enum ReportAssetPathResolver {
    static func fileExists(atPath path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
    }

    static func fileSizeBytes(atPath path: String) -> Int {
        ((try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber) ?? nil)?.intValue ?? 0
    }

    static func reportAsset(from localIdentifier: String?) -> ReportAsset? {
        let trimmed = localIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return nil }
        if let byPath = reportAsset(fromPath: trimmed) {
            return byPath
        }
        if let resolvedPath = resolveLegacyAssetPath(for: trimmed) {
            return reportAsset(fromPath: resolvedPath)
        }
        return nil
    }

    static func reportAsset(fromPath path: String) -> ReportAsset? {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let url = URL(fileURLWithPath: trimmed)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let created = (attrs?[.creationDate] as? Date) ?? (attrs?[.modificationDate] as? Date)
        return ReportAsset(
            localIdentifier: url.path,
            fileURL: url,
            creationDate: created,
            pixelWidth: 0,
            pixelHeight: 0,
            originalFilename: url.lastPathComponent
        )
    }

    static func requestUbiquitousDownloadIfNeeded(path: String) {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let url = URL(fileURLWithPath: trimmed)
        let fm = FileManager.default
        guard fm.isUbiquitousItem(at: url) else { return }
        try? fm.startDownloadingUbiquitousItem(at: url)
    }

    private static func resolveLegacyAssetPath(for identifier: String) -> String? {
        let fm = FileManager.default
        let needle = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        let needleStem = URL(fileURLWithPath: needle).deletingPathExtension().lastPathComponent
        guard !needleStem.isEmpty else { return nil }

        for scoutRoot in StorageRoot.scoutRootCandidates() {
            let propertiesRoot = scoutRoot.appendingPathComponent("Properties", isDirectory: true)
            guard let propertyDirs = try? fm.contentsOfDirectory(at: propertiesRoot, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
                continue
            }

            for propertyDir in propertyDirs {
                let sessionsDir = propertyDir.appendingPathComponent("Sessions", isDirectory: true)
                guard let sessionDirs = try? fm.contentsOfDirectory(at: sessionsDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
                    continue
                }
                for sessionDir in sessionDirs {
                    let originals = sessionDir.appendingPathComponent("Originals", isDirectory: true)
                    guard let files = try? fm.contentsOfDirectory(at: originals, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
                        continue
                    }
                    if let match = files.first(where: { file in
                        let name = file.lastPathComponent
                        let stem = file.deletingPathExtension().lastPathComponent
                        return name == needle || stem == needle || stem == needleStem
                    }) {
                        return match.path
                    }
                }
            }
        }
        return nil
    }

}
