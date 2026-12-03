import Foundation

enum OfflineQueueDebtAcknowledgementError: LocalizedError, Equatable {
    case notFound
    case notFailed
    case ineligibleClassification(String)
    case unsupportedOperation(String)
    case missingRLSError
    case payloadMismatch(String)

    var errorDescription: String? {
        switch self {
        case .notFound:
            return "Queue item was not found."
        case .notFailed:
            return "Only failed queue items can be acknowledged as historical debt."
        case .ineligibleClassification(let classification):
            return "Queue item classification is not eligible for historical acknowledgement: \(classification)."
        case .unsupportedOperation(let operation):
            return "Queue operation is not eligible for historical acknowledgement: \(operation)."
        case .missingRLSError:
            return "Queue item does not have a row-level security failure message."
        case .payloadMismatch(let reason):
            return "Queue payload did not match queue metadata: \(reason)."
        }
    }
}

struct OfflineQueueDebtAcknowledgementValidator {
    static func validate(
        item: OfflineQueuedMutation,
        classification: OfflineQueueDebtClassification,
        payloadSummary: QueueDebtPayloadSummary,
        sanitizeError: (String) -> String
    ) throws {
        guard item.status == .failed else {
            throw OfflineQueueDebtAcknowledgementError.notFailed
        }
        guard item.operation == "upsert_property" || item.operation == "upsert_session" else {
            throw OfflineQueueDebtAcknowledgementError.unsupportedOperation(item.operation)
        }
        guard classification == .staleRLSPropertyUpsert ||
                classification == .staleRLSSessionParentProperty else {
            throw OfflineQueueDebtAcknowledgementError.ineligibleClassification(classification.rawValue)
        }
        let normalizedError = (item.lastError ?? "").lowercased()
        guard normalizedError.contains("row-level security") ||
                normalizedError.contains("row level security") ||
                normalizedError.contains("rls") else {
            throw OfflineQueueDebtAcknowledgementError.missingRLSError
        }
        guard payloadSummary.decodeError == nil else {
            throw OfflineQueueDebtAcknowledgementError.payloadMismatch(payloadSummary.decodeError ?? "decode failed")
        }

        switch item.operation {
        case "upsert_property":
            let payload = try decodedPropertyDebtPayload(for: item, sanitizeError: sanitizeError)
            guard payloadSummary.payloadPropertyID == item.entityID else {
                throw OfflineQueueDebtAcknowledgementError.payloadMismatch("property payload ID does not match queue entity ID")
            }
            guard payload.property.id == item.entityID else {
                throw OfflineQueueDebtAcknowledgementError.payloadMismatch("decoded property ID does not match queue entity ID")
            }
            guard item.propertyID == nil || payloadSummary.payloadPropertyID == item.propertyID else {
                throw OfflineQueueDebtAcknowledgementError.payloadMismatch("property payload ID does not match queue property ID")
            }
            guard item.propertyID == nil || payload.property.id == item.propertyID else {
                throw OfflineQueueDebtAcknowledgementError.payloadMismatch("decoded property ID does not match queue property ID")
            }
            guard payloadSummary.payloadOrgID == item.organizationID else {
                throw OfflineQueueDebtAcknowledgementError.payloadMismatch("property payload org ID does not match queue org ID")
            }
            guard payload.property.orgID == item.organizationID else {
                throw OfflineQueueDebtAcknowledgementError.payloadMismatch("decoded property org ID does not match queue org ID")
            }
        case "upsert_session":
            let payload = try decodedSessionDebtPayload(for: item, sanitizeError: sanitizeError)
            let queueSessionID = item.sessionID ?? item.entityID
            guard payloadSummary.payloadSessionID == queueSessionID else {
                throw OfflineQueueDebtAcknowledgementError.payloadMismatch("session payload ID does not match queue session ID")
            }
            guard payload.session.id == queueSessionID else {
                throw OfflineQueueDebtAcknowledgementError.payloadMismatch("decoded session ID does not match queue session ID")
            }
            guard payloadSummary.payloadPropertyID == item.propertyID else {
                throw OfflineQueueDebtAcknowledgementError.payloadMismatch("session payload property ID does not match queue property ID")
            }
            guard payload.session.propertyID == item.propertyID,
                  payload.property.id == item.propertyID else {
                throw OfflineQueueDebtAcknowledgementError.payloadMismatch("decoded session parent property ID does not match queue property ID")
            }
            guard payloadSummary.payloadOrgID == item.organizationID else {
                throw OfflineQueueDebtAcknowledgementError.payloadMismatch("session payload org ID does not match queue org ID")
            }
            guard payload.session.orgID == item.organizationID,
                  payload.property.orgID == item.organizationID else {
                throw OfflineQueueDebtAcknowledgementError.payloadMismatch("decoded session org ID does not match queue org ID")
            }
        default:
            throw OfflineQueueDebtAcknowledgementError.unsupportedOperation(item.operation)
        }
    }

    private static func decodedPropertyDebtPayload(for item: OfflineQueuedMutation, sanitizeError: (String) -> String) throws -> QueuedPropertyMutationPayload {
        do {
            return try JSONDecoder().decode(QueuedPropertyMutationPayload.self, from: item.payloadData)
        } catch {
            throw OfflineQueueDebtAcknowledgementError.payloadMismatch(sanitizeError(error.localizedDescription))
        }
    }

    private static func decodedSessionDebtPayload(for item: OfflineQueuedMutation, sanitizeError: (String) -> String) throws -> QueuedSessionMutationPayload {
        do {
            return try JSONDecoder().decode(QueuedSessionMutationPayload.self, from: item.payloadData)
        } catch {
            throw OfflineQueueDebtAcknowledgementError.payloadMismatch(sanitizeError(error.localizedDescription))
        }
    }
}
