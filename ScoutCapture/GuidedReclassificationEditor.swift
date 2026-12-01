import Foundation

struct GuidedReclassificationRequest {
    let propertyID: UUID
    let sessionID: UUID
    let guidedShotID: UUID
    let building: String
    let elevation: String
    let detailType: String
    let durableDraftRoot: URL
    let activeDraftRoot: URL?
    let editedAt: Date
}

struct GuidedReclassificationResult {
    let linkedShotID: UUID?
    let building: String
    let elevation: String
    let detailType: String
    let angleIndex: Int
    let shotKey: String
}

protocol GuidedReclassificationEditing {
    func reclassify(
        _ request: GuidedReclassificationRequest,
        nextAngle: (GuidedShot, String, String, String) -> Int
    ) throws -> GuidedReclassificationResult?
}

// One local transaction updates the checklist, current capture record, and
// session metadata. Its rollback keeps those representations in agreement.
struct LocalGuidedReclassificationEditor: GuidedReclassificationEditing {
    let store: LocalStore

    func reclassify(
        _ request: GuidedReclassificationRequest,
        nextAngle: (GuidedShot, String, String, String) -> Int
    ) throws -> GuidedReclassificationResult? {
        let nextBuilding = Self.trimmedNonEmpty(request.building)
        let nextElevation = Self.trimmedNonEmpty(
            CanonicalElevation.normalize(request.elevation) ?? request.elevation
        )
        let nextDetail = Self.trimmedNonEmpty(request.detailType)
        guard nextBuilding != nil || nextElevation != nil || nextDetail != nil else { return nil }

        var guidedRows = try store.fetchGuidedShots(propertyID: request.propertyID)
        guard let index = guidedRows.firstIndex(where: { $0.id == request.guidedShotID }) else {
            return nil
        }
        let previous = guidedRows[index]
        let building = nextBuilding ?? previous.building ?? ""
        let elevation = nextElevation ?? previous.targetElevation ?? ""
        let detailType = nextDetail ?? previous.detailType ?? ""
        let angle = max(1, nextAngle(previous, building, elevation, detailType))
        let linkedShotID = previous.shot?.id

        guidedRows[index].building = nextBuilding ?? previous.building
        guidedRows[index].targetElevation = nextElevation ?? previous.targetElevation
        guidedRows[index].detailType = nextDetail ?? previous.detailType
        guidedRows[index].angleIndex = angle
        let title = [building, elevation, detailType]
            .compactMap(Self.trimmedNonEmpty)
            .joined(separator: " ")
        if !title.isEmpty { guidedRows[index].title = title }
        guidedRows[index].labelEditedAt = request.editedAt
        guidedRows[index].labelEditedInSessionID = request.sessionID

        let shotKey = ShotMetadata.makeShotKey(
            building: building, elevation: elevation,
            detailType: detailType, angleIndex: angle
        )
        let recordsURL = Self.recordsURL(for: request)
        var previousRecordsData: Data?
        var updatedRecord: AppState.FastRuntimePrototypeShotRecord?
        var updatedRecordsData: Data?
        if let linkedShotID, FileManager.default.fileExists(atPath: recordsURL.path) {
            let data = try Data(contentsOf: recordsURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            var records = try decoder.decode(
                [AppState.FastRuntimePrototypeShotRecord].self, from: data
            )
            if let recordIndex = records.firstIndex(where: {
                $0.id == linkedShotID &&
                $0.propertyID == request.propertyID &&
                $0.sessionID == request.sessionID
            }) {
                guard let previousContext = records[recordIndex].metadataContext else {
                    return nil
                }
                let context = previousContext.reclassified(
                    building: building, elevation: elevation,
                    detailType: detailType, angleIndex: angle
                )
                records[recordIndex].metadataContext = context
                records[recordIndex].captureLocationMode = context.locationMode
                updatedRecord = records[recordIndex]
                previousRecordsData = data
                let encoder = JSONEncoder()
                encoder.dateEncodingStrategy = .iso8601
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                updatedRecordsData = try encoder.encode(records)
            }
        }

        var previousSessionMetadata: SessionMetadata?
        var updatedSessionMetadata: SessionMetadata?
        if var metadata = try? store.loadSessionMetadata(
            propertyID: request.propertyID, sessionID: request.sessionID
        ) {
            previousSessionMetadata = metadata
            if let linkedShotID,
               let shotIndex = metadata.shots.firstIndex(where: { $0.shotID == linkedShotID }) {
                metadata.shots[shotIndex].building = building
                metadata.shots[shotIndex].elevation = elevation
                metadata.shots[shotIndex].detailType = detailType
                metadata.shots[shotIndex].angleIndex = angle
                metadata.shots[shotIndex].shotKey = shotKey
                metadata.shots[shotIndex].updatedAt = request.editedAt
                // Older drafts can have a retake record whose session row lost
                // its predecessor link. Repair the pair while editing it.
                if let predecessorID = updatedRecord?.metadataContext?.supersedesShotID,
                   predecessorID != linkedShotID,
                   let predecessorIndex = metadata.shots.firstIndex(where: { $0.shotID == predecessorID }) {
                    metadata.shots[shotIndex].supersedesShotID = predecessorID
                    metadata.shots[predecessorIndex].lifecycleState = .superseded
                    metadata.shots[predecessorIndex].supersededByShotID = linkedShotID
                    metadata.shots[predecessorIndex].supersedesShotID = nil
                    metadata.shots[predecessorIndex].lifecycleUpdatedAt = request.editedAt
                }
            } else if updatedRecord != nil {
                // A captured fast camera photo must have a durable session row.
                return nil
            }
            if let guidedIndex = metadata.guidedShots.firstIndex(where: {
                $0.id == request.guidedShotID
            }) {
                metadata.guidedShots[guidedIndex] = guidedRows[index]
            } else {
                metadata.guidedShots.append(guidedRows[index])
            }
            updatedSessionMetadata = metadata
        } else if updatedRecord != nil {
            return nil
        }

        var wroteRecords = false
        var wroteSession = false
        do {
            if let updatedRecordsData {
                try updatedRecordsData.write(to: recordsURL, options: .atomic)
                wroteRecords = true
            }
            if let updatedSessionMetadata {
                try store.saveSessionMetadataAtomically(
                    propertyID: request.propertyID, sessionID: request.sessionID,
                    metadata: updatedSessionMetadata
                )
                wroteSession = true
            }
            try store.saveGuidedShots(guidedRows, propertyID: request.propertyID)
        } catch {
            if wroteRecords, let previousRecordsData {
                try? previousRecordsData.write(to: recordsURL, options: .atomic)
            }
            if wroteSession, let previousSessionMetadata {
                try? store.saveSessionMetadataAtomically(
                    propertyID: request.propertyID, sessionID: request.sessionID,
                    metadata: previousSessionMetadata
                )
            }
            throw error
        }

        if let updatedRecord {
            if let originalPath = guidedRows[index].shot?.imageLocalIdentifier {
                FastRuntimeOriginalMetadata.scheduleDurableCopy(
                    updatedRecord, to: URL(fileURLWithPath: originalPath)
                )
            } else {
                FastRuntimeOriginalMetadata.schedule(updatedRecord)
            }
        }
        return GuidedReclassificationResult(
            linkedShotID: linkedShotID, building: building,
            elevation: elevation, detailType: detailType,
            angleIndex: angle, shotKey: shotKey
        )
    }

    private static func recordsURL(for request: GuidedReclassificationRequest) -> URL {
        func metadataURL(_ root: URL) -> URL {
            root.appendingPathComponent("Metadata", isDirectory: true)
                .appendingPathComponent("fast-lane-shots.json", isDirectory: false)
        }
        let durableURL = metadataURL(request.durableDraftRoot)
        guard let activeRoot = request.activeDraftRoot else { return durableURL }
        let activeURL = metadataURL(activeRoot)
        return FileManager.default.fileExists(atPath: activeURL.path) ? activeURL : durableURL
    }

    private static func trimmedNonEmpty(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}
