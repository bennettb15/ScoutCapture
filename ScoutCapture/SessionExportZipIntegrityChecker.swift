import Foundation

struct SessionExportZipIntegrityResult {
    let actualPaths: Set<String>
    let missingPaths: Set<String>
}

/// Checks the expected contents of a session export without depending on its ZIP implementation.
protocol SessionExportZipIntegrityChecking {
    func check(entryPaths: [String], expectedPaths: Set<String>, rootFolderName: String) -> SessionExportZipIntegrityResult
}

struct DefaultSessionExportZipIntegrityChecker: SessionExportZipIntegrityChecking {
    func check(entryPaths: [String], expectedPaths: Set<String>, rootFolderName: String) -> SessionExportZipIntegrityResult {
        let normalizedExpected = Set(expectedPaths.map {
            $0.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        })
        let actual = Set(entryPaths.compactMap { path -> String? in
            let normalized = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !normalized.isEmpty else { return nil }
            if normalized == rootFolderName { return nil }
            let prefix = "\(rootFolderName)/"
            if normalized.hasPrefix(prefix) {
                return String(normalized.dropFirst(prefix.count))
            }
            return normalized
        })
        return SessionExportZipIntegrityResult(
            actualPaths: actual,
            missingPaths: normalizedExpected.subtracting(actual)
        )
    }
}
