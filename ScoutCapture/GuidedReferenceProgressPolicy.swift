import Foundation

struct GuidedReferenceProgressPolicy {
    func updatedKeys(
        guidedShots: [GuidedShot],
        referenceKeys: Set<String>,
        currentSessionID: UUID,
        isCaptured: (Shot?) -> Bool
    ) -> Set<String> {
        let matchPolicy = GuidedReferenceMatchPolicy()
        return Set(guidedShots.compactMap { guidedShot -> String? in
            let key = matchPolicy.key(for: guidedShot)
            guard referenceKeys.contains(key) else { return nil }
            if guidedShot.skipReason != nil && guidedShot.skipSessionID == currentSessionID {
                return key
            }
            return isCaptured(guidedShot.shot) ? key : nil
        })
    }
}
