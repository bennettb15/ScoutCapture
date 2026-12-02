import XCTest
@testable import ScoutCapture

final class BackendBootstrapPlannerTests: XCTestCase {
    func testStartupDispositionRequiresEnabledApprovedTarget() {
        let planner = BackendBootstrapPlanner()
        func flags(_ enabled: Bool) -> BackendFeatureFlags {
            BackendFeatureFlags(
                supabaseEnabled: enabled, shadowWriteEnabled: false,
                supabaseReadEnabled: false, supabasePropertyReadEnabled: false,
                mediaSupabaseUploadEnabled: false, syncDeltaEnabled: false,
                sessionCoordinationEnabled: false
            )
        }
        let approved = SupabaseRuntimeConfiguration(
            url: URL(string: "http://127.0.0.1:54321"), anonKey: "test-anon-key"
        )
        let missing = SupabaseRuntimeConfiguration(url: nil, anonKey: nil)
        let unapproved = SupabaseRuntimeConfiguration(
            url: URL(string: "https://other.example.supabase.co"), anonKey: "test-anon-key"
        )
        XCTAssertEqual(planner.disposition(flags: flags(false), configuration: approved,
                                           hasAuthenticationOverride: true), .disabled)
        XCTAssertEqual(planner.disposition(flags: flags(true), configuration: missing,
                                           hasAuthenticationOverride: false), .unavailable)
        XCTAssertEqual(planner.disposition(flags: flags(true), configuration: unapproved,
                                           hasAuthenticationOverride: false), .unavailable)
        XCTAssertEqual(planner.disposition(flags: flags(true), configuration: missing,
                                           hasAuthenticationOverride: true), .authenticationOnly)
        XCTAssertEqual(planner.disposition(flags: flags(true), configuration: approved,
                                           hasAuthenticationOverride: false), .configured)
    }
}
