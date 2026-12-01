import Foundation

struct IssueReclassificationRequest {
    let propertyID: UUID
    let sessionID: UUID
    let observationID: UUID
    let building: String
    let elevation: String
    let detailType: String
    let durableDraftRoot: URL
    let activeDraftRoot: URL?
    let editedAt: Date
}

struct IssueReclassificationResult {
    let linkedShotID: UUID?
    let updatedCurrentShotID: UUID?
    let building: String
    let elevation: String
    let detailType: String
    let angleIndex: Int
    let shotKey: String
}

protocol IssueReclassificationEditing {
    func reclassify(
        _ request: IssueReclassificationRequest,
        nextAngle: (Observation, String, String, String) -> Int
    ) throws -> IssueReclassificationResult?
}

// Keep the issue, current-session capture record, and session JSON together.
// A failed write restores the earlier record and session JSON.
struct LocalIssueReclassificationEditor: IssueReclassificationEditing {
    let store: LocalStore

    func reclassify(
        _ request: IssueReclassificationRequest,
        nextAngle: (Observation, String, String, String) -> Int
    ) throws -> IssueReclassificationResult? {
        let observations = try store.fetchObservations(propertyID: request.propertyID)
        guard var observation = observations.first(where: { $0.id == request.observationID }) else {
            return nil
        }
        let building = Self.trimmedNonEmpty(request.building) ?? observation.building ?? ""
        let elevation = Self.trimmedNonEmpty(
            CanonicalElevation.normalize(request.elevation) ?? request.elevation
        ) ?? observation.targetElevation ?? ""
        let detailType = Self.trimmedNonEmpty(request.detailType) ?? observation.detailType ?? ""
        guard !building.isEmpty, !elevation.isEmpty, !detailType.isEmpty else { return nil }

        let linkedShotID = observation.linkedShotID ?? observation.shots.last?.id
        let angle = max(1, nextAngle(observation, building, elevation, detailType))
        let priorLabel = Self.contextLabel(
            building: observation.building,
            elevation: observation.targetElevation,
            detailType: observation.detailType
        )
        let revisedLabel = Self.contextLabel(
            building: building, elevation: elevation, detailType: detailType
        )
        observation.building = building
        observation.targetElevation = elevation
        observation.detailType = detailType
        observation.targetAngleIndex = angle
        observation.updatedAt = request.editedAt
        observation.updatedInSessionID = request.sessionID
        observation.historyEvents.append(ObservationHistoryEvent(
            timestamp: request.editedAt,
            sessionID: request.sessionID,
            kind: .reclassified,
            beforeValue: priorLabel,
            afterValue: revisedLabel,
            field: "location",
            shotID: linkedShotID
        ))
        let shotKey = ShotMetadata.makeShotKey(
            building: building, elevation: elevation,
            detailType: detailType, angleIndex: angle
        )

        let recordsURL = Self.recordsURL(for: request)
        var priorRecordsData: Data?
        var revisedRecordsData: Data?
        var updatedRecord: AppState.FastRuntimePrototypeShotRecord?
        if let linkedShotID, FileManager.default.fileExists(atPath: recordsURL.path) {
            let data = try Data(contentsOf: recordsURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            var records = try decoder.decode(
                [AppState.FastRuntimePrototypeShotRecord].self, from: data
            )
            if let index = records.firstIndex(where: {
                $0.id == linkedShotID &&
                $0.propertyID == request.propertyID &&
                $0.sessionID == request.sessionID &&
                $0.metadataContext?.issueID == request.observationID
            }) {
                guard let priorContext = records[index].metadataContext else { return nil }
                let revisedContext = priorContext.reclassified(
                    building: building, elevation: elevation,
                    detailType: detailType, angleIndex: angle
                )
                records[index].metadataContext = revisedContext
                records[index].captureLocationMode = revisedContext.locationMode
                updatedRecord = records[index]
                priorRecordsData = data
                let encoder = JSONEncoder()
                encoder.dateEncodingStrategy = .iso8601
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                revisedRecordsData = try encoder.encode(records)
            }
        }

        if let updatedRecord, let linkedShotID {
            for index in observation.guidedShots.indices where
                (observation.guidedShots[index].shot?.id == linkedShotID ||
                 observation.guidedShots[index].id == linkedShotID) {
                observation.guidedShots[index].title = revisedLabel
                observation.guidedShots[index].building = building
                observation.guidedShots[index].targetElevation = elevation
                observation.guidedShots[index].detailType = detailType
                observation.guidedShots[index].angleIndex = updatedRecord.metadataContext?.angleIndex
            }
        }

        var priorSessionMetadata: SessionMetadata?
        var revisedSessionMetadata: SessionMetadata?
        if var metadata = try? store.loadSessionMetadata(
            propertyID: request.propertyID, sessionID: request.sessionID
        ) {
            priorSessionMetadata = metadata
            if let linkedShotID,
               let shotIndex = metadata.shots.firstIndex(where: { $0.shotID == linkedShotID }) {
                guard let updatedRecord, let revisedContext = updatedRecord.metadataContext else {
                    return nil
                }
                metadata.shots[shotIndex].building = building
                metadata.shots[shotIndex].elevation = elevation
                metadata.shots[shotIndex].detailType = detailType
                metadata.shots[shotIndex].angleIndex = revisedContext.angleIndex
                metadata.shots[shotIndex].shotKey = revisedContext.shotKey
                metadata.shots[shotIndex].updatedAt = request.editedAt
                if let issueIndex = metadata.issues.firstIndex(where: {
                    $0.issueID == request.observationID
                }) {
                    metadata.issues[issueIndex].shotKey = revisedContext.shotKey
                }
                for index in metadata.guidedShots.indices where
                    (metadata.guidedShots[index].shot?.id == linkedShotID ||
                     metadata.guidedShots[index].id == linkedShotID) {
                    metadata.guidedShots[index].title = revisedLabel
                    metadata.guidedShots[index].building = building
                    metadata.guidedShots[index].targetElevation = elevation
                    metadata.guidedShots[index].detailType = detailType
                    metadata.guidedShots[index].angleIndex = revisedContext.angleIndex
                }
                revisedSessionMetadata = metadata
            } else if updatedRecord != nil {
                return nil
            }
        } else if updatedRecord != nil {
            return nil
        }

        var wroteRecords = false
        var wroteSession = false
        do {
            if let revisedRecordsData {
                try revisedRecordsData.write(to: recordsURL, options: .atomic)
                wroteRecords = true
            }
            if let revisedSessionMetadata {
                try store.saveSessionMetadataAtomically(
                    propertyID: request.propertyID, sessionID: request.sessionID,
                    metadata: revisedSessionMetadata
                )
                wroteSession = true
            }
            _ = try store.updateObservation(observation)
        } catch {
            if wroteRecords, let priorRecordsData {
                try? priorRecordsData.write(to: recordsURL, options: .atomic)
            }
            if wroteSession, let priorSessionMetadata {
                try? store.saveSessionMetadataAtomically(
                    propertyID: request.propertyID, sessionID: request.sessionID,
                    metadata: priorSessionMetadata
                )
            }
            throw error
        }

        if let updatedRecord {
            if let originalPath = observation.shots.first(where: {
                $0.id == updatedRecord.id
            })?.imageLocalIdentifier {
                FastRuntimeOriginalMetadata.scheduleDurableCopy(
                    updatedRecord, to: URL(fileURLWithPath: originalPath)
                )
            } else {
                FastRuntimeOriginalMetadata.schedule(updatedRecord)
            }
        }
        return IssueReclassificationResult(
            linkedShotID: linkedShotID,
            updatedCurrentShotID: updatedRecord?.id,
            building: building,
            elevation: elevation,
            detailType: detailType,
            angleIndex: angle,
            shotKey: shotKey
        )
    }

    private static func recordsURL(for request: IssueReclassificationRequest) -> URL {
        func metadataURL(_ root: URL) -> URL {
            root.appendingPathComponent("Metadata", isDirectory: true)
                .appendingPathComponent("fast-lane-shots.json", isDirectory: false)
        }
        let durableURL = metadataURL(request.durableDraftRoot)
        guard let activeRoot = request.activeDraftRoot else { return durableURL }
        let activeURL = metadataURL(activeRoot)
        return FileManager.default.fileExists(atPath: activeURL.path) ? activeURL : durableURL
    }

    private static func contextLabel(
        building: String?, elevation: String?, detailType: String?
    ) -> String {
        [building, elevation, detailType]
            .compactMap(trimmedNonEmpty)
            .joined(separator: " ")
    }

    private static func trimmedNonEmpty(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}
