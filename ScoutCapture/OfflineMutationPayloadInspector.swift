import Foundation

struct QueueDebtPayloadSummary: Equatable {
    let payloadKind: String
    let payloadOrgID: UUID?
    let payloadPropertyID: UUID?
    let payloadSessionID: UUID?
    let propertyName: String?
    let sessionStatus: String?
    let sessionStartedAt: String?
    let updatedBy: UUID?
    let decodeError: String?
}

struct OfflineMutationPayloadInspector {
    static func summary(
        for item: OfflineQueuedMutation,
        sanitizeError: (String) -> String
    ) -> QueueDebtPayloadSummary {
        switch item.operation {
        case "upsert_property":
            do {
                let payload = try JSONDecoder().decode(QueuedPropertyMutationPayload.self, from: item.payloadData)
                return QueueDebtPayloadSummary(
                    payloadKind: "property",
                    payloadOrgID: payload.property.orgID,
                    payloadPropertyID: payload.property.id,
                    payloadSessionID: nil,
                    propertyName: normalizedText(payload.property.name),
                    sessionStatus: nil,
                    sessionStartedAt: nil,
                    updatedBy: payload.property.updatedBy,
                    decodeError: nil
                )
            } catch {
                return failedSummary(kind: "property", error: error, sanitizeError: sanitizeError)
            }
        case "upsert_session":
            do {
                let payload = try JSONDecoder().decode(QueuedSessionMutationPayload.self, from: item.payloadData)
                return QueueDebtPayloadSummary(
                    payloadKind: "session",
                    payloadOrgID: payload.session.orgID,
                    payloadPropertyID: payload.session.propertyID,
                    payloadSessionID: payload.session.id,
                    propertyName: normalizedText(payload.property.name),
                    sessionStatus: normalizedText(payload.session.status),
                    sessionStartedAt: normalizedText(payload.session.startedAt),
                    updatedBy: payload.session.updatedBy ?? payload.property.updatedBy,
                    decodeError: nil
                )
            } catch {
                return failedSummary(kind: "session", error: error, sanitizeError: sanitizeError)
            }
        default:
            return QueueDebtPayloadSummary(
                payloadKind: "unsupported",
                payloadOrgID: nil,
                payloadPropertyID: nil,
                payloadSessionID: nil,
                propertyName: nil,
                sessionStatus: nil,
                sessionStartedAt: nil,
                updatedBy: nil,
                decodeError: "Unsupported queued operation: \(item.operation)"
            )
        }
    }

    private static func failedSummary(
        kind: String,
        error: Error,
        sanitizeError: (String) -> String
    ) -> QueueDebtPayloadSummary {
        QueueDebtPayloadSummary(
            payloadKind: kind,
            payloadOrgID: nil,
            payloadPropertyID: nil,
            payloadSessionID: nil,
            propertyName: nil,
            sessionStatus: nil,
            sessionStartedAt: nil,
            updatedBy: nil,
            decodeError: sanitizeError(error.localizedDescription)
        )
    }

    private static func normalizedText(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}
