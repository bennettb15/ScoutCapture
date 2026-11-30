import Foundation
import Supabase

struct SupabaseMediaTransferRepository: MediaTransferRepository {
    let client: SupabaseClient
    let configuration: SupabaseRuntimeConfiguration
    let authentication: any AuthenticationRepository

    func uploadFile(bucket: String, path: String, fileURL: URL, contentType: String, upsert: Bool) async throws {
        _ = try await client.storage.from(bucket).upload(
            path,
            fileURL: fileURL,
            options: FileOptions(cacheControl: "31536000", contentType: contentType, upsert: upsert)
        )
    }

    func uploadData(bucket: String, path: String, data: Data, contentType: String, upsert: Bool) async throws {
        _ = try await client.storage.from(bucket).upload(
            path,
            data: data,
            options: FileOptions(cacheControl: "31536000", contentType: contentType, upsert: upsert)
        )
    }

    func download(bucket: String, path: String) async throws -> Data {
        try await client.storage.from(bucket).download(path: path)
    }

    func enqueueBackgroundOriginals(_ uploads: [BackgroundOriginalTransfer]) async throws -> [String] {
        guard configuration.isApprovedV2BackendTarget,
              let baseURL = configuration.url,
              let anonKey = configuration.anonKey else {
            throw NSError(domain: "ScoutCapture.FastRuntimeCompleteUpload", code: 26, userInfo: [
                NSLocalizedDescriptionKey: "Upload service configuration is unavailable."
            ])
        }
        let accessToken = try await authentication.accessToken()
        let requests = uploads.map { upload in
            FastRuntimeBackgroundOriginalUploader.Upload(
                sessionID: upload.sessionID,
                shotID: upload.shotID,
                checksumSHA256: upload.checksumSHA256,
                endpoint: baseURL.appendingPathComponent("storage/v1/object/\(upload.bucket)/\(upload.path)"),
                fileURL: upload.fileURL,
                contentType: upload.contentType,
                accessToken: accessToken,
                anonKey: anonKey
            )
        }
        await FastRuntimeBackgroundOriginalUploader.shared.enqueue(requests)
        return requests.map(\.key)
    }

    func backgroundOutcome(for key: String) async -> BackgroundOriginalTransferOutcome {
        let outcome = await FastRuntimeBackgroundOriginalUploader.shared.outcome(for: key)
        return BackgroundOriginalTransferOutcome(
            succeeded: outcome.succeeded,
            statusCode: outcome.statusCode,
            message: outcome.message
        )
    }

    func clearBackgroundOutcome(for key: String) {
        FastRuntimeBackgroundOriginalUploader.shared.clearOutcome(for: key)
    }

    func setBackgroundEventsProcessor(_ processor: @escaping @MainActor () async -> Void) {
        FastRuntimeBackgroundOriginalUploader.shared.setBackgroundEventsProcessor(processor)
    }
}
