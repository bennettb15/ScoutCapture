import XCTest
@testable import ScoutCapture

final class SessionHubDisplayStateTests: XCTestCase {
    private func input(
        networkAvailable: Bool = true,
        organizationReady: Bool = true,
        organizationLoadFailed: Bool = false,
        hasActiveOrganization: Bool = true,
        initialLoading: Bool = false,
        reconnecting: Bool = false,
        reconnectFailed: Bool = false,
        propertyLoadState: AppState.InitialPropertyListLoadState = .waiting,
        hasProperties: Bool = false,
        propertyLoading: Bool = false,
        confirmedInitialEmpty: Bool = false,
        showStartupPlaceholders: Bool = false,
        hasNoPropertiesInView: Bool = true,
        hasNoMatches: Bool = true
    ) -> SessionHubDisplayInput {
        SessionHubDisplayInput(
            networkAvailable: networkAvailable,
            requiresAuthentication: true,
            organizationReady: organizationReady,
            organizationLoadFailed: organizationLoadFailed,
            hasActiveOrganization: hasActiveOrganization,
            initialLoading: initialLoading,
            reconnecting: reconnecting,
            reconnectFailed: reconnectFailed,
            propertyLoadState: propertyLoadState,
            hasProperties: hasProperties,
            propertyLoading: propertyLoading,
            organizationSwitchLoading: false,
            confirmedInitialEmpty: confirmedInitialEmpty,
            showStartupPlaceholders: showStartupPlaceholders,
            hasNoPropertiesInView: hasNoPropertiesInView,
            hasNoMatches: hasNoMatches
        )
    }

    func testStartupWaitsForOrganizationAndConfirmedPropertyResult() {
        XCTAssertEqual(input(organizationReady: false).resolve(), .loading(.initial))
        XCTAssertEqual(input().resolve(), .loading(.initial))
        XCTAssertEqual(
            input(propertyLoadState: .loaded, confirmedInitialEmpty: true).resolve(),
            .ready(.empty)
        )
        XCTAssertEqual(
            input(propertyLoadState: .loaded, hasProperties: true,
                  hasNoPropertiesInView: false, hasNoMatches: false).resolve(),
            .ready(.properties)
        )
    }

    func testGenuineAccessAndPropertyFailuresRemainVisible() {
        XCTAssertEqual(
            input(organizationReady: false, organizationLoadFailed: true).resolve(),
            .error(.organization)
        )
        XCTAssertEqual(input(propertyLoadState: .failed).resolve(), .error(.properties))
        XCTAssertEqual(
            input(initialLoading: true, propertyLoadState: .failed).resolve(),
            .loading(.initial)
        )
    }

    func testReadyListAndFiltersDoNotBecomeNoProperties() {
        XCTAssertEqual(
            input(propertyLoadState: .loaded, hasProperties: true,
                  hasNoPropertiesInView: false).resolve(),
            .ready(.noMatches)
        )
        XCTAssertEqual(
            input(propertyLoadState: .loaded, hasProperties: true,
                  showStartupPlaceholders: true, hasNoPropertiesInView: true).resolve(),
            .loading(.syncing)
        )
    }

    func testReconnectAndNoOrganizationHaveExplicitResults() {
        XCTAssertEqual(input(networkAvailable: false).resolve(), .error(.offline))
        XCTAssertEqual(
            input(organizationReady: false, initialLoading: true, reconnecting: true,
                  propertyLoadState: .waiting).resolve(),
            .loading(.reconnecting)
        )
        XCTAssertEqual(
            input(initialLoading: true, reconnecting: true, propertyLoadState: .loaded,
                  hasProperties: true, hasNoPropertiesInView: false,
                  hasNoMatches: false).resolve(),
            .loading(.reconnecting)
        )
        XCTAssertEqual(
            input(organizationReady: false, initialLoading: true, reconnectFailed: true,
                  propertyLoadState: .waiting).resolve(),
            .error(.reconnect)
        )
        XCTAssertEqual(
            input(propertyLoadState: .loaded, hasProperties: true,
                  hasNoPropertiesInView: false, hasNoMatches: false).resolve(),
            .ready(.properties)
        )
        XCTAssertEqual(
            input(hasActiveOrganization: false).resolve(),
            .ready(.noOrganization)
        )
    }
}
