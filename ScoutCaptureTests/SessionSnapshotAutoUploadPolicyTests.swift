import Foundation
import XCTest
@testable import ScoutCapture

final class SessionSnapshotAutoUploadPolicyTests: XCTestCase {
    private func session() -> Session {
        Session(propertyID: UUID(), status: .completed, endedAt: Date(), isSealed: true)
    }

    private func context(
        killSwitchActive: Bool = false,
        hasAllowlist: Bool = true,
        allowlistMatches: Bool = true,
        authenticationReady: Bool = true,
        organizationContextMatches: Bool = true
    ) -> SessionSnapshotAutoUploadPolicy.Context {
        .init(
            autoUploadEnabled: true,
            killSwitchActive: killSwitchActive,
            productionTargetAllowed: false,
            hasAllowlist: hasAllowlist,
            allowlistMatches: allowlistMatches,
            shadowWriteEnabled: true,
            backendConfigured: true,
            targetApproved: true,
            productionManualOnly: false,
            requiresAuthentication: true,
            authenticationReady: authenticationReady,
            organizationContextMatches: organizationContextMatches
        )
    }

    func testEligibleCompletedSessionAndKillSwitchPrecedence() {
        let session = session()
        let orgID = UUID()
        XCTAssertEqual(
            SessionSnapshotAutoUploadPolicy.evaluate(session: session, orgID: orgID, context: context()),
            SnapshotAutoUploadEligibility(allowed: true, reason: "eligible")
        )
        XCTAssertEqual(
            SessionSnapshotAutoUploadPolicy.evaluate(
                session: session, orgID: orgID,
                context: context(killSwitchActive: true, hasAllowlist: false)
            ).reason,
            "kill_switch_active"
        )
    }

    func testAllowlistAndAuthenticationStaySeparateGates() {
        let session = session()
        let orgID = UUID()
        XCTAssertEqual(SessionSnapshotAutoUploadPolicy.evaluate(
            session: session, orgID: orgID,
            context: context(allowlistMatches: false)
        ).reason, "allowlist_no_match")
        XCTAssertEqual(SessionSnapshotAutoUploadPolicy.evaluate(
            session: session, orgID: orgID,
            context: context(authenticationReady: false)
        ).reason, "authentication_not_ready")
        XCTAssertEqual(SessionSnapshotAutoUploadPolicy.evaluate(
            session: session, orgID: orgID,
            context: context(organizationContextMatches: false)
        ).reason, "active_org_required")
    }
}
