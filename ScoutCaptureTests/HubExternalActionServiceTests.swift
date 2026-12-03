import XCTest
@testable import ScoutCapture

final class HubExternalActionServiceTests: XCTestCase {
    func testAddressAndPhonePreparationPreserveSessionViewBehavior() {
        XCTAssertEqual(LiveHubExternalActionService.addressQuery(
            " 123 Main St, Columbus, OH, United States "
        ), "123 Main St, Columbus, OH")
        XCTAssertNil(LiveHubExternalActionService.addressQuery("   "))
        XCTAssertEqual(LiveHubExternalActionService.phoneDigits("(614) 555-0123"), "6145550123")
        XCTAssertNil(LiveHubExternalActionService.phoneDigits("123-45"))
    }

    func testPlatformUrlsUseExistingMapsAndPhoneSchemes() {
        XCTAssertEqual(
            LiveHubExternalActionService.mapsURL(address: "123 Main St")?.absoluteString,
            "http://maps.apple.com/?q=123%20Main%20St"
        )
        XCTAssertEqual(
            LiveHubExternalActionService.phoneURL(.call, number: "(614) 555-0123")?.absoluteString,
            "tel://6145550123"
        )
        XCTAssertEqual(
            LiveHubExternalActionService.phoneURL(.message, number: "(614) 555-0123")?.absoluteString,
            "sms://6145550123"
        )
    }
}
