import XCTest
@testable import ScoutCapture

final class FlaggedHistoricalMediaHydrationPlanTests: XCTestCase {
    func testSkipsPresentAndAlreadyRequestedPhotosBeforeMissingCandidate() {
        let propertyID = UUID()
        let present = FlaggedHistoricalMediaCandidate(
            sessionID: UUID(), shotID: UUID(), path: "/present.jpg",
            exists: true, relativePath: "Originals/present.jpg"
        )
        let attempted = FlaggedHistoricalMediaCandidate(
            sessionID: UUID(), shotID: UUID(), path: "/missing-1.jpg",
            exists: false, relativePath: "Originals/missing-1.jpg"
        )
        let missing = FlaggedHistoricalMediaCandidate(
            sessionID: UUID(), shotID: UUID(), path: "/missing-2.jpg",
            exists: false, relativePath: "Originals/missing-2.jpg"
        )
        let attemptedKey = "\(attempted.sessionID.uuidString.lowercased())|\(attempted.shotID.uuidString.lowercased())"

        let request = FlaggedHistoricalMediaHydrationPlan().request(
            propertyID: propertyID,
            candidates: [present, attempted, missing],
            attemptedRequestKeys: [attemptedKey]
        )

        XCTAssertEqual(request?.propertyID, propertyID)
        XCTAssertEqual(request?.sessionID, missing.sessionID)
        XCTAssertEqual(request?.shotID, missing.shotID)
        XCTAssertEqual(request?.relativePathOverride, missing.relativePath)
    }

    func testRequiresAUsableMissingPath() {
        let noPath = FlaggedHistoricalMediaCandidate(
            sessionID: UUID(), shotID: UUID(), path: "  ",
            exists: false, relativePath: "Originals/photo.jpg"
        )
        let request = FlaggedHistoricalMediaHydrationPlan().request(
            propertyID: UUID(), candidates: [noPath], attemptedRequestKeys: []
        )
        XCTAssertNil(request)
    }
}
