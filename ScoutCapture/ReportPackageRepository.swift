import Foundation

/// Report package visibility and the authenticated handoff request.
/// The caller retains report validation, retry policy, and UI state.
protocol ReportPackageRepository {
    func packageCount(sessionID: UUID) async throws -> Int
    func packageFileCount(sessionID: UUID) async throws -> Int
    func handoff(_ request: ReportHandoffRequest) async throws -> ReportHandoffResponse
}

struct ReportHandoffRequest: Encodable {
    let orgID: String
    let propertyID: String
    let sessionID: String
    let sessionType: String
    let reportMode: String
    let fullDocumentationMode: String?
}

struct ReportHandoffResponse: Decodable {
    let ok: Bool?
    let reused: Bool?
    let snapshotID: UUID?
    let snapshotPath: String?
    let snapshotBucket: String?
    let snapshotPayloadSHA256: String?
    let rawSessionJSONSHA256: String?
    let sessionID: UUID?
    let sessionType: String?
    let reportMode: String?
    let shotCount: Int?
    let idempotencyKey: String?
    let dispatchExpected: Bool?
    let dispatchStatus: String?
    let error: String?
    let retrySafe: Bool?

    enum CodingKeys: String, CodingKey {
        case ok, reused, error
        case snapshotID = "snapshot_id"
        case snapshotPath = "snapshot_path"
        case snapshotBucket = "snapshot_bucket"
        case snapshotPayloadSHA256 = "snapshot_payload_sha256"
        case rawSessionJSONSHA256 = "raw_session_json_sha256"
        case sessionID = "session_id"
        case sessionType = "session_type"
        case reportMode = "report_mode"
        case shotCount = "shot_count"
        case idempotencyKey = "idempotency_key"
        case dispatchExpected = "dispatch_expected"
        case dispatchStatus = "dispatch_status"
        case retrySafe = "retry_safe"
    }
}

struct ReportHandoffTransportError: Error {
    let status: String
    let message: String
}
