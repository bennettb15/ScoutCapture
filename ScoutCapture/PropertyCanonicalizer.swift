import Foundation

protocol PropertyCanonicalizing {
    func canonicalize(_ properties: [Property]) -> [Property]
    func ordered(_ properties: [Property]) -> [Property]
    func isOrderedBefore(_ lhs: Property, _ rhs: Property) -> Bool
}

struct PropertyCanonicalizer: PropertyCanonicalizing {
    func canonicalize(_ properties: [Property]) -> [Property] {
        var uniqueByID: [UUID: Property] = [:]
        var positionByID: [UUID: Int] = [:]
        for (index, property) in properties.enumerated() {
            guard let existing = uniqueByID[property.id] else {
                uniqueByID[property.id] = property
                positionByID[property.id] = index
                continue
            }
            let existingPosition = positionByID[property.id] ?? -1
            if shouldPrefer(
                property,
                over: existing,
                newPosition: index,
                existingPosition: existingPosition
            ) {
                uniqueByID[property.id] = property
                positionByID[property.id] = index
            }
        }
        return ordered(Array(uniqueByID.values))
    }

    func ordered(_ properties: [Property]) -> [Property] {
        properties.sorted(by: isOrderedBefore)
    }

    private func shouldPrefer(
        _ candidate: Property,
        over existing: Property,
        newPosition: Int,
        existingPosition: Int
    ) -> Bool {
        if candidate.updatedAt != existing.updatedAt {
            return candidate.updatedAt > existing.updatedAt
        }
        if candidate.createdAt != existing.createdAt {
            return candidate.createdAt > existing.createdAt
        }
        return newPosition > existingPosition
    }

    func isOrderedBefore(_ lhs: Property, _ rhs: Property) -> Bool {
        if lhs.createdAt != rhs.createdAt {
            return lhs.createdAt < rhs.createdAt
        }
        let nameOrder = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
        if nameOrder != .orderedSame {
            return nameOrder == .orderedAscending
        }
        return lhs.id.uuidString.lowercased() < rhs.id.uuidString.lowercased()
    }
}
