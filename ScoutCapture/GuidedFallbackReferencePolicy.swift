import Foundation

struct GuidedFallbackReferencePolicy {
    func availablePath(
        for guidedShot: GuidedShot,
        fileExists: (String) -> Bool
    ) -> String? {
        [guidedShot.referenceImagePath, guidedShot.referenceImageLocalIdentifier]
            .compactMap { rawPath -> String? in
                let path = rawPath?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return path.isEmpty ? nil : path
            }
            .first(where: fileExists)
    }
}
