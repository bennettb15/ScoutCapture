import Foundation

struct OriginalUploadProgressRecord: Codable, Equatable {
    enum Phase: String, Codable {
        case uploading
        case processingReports
        case failed
    }

    let organizationID: UUID
    let ownerUserID: UUID
    let propertyID: UUID
    let sessionID: UUID
    let totalCount: Int
    var confirmedShotIDs: Set<UUID>
    var phase: Phase
    var preparedUploads: [PreparedOriginalUploadRecord]? = nil

    var confirmedCount: Int { min(confirmedShotIDs.count, totalCount) }
}

struct PreparedOriginalUploadRecord: Codable, Equatable, Sendable {
    let shotID: UUID
    let localPath: String
    let fileURL: URL
    let storagePath: String
    let checksumSHA256: String
    let byteSize: Int
    let contentType: String
}
