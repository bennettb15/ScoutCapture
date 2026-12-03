import Foundation

struct DraftCheckpointMetadataRepairUseCase {
    let sessionFileReader: any SnapshotSessionFileReading
    let sessionFileLocator: any SessionFileLocating
    let sessionMetadataWriter: any SessionMetadataWriting

    func repairIfNeeded(
        propertyID: UUID,
        sessionID: UUID,
        canonicalOrganizationID: UUID,
        metadata: SessionMetadata
    ) throws -> SessionMetadata {
        // The in-memory metadata reader can normalize the organization ID.
        // Check the saved JSON before deciding whether the file needs repair.
        let savedSessionData = try sessionFileReader.load(at: sessionFileLocator.sessionJSONURL(
            propertyID: propertyID, sessionID: sessionID
        ))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let savedMetadata = try decoder.decode(SessionMetadata.self, from: savedSessionData)
        guard savedMetadata.orgID != canonicalOrganizationID else { return metadata }

        var repaired = metadata
        repaired.orgID = canonicalOrganizationID
        try sessionMetadataWriter.saveSessionMetadataAtomically(
            propertyID: propertyID, sessionID: sessionID, metadata: repaired
        )
        return repaired
    }
}
