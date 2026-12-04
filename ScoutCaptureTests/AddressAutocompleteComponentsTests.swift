import XCTest
@testable import ScoutCapture

final class AddressAutocompleteComponentsTests: XCTestCase {
    func testSingleLineAddressKeepsStateWhenCityContextOmitsIt() {
        let address = AddressAutocompleteComponents(
            rawAddress: "123 Main St, Columbus, OH 43215, United States",
            mapItemName: nil,
            cityWithContext: "Columbus",
            stateHint: nil,
            postalCodeHint: nil
        )
        XCTAssertEqual(address.street, "123 Main St")
        XCTAssertEqual(address.city, "Columbus")
        XCTAssertEqual(address.state, "OH")
        XCTAssertEqual(address.zip, "43215")
    }
}
