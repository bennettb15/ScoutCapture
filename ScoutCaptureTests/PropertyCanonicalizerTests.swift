import XCTest
@testable import ScoutCapture

final class PropertyCanonicalizerTests: XCTestCase {
    private func property(
        id: UUID = UUID(), name: String,
        createdAt: TimeInterval = 1, updatedAt: TimeInterval = 1
    ) -> Property {
        Property(
            id: id, name: name,
            createdAt: Date(timeIntervalSince1970: createdAt),
            updatedAt: Date(timeIntervalSince1970: updatedAt)
        )
    }

    func testNewestUpdateWinsDuplicatePropertyID() {
        let id = UUID()
        let older = property(id: id, name: "Old", updatedAt: 1)
        let newer = property(id: id, name: "New", updatedAt: 2)

        XCTAssertEqual(PropertyCanonicalizer().canonicalize([newer, older]), [newer])
    }

    func testCreatedDateBreaksDuplicateUpdateTie() {
        let id = UUID()
        let older = property(id: id, name: "Old", createdAt: 1, updatedAt: 3)
        let newer = property(id: id, name: "New", createdAt: 2, updatedAt: 3)

        XCTAssertEqual(PropertyCanonicalizer().canonicalize([newer, older]), [newer])
    }

    func testLastInputWinsFullyTiedDuplicate() {
        let id = UUID()
        let first = property(id: id, name: "First")
        let last = property(id: id, name: "Last")

        XCTAssertEqual(PropertyCanonicalizer().canonicalize([first, last]), [last])
    }

    func testOrderingUsesCreatedDateThenCaseInsensitiveNameThenID() {
        let first = property(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                             name: "Zulu", createdAt: 1)
        let alphaB = property(id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
                              name: "alpha", createdAt: 2)
        let alphaA = property(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
                              name: "Alpha", createdAt: 2)

        XCTAssertEqual(PropertyCanonicalizer().ordered([alphaB, first, alphaA]),
                       [first, alphaA, alphaB])
    }
}
