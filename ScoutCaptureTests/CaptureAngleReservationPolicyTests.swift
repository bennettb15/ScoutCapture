import XCTest
@testable import ScoutCapture

final class CaptureAngleReservationPolicyTests: XCTestCase {
    func testContextKeyNormalizesElevationAndLocation() {
        XCTAssertEqual(
            CaptureAngleReservationPolicy.contextKey(
                building: " B1 ", elevation: "North Elevation", detailType: " Overview "
            ),
            CaptureAngleReservationPolicy.contextKey(
                building: "b1", elevation: "north", detailType: "overview"
            )
        )
    }

    func testReservationsFollowPersistedAngleAndStaySeparateAfterReclassification() {
        let north = CaptureAngleReservationPolicy.contextKey(
            building: "B1", elevation: "North", detailType: "Overview"
        )
        let south = CaptureAngleReservationPolicy.contextKey(
            building: "B1", elevation: "South", detailType: "Sidewalk"
        )
        var reservations: [String: Int] = [:]

        XCTAssertEqual(CaptureAngleReservationPolicy.reserveNext(
            contextKey: north, persistedNext: 2, reservations: &reservations
        ), 2)
        XCTAssertEqual(CaptureAngleReservationPolicy.reserveNext(
            contextKey: south, persistedNext: 1, reservations: &reservations
        ), 1)
        XCTAssertEqual(CaptureAngleReservationPolicy.reserveNext(
            contextKey: north, persistedNext: 2, reservations: &reservations
        ), 3)
    }

    func testCachedReservationUsesVisibleAngleOnlyForMatchingContext() {
        let north = "b1|north|overview"
        var reservations: [String: Int] = [:]

        XCTAssertNil(CaptureAngleReservationPolicy.reserveCached(
            contextKey: north, cachedContextKey: "b1|south|sidewalk", cachedNext: 9,
            reservations: &reservations
        ))
        XCTAssertTrue(reservations.isEmpty)
        XCTAssertEqual(CaptureAngleReservationPolicy.reserveCached(
            contextKey: north, cachedContextKey: north, cachedNext: 2,
            reservations: &reservations
        ), 2)
        XCTAssertEqual(CaptureAngleReservationPolicy.reserveCached(
            contextKey: north, cachedContextKey: north, cachedNext: 3,
            reservations: &reservations
        ), 3)
    }

    func testLockedAngleNeverLowersExistingReservation() {
        let key = "b1|north|overview"
        var reservations = [key: 3]
        CaptureAngleReservationPolicy.recordLocked(angle: 1, contextKey: key, reservations: &reservations)
        XCTAssertEqual(reservations[key], 3)
        CaptureAngleReservationPolicy.recordLocked(angle: 4, contextKey: key, reservations: &reservations)
        XCTAssertEqual(reservations[key], 4)
    }
}
