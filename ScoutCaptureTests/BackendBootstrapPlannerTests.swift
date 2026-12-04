import XCTest
@testable import ScoutCapture

final class BackendBootstrapPlannerTests: XCTestCase {
    func testStartupDispositionRequiresEnabledApprovedTarget() {
        let planner = BackendBootstrapPlanner()
        func inputs(
            enabled: Bool = true,
            runtimeConfigured: Bool = true,
            targetApproved: Bool = true,
            hasAuthenticationOverride: Bool = false
        ) -> BackendBootstrapInputs {
            BackendBootstrapInputs(
                enabled: enabled, runtimeConfigured: runtimeConfigured,
                targetApproved: targetApproved,
                hasAuthenticationOverride: hasAuthenticationOverride
            )
        }
        XCTAssertEqual(planner.disposition(for: inputs(enabled: false,
                                                       hasAuthenticationOverride: true)), .disabled)
        XCTAssertEqual(planner.disposition(for: inputs(runtimeConfigured: false)), .unavailable)
        XCTAssertEqual(planner.disposition(for: inputs(targetApproved: false)), .unavailable)
        XCTAssertEqual(planner.disposition(for: inputs(runtimeConfigured: false,
                                                       hasAuthenticationOverride: true)), .authenticationOnly)
        XCTAssertEqual(planner.disposition(for: inputs()), .configured)
    }
}
