import Foundation

enum GalleryGuidedDeletionPolicy {
    static func updatedRows(
        _ rows: [GuidedShot],
        deletedImageIDs: Set<String>,
        deletedShotIDs: Set<UUID>,
        isBaselineSession: Bool,
        baselineKeys: Set<String>
    ) -> [GuidedShot]? {
        var guided = rows
        var didChange = false
        if isBaselineSession {
            let before = guided.count
            guided.removeAll { item in
                let imageID = item.shot?.imageLocalIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let shotID = item.shot?.id
                if deletedImageIDs.contains(imageID) { return true }
                if let shotID, deletedShotIDs.contains(shotID) { return true }
                return false
            }
            didChange = guided.count != before
        } else {
            var toRemoveIDs = Set<UUID>()
            for index in guided.indices {
                let imageID = guided[index].shot?.imageLocalIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let shotID = guided[index].shot?.id
                let matchesDeletedCapture = deletedImageIDs.contains(imageID)
                    || (shotID.map { deletedShotIDs.contains($0) } ?? false)
                guard matchesDeletedCapture else { continue }
                let key = GalleryChecklistKey.make(
                    building: guided[index].building,
                    elevation: guided[index].targetElevation,
                    detailType: guided[index].detailType,
                    angleIndex: guided[index].angleIndex
                )
                let isExistingTemplateItem = key.map { baselineKeys.contains($0) } ?? false
                if isExistingTemplateItem {
                    guided[index].shot = nil
                    guided[index].isCompleted = false
                } else {
                    toRemoveIDs.insert(guided[index].id)
                }
                didChange = true
            }
            if !toRemoveIDs.isEmpty {
                guided.removeAll { toRemoveIDs.contains($0.id) }
            }
        }
        return didChange ? GuidedAnglePolicy.normalizedWithStableAngles(guided) : nil
    }
}
