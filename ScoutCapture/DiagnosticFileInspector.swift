import Foundation

struct DiagnosticFileSnapshot {
    let exists: Bool
    let sizeBytes: Int
    let rawText: String?
}

/// Reads files shown by diagnostic screens without tying those screens to local storage.
protocol DiagnosticFileInspecting {
    func fileExists(_ url: URL) -> Bool
    func readDataIfPresent(_ url: URL) -> Data?
    func inspect(_ url: URL) -> DiagnosticFileSnapshot
    func readText(_ url: URL) throws -> String
}

struct LocalDiagnosticFileInspector: DiagnosticFileInspecting {
    func fileExists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    func readDataIfPresent(_ url: URL) -> Data? {
        guard fileExists(url) else { return nil }
        return try? Data(contentsOf: url)
    }

    func inspect(_ url: URL) -> DiagnosticFileSnapshot {
        let fm = FileManager.default
        let exists = fm.fileExists(atPath: url.path)
        let sizeBytes: Int = {
            guard exists,
                  let attrs = try? fm.attributesOfItem(atPath: url.path),
                  let size = attrs[.size] as? NSNumber else { return 0 }
            return size.intValue
        }()
        let rawText: String?
        if exists, let data = try? Data(contentsOf: url) {
            rawText = String(data: data, encoding: .utf8) ?? ""
        } else {
            rawText = nil
        }
        return DiagnosticFileSnapshot(exists: exists, sizeBytes: sizeBytes, rawText: rawText)
    }

    func readText(_ url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
    }
}
