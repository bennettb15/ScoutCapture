import Foundation

enum OfflineDiagnosticErrorCategory: String, Equatable {
    case authOrRLS = "auth_or_rls"
    case network
    case conflict
    case duplicate
    case localIO = "local_io"
    case unknown
}

enum OfflineQueueDebtClassification: String, CaseIterable, Equatable {
    case staleRLSPropertyUpsert = "stale_rls_property_upsert"
    case staleRLSSessionParentProperty = "stale_rls_session_parent_property"
    case retryCandidate = "retry_candidate"
    case manualReview = "manual_review"
    case unknown
}

struct OfflineQueueDebtClassifier {
    static func classify(
        operation: String,
        lastErrorCategory: OfflineDiagnosticErrorCategory,
        lastErrorMessage: String?,
        payloadSummary: QueueDebtPayloadSummary
    ) -> OfflineQueueDebtClassification {
        let normalizedError = (lastErrorMessage ?? "").lowercased()
        let isRLSFailure = lastErrorCategory == .authOrRLS ||
            normalizedError.contains("row-level security") ||
            normalizedError.contains("row level security") ||
            normalizedError.contains("rls")
        if operation == "upsert_property", isRLSFailure {
            return .staleRLSPropertyUpsert
        }
        if operation == "upsert_session", isRLSFailure,
           normalizedError.contains("properties") {
            return .staleRLSSessionParentProperty
        }
        if lastErrorCategory == .network {
            return .retryCandidate
        }
        if payloadSummary.decodeError != nil {
            return .unknown
        }
        return .manualReview
    }
}
