import XCTest
@testable import ScoutCapture

final class OrganizationContactPreserverTests: XCTestCase {
    private func contact(_ name: String) -> OrganizationContact {
        OrganizationContact(name: name)
    }

    func testIncomingContactsTakePriorityWithoutLegacyLookup() {
        let id = UUID()
        let incoming = Organization(id: id, name: "New name", contacts: [contact("Incoming")])
        let existing = Organization(id: id, name: "Old name", contacts: [contact("Existing")])
        var legacyCalls = 0

        let result = OrganizationContactPreserver().merge(
            incoming: [incoming], existing: [existing]
        ) { _, _ in
            legacyCalls += 1
            return [contact("Legacy")]
        }

        XCTAssertEqual(result, [incoming])
        XCTAssertEqual(legacyCalls, 0)
    }

    func testExistingContactsSurviveEmptyRefreshWithIncomingName() {
        let id = UUID()
        let incoming = Organization(id: id, name: "Updated name")
        let existing = Organization(id: id, name: "Old name", contacts: [contact("Existing")])
        var legacyCalls = 0

        let result = OrganizationContactPreserver().merge(
            incoming: [incoming], existing: [existing]
        ) { _, _ in
            legacyCalls += 1
            return []
        }

        XCTAssertEqual(result.first?.name, "Updated name")
        XCTAssertEqual(result.first?.contacts, existing.contacts)
        XCTAssertEqual(legacyCalls, 0)
    }

    func testLegacyContactsAreScopedToMissingOrganizationOnly() {
        let firstID = UUID(), secondID = UUID()
        let first = Organization(id: firstID, name: "First")
        let second = Organization(id: secondID, name: "Second", contacts: [contact("Second current")])
        var lookedUpIDs: [UUID] = []

        let result = OrganizationContactPreserver().merge(
            incoming: [first, second], existing: []
        ) { id, name in
            lookedUpIDs.append(id)
            XCTAssertEqual(name, "First")
            return [contact("First legacy")]
        }

        XCTAssertEqual(lookedUpIDs, [firstID])
        XCTAssertEqual(result.first?.contacts.map(\.name), ["First legacy"])
        XCTAssertEqual(result.last?.contacts.map(\.name), ["Second current"])
    }

    func testMissingContactsRemainEmptyWhenNoSourceHasThem() {
        let incoming = Organization(name: "Empty")
        let result = OrganizationContactPreserver().merge(
            incoming: [incoming], existing: []
        ) { _, _ in [] }
        XCTAssertEqual(result, [incoming])
    }
}
