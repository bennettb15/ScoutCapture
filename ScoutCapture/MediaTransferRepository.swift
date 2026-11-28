import Foundation

struct BackgroundOriginalTransfer: Sendable {
    let sessionID: UUID
    let shotID: UUID
    let checksumSHA256: String
    let bucket: String
    let path: String
    let fileURL: URL
    let contentType: String
}

struct BackgroundOriginalTransferOutcome: Sendable {
    let succeeded: Bool
    let statusCode: Int?
    let message: String?
}

/// Owns Storage bytes and iOS background original transfers. Callers retain
/// checksum verification, retry decisions, and shot/session state transitions.
protocol MediaTransferRepository {
    func uploadFile(bucket: String, path: String, fileURL: URL, contentType: String, upsert: Bool) async throws
    func uploadData(bucket: String, path: String, data: Data, contentType: String, upsert: Bool) async throws
    func download(bucket: String, path: String) async throws -> Data
    func enqueueBackgroundOriginals(_ uploads: [BackgroundOriginalTransfer]) async throws -> [String]
    func backgroundOutcome(for key: String) async -> BackgroundOriginalTransferOutcome
    func clearBackgroundOutcome(for key: String)
    func setBackgroundEventsProcessor(_ processor: @escaping @MainActor () async -> Void)
}
