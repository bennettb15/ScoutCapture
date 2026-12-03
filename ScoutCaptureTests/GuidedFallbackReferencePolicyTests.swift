import XCTest
@testable import ScoutCapture

final class GuidedFallbackReferencePolicyTests: XCTestCase {
    func testPrefersPresentReferencePathThenAvailableLocalIdentifier() {
        let row = GuidedShot(
            title: "B1 N Overview",
            referenceImageLocalIdentifier: " /local.jpg ",
            referenceImagePath: " /reference.jpg "
        )
        let policy = GuidedFallbackReferencePolicy()

        XCTAssertEqual(policy.availablePath(for: row, fileExists: { $0 == "/reference.jpg" }), "/reference.jpg")
        XCTAssertEqual(policy.availablePath(for: row, fileExists: { $0 == "/local.jpg" }), "/local.jpg")
        XCTAssertNil(policy.availablePath(for: row, fileExists: { _ in false }))
    }

    func testIgnoresBlankCandidatesWithoutCheckingThem() {
        let row = GuidedShot(
            title: "B1 N Overview",
            referenceImageLocalIdentifier: " /local.jpg ",
            referenceImagePath: "  "
        )
        var checked: [String] = []

        let result = GuidedFallbackReferencePolicy().availablePath(for: row) { path in
            checked.append(path)
            return true
        }

        XCTAssertEqual(result, "/local.jpg")
        XCTAssertEqual(checked, ["/local.jpg"])
    }
}
