import Foundation

struct PendingExportReportRecoveryResult: Equatable {
    let success: Bool
    let sessionID: UUID?
    let sessionType: SessionType?
    let message: String?
}

@MainActor
protocol PendingExportRecoveryBacking {
    func recoverLocalPendingExportForPropertyOpen(propertyID: UUID) -> (property: Property, session: Session)?
    func recoverFastRuntimePendingExportReportHandoff(propertyID: UUID) async -> PendingExportReportRecoveryResult
}

extension AppState: PendingExportRecoveryBacking {}

enum PendingExportRecoveryOutcome {
    case local(property: Property, session: Session)
    case remoteRepaired
    case failed(String?)
}

@MainActor
struct PendingExportRecoveryUseCase {
    let backend: any PendingExportRecoveryBacking

    func recover(propertyID: UUID) async -> PendingExportRecoveryOutcome {
        if let local = backend.recoverLocalPendingExportForPropertyOpen(propertyID: propertyID) {
            return .local(property: local.property, session: local.session)
        }
        let remote = await backend.recoverFastRuntimePendingExportReportHandoff(propertyID: propertyID)
        return remote.success ? .remoteRepaired : .failed(remote.message)
    }
}
