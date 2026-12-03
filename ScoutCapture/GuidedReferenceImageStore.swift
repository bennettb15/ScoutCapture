import Foundation

/// Stores a locally encoded reference image for a Guided checklist row.
protocol GuidedReferenceImageStoring {
    func saveJPEG(_ data: Data, guidedShotID: UUID) throws -> URL
}

struct LocalGuidedReferenceImageStore: GuidedReferenceImageStoring {
    let store: LocalStore
    var fileManager: FileManager = .default

    func saveJPEG(_ data: Data, guidedShotID: UUID) throws -> URL {
        let directory = store.rootURL().appendingPathComponent("guided-references", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("\(guidedShotID.uuidString).jpg", isDirectory: false)
        try data.write(to: url, options: .atomic)
        return url
    }
}
