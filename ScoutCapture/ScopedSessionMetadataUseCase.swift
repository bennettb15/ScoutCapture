import Foundation

protocol ScopedSessionMetadataReading {
    func cameraSessionMetadata(propertyID: UUID, sessionID: UUID) throws -> SessionMetadata
}

struct ScopedSessionMetadataUseCase {
    let reader: any ScopedSessionMetadataReading

    func load(propertyID: UUID, sessionID: UUID?) -> SessionMetadata? {
        guard let sessionID,
              let metadata = try? reader.cameraSessionMetadata(
                propertyID: propertyID,
                sessionID: sessionID
              ),
              metadata.propertyID == propertyID,
              metadata.sessionID == sessionID else {
            return nil
        }
        return metadata
    }
}
