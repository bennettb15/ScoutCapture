import Foundation

struct OperationalMediaUploadStatesUseCase {
    let sessionMetadataReader: any SessionMetadataReading
    let expectedBucket: String

    func states(propertyID: UUID, sessionID: UUID) -> [UUID: String] {
        guard let metadata = try? sessionMetadataReader.loadSessionMetadata(
            propertyID: propertyID, sessionID: sessionID
        ) else { return [:] }
        return Dictionary(uniqueKeysWithValues: metadata.shots.map { shot in
            let hasStoragePath = !(shot.storagePath?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "").isEmpty
            let verifiedUploaded = shot.uploadState == "uploaded" &&
                shot.storageBucket == expectedBucket && hasStoragePath
            return (shot.shotID, verifiedUploaded ? "uploaded" :
                (shot.uploadState == "uploaded" ? "failed" : shot.uploadState))
        })
    }
}
