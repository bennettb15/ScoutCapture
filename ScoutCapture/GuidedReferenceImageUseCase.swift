import Foundation
import UIKit

protocol GuidedReferenceJPEGEncoding {
    func jpegData(from imageData: Data) -> Data?
}

struct UIKitGuidedReferenceJPEGEncoder: GuidedReferenceJPEGEncoding {
    func jpegData(from imageData: Data) -> Data? {
        UIImage(data: imageData)?.jpegData(compressionQuality: 0.60)
    }
}

struct GuidedReferenceImageUseCase {
    let encoder: any GuidedReferenceJPEGEncoding
    let store: any GuidedReferenceImageStoring

    func save(imageData: Data, guidedShotID: UUID) -> String? {
        guard let jpeg = encoder.jpegData(from: imageData) else { return nil }
        return try? store.saveJPEG(jpeg, guidedShotID: guidedShotID).path
    }
}
