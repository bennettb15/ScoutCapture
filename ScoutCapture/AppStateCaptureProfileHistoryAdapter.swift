import Foundation

extension AppState: CaptureProfileHistoryReading {
    func storedPropertyCaptureProfile(propertyID: UUID) -> CaptureProfile? {
        if let profile = properties.first(where: { $0.id == propertyID })?.captureProfile ??
            (selectedProperty?.id == propertyID ? selectedProperty?.captureProfile : nil) {
            return profile
        }
        return cameraPropertyCaptureProfilePreference(for: propertyID)
    }
}
