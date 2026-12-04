import XCTest
@testable import ScoutCapture

final class PropertyCreationRequirementsTests: XCTestCase {
    func testEveryPrimaryContactAndPropertyFieldIsRequired() {
        let valid = (name: "House", street: "123 Main St", city: "Columbus", state: "OH", zip: "43215")
        XCTAssertNil(PropertyCreationRequirements.firstInvalidField(
            primaryContact: "Client", name: valid.name, street: valid.street, city: valid.city, state: valid.state, zip: valid.zip
        ))
        XCTAssertEqual(PropertyCreationRequirements.firstInvalidField(
            primaryContact: "  ", name: valid.name, street: valid.street, city: valid.city, state: valid.state, zip: valid.zip
        ), .primaryContact)
        XCTAssertEqual(PropertyCreationRequirements.firstInvalidField(
            primaryContact: "Client", name: "  ", street: valid.street, city: valid.city, state: valid.state, zip: valid.zip
        ), .name)
        XCTAssertEqual(PropertyCreationRequirements.firstInvalidField(
            primaryContact: "Client", name: valid.name, street: " ", city: valid.city, state: valid.state, zip: valid.zip
        ), .street)
        XCTAssertEqual(PropertyCreationRequirements.firstInvalidField(
            primaryContact: "Client", name: valid.name, street: valid.street, city: " ", state: valid.state, zip: valid.zip
        ), .city)
        XCTAssertEqual(PropertyCreationRequirements.firstInvalidField(
            primaryContact: "Client", name: valid.name, street: valid.street, city: valid.city, state: "O", zip: valid.zip
        ), .state)
        XCTAssertEqual(PropertyCreationRequirements.firstInvalidField(
            primaryContact: "Client", name: valid.name, street: valid.street, city: valid.city, state: valid.state, zip: "4321"
        ), .zip)
    }
}
