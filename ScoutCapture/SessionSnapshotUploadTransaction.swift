import Foundation

struct SnapshotStorageObject: Equatable {
    let bucket: String
    let path: String
    let payloadData: Data
    let contentType: String
    let payloadSHA256: String
}

/// Storage must succeed before a checkpoint row can point at its payload.
struct SessionSnapshotUploadTransaction {
    enum Outcome {
        case succeeded
        case storageFailed(Error)
        case rowFailed(Error)
    }

    let uploadStorage: (SnapshotStorageObject) async throws -> Void
    let insertRow: (DraftCheckpointRow) async throws -> Void

    func run(
        object: SnapshotStorageObject,
        row: DraftCheckpointRow,
        didUploadStorage: () -> Void,
        didInsertRow: () -> Void
    ) async -> Outcome {
        do {
            try await uploadStorage(object)
            didUploadStorage()
        } catch {
            return .storageFailed(error)
        }
        do {
            try await insertRow(row)
            didInsertRow()
        } catch {
            return .rowFailed(error)
        }
        return .succeeded
    }
}
