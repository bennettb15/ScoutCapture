import Foundation

struct GuidedRetiredPropertyLookupUseCase {
    let guidedReader: any GalleryBaselineGuidedReading
    let restore: GuidedRetiredRestoreUseCase

    func rows(propertyID: UUID) -> [GuidedShot] {
        let saved = (try? guidedReader.cameraGuidedShots(propertyID: propertyID)) ?? []
        return restore.restorableRows(from: saved, propertyID: propertyID)
    }
}
