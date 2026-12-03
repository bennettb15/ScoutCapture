import Foundation

enum GalleryChecklistKey {
    static func make(
        building: String?,
        elevation: String?,
        detailType: String?,
        angleIndex: Int?
    ) -> String? {
        let b = building?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let e = CanonicalElevation.normalize(elevation)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let d = detailType?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let a = max(1, angleIndex ?? 1)
        guard !b.isEmpty, !e.isEmpty, !d.isEmpty else { return nil }
        return "\(b)|\(e)|\(d)|\(a)"
    }
}
