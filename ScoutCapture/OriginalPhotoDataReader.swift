import Foundation

/// Resolves a local original-photo identifier to bytes for Guided reference backfill.
protocol OriginalPhotoDataReading {
    func data(for localIdentifier: String) -> Data?
}

struct LocalOriginalPhotoDataReader: OriginalPhotoDataReading {
    func data(for localIdentifier: String) -> Data? {
        let trimmed = localIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return try? Data(contentsOf: URL(fileURLWithPath: trimmed))
    }
}
