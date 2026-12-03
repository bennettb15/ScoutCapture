import Foundation

extension AppState: GuidedReferenceImageStoring {
    func saveJPEG(_ data: Data, guidedShotID: UUID) throws -> URL {
        try cameraSaveGuidedReferenceJPEG(data, guidedShotID: guidedShotID)
    }
}
