import Foundation
import XCTest
@testable import ScoutCapture

@MainActor
private final class StubPendingExportRecoveryBackend: PendingExportRecoveryBacking {
    var local: (property: Property, session: Session)?
    var remote = PendingExportReportRecoveryResult(
        success: false, sessionID: nil, sessionType: nil, message: "Remote unavailable"
    )
    var localReads = 0
    var remoteCalls = 0

    func recoverLocalPendingExportForPropertyOpen(propertyID: UUID) -> (property: Property, session: Session)? {
        localReads += 1
        return local
    }

    func recoverFastRuntimePendingExportReportHandoff(propertyID: UUID) async -> PendingExportReportRecoveryResult {
        remoteCalls += 1
        return remote
    }
}

final class PendingExportRecoveryUseCaseTests: XCTestCase {
    @MainActor
    func testLocalPackageWinsWithoutRemoteRetry() async {
        let property = Property(name: "Local Export")
        let session = Session(propertyID: property.id, status: .completed, isSealed: true)
        let backend = StubPendingExportRecoveryBackend()
        backend.local = (property, session)

        let outcome = await PendingExportRecoveryUseCase(backend: backend).recover(propertyID: property.id)
        guard case let .local(foundProperty, foundSession) = outcome else {
            return XCTFail("Expected local pending export")
        }
        XCTAssertEqual(foundProperty.id, property.id)
        XCTAssertEqual(foundSession.id, session.id)
        XCTAssertEqual(backend.remoteCalls, 0)
    }

    @MainActor
    func testRemoteSuccessIsReportedWhenNoLocalPackageExists() async {
        let backend = StubPendingExportRecoveryBackend()
        backend.remote = PendingExportReportRecoveryResult(
            success: true, sessionID: UUID(), sessionType: .fullDocumentation, message: nil
        )
        let outcome = await PendingExportRecoveryUseCase(backend: backend).recover(propertyID: UUID())
        guard case .remoteRepaired = outcome else { return XCTFail("Expected remote repair") }
        XCTAssertEqual(backend.localReads, 1)
        XCTAssertEqual(backend.remoteCalls, 1)
    }

    @MainActor
    func testRemoteFailureKeepsItsMessage() async {
        let backend = StubPendingExportRecoveryBackend()
        let outcome = await PendingExportRecoveryUseCase(backend: backend).recover(propertyID: UUID())
        guard case let .failed(message) = outcome else { return XCTFail("Expected failure") }
        XCTAssertEqual(message, "Remote unavailable")
    }
}
