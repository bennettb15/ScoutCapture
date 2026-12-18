import XCTest
@testable import ScoutCapture

@MainActor
final class FastLaneShutterAccessTests: XCTestCase {
    func testIdleHeartbeatsNeverDimShutterAndRequiredChecksStillDo() async {
        let access = FastLaneShutterAccess()
        XCTAssertFalse(access.canTap(generation: nil))
        for _ in 0..<6 {
            await access.check(.heartbeat) {
                XCTAssertTrue(access.canTap(generation: 1))
                await Task.yield()
                XCTAssertTrue(access.canTap(generation: 1))
            }
        }
        await access.check(.required) { XCTAssertFalse(access.canTap(generation: 1)) }
        XCTAssertTrue(access.canTap(generation: 1))
    }

    func testTapDuringHeartbeatWaitsAndRenewsExactlyOnce() async {
        let access = FastLaneShutterAccess()
        var tap: Task<Void, Never>?
        var events: [String] = []
        await access.check(.heartbeat) {
            tap = access.tap(generation: 7, stillReady: { $0 == 7 }, authorize: { _ in
                events.append("renew")
                return true
            }, capture: { events.append("photo") })
            XCTAssertFalse(access.canTap(generation: 7))
            XCTAssertNil(access.tap(generation: 7, stillReady: { _ in true },
                                    authorize: { _ in true }, capture: { XCTFail() }))
            await Task.yield()
            events.append("ownership checked")
        }
        await tap?.value
        XCTAssertEqual(events, ["ownership checked", "renew", "photo"])
        XCTAssertTrue(access.canTap(generation: 7))
    }

    func testTransferWhileWaitingInvalidatesTap() async {
        let access = FastLaneShutterAccess()
        var current: Int64 = 2
        var tap: Task<Void, Never>?
        await access.check(.heartbeat) {
            tap = access.tap(generation: current, stillReady: { $0 == current },
                             authorize: { _ in XCTFail(); return true }, capture: { XCTFail() })
            current = 3
        }
        XCTAssertNotNil(tap)
        await tap?.value
        XCTAssertTrue(access.canTap(generation: current))
    }

    func testDeniedRenewalAndChangedIntentDoNotShoot() async {
        let access = FastLaneShutterAccess()
        for grant in [false, true] {
            var ready = true
            let tap = access.tap(generation: 2, stillReady: { _ in ready }, authorize: { _ in
                if grant { ready = false }
                return grant
            }, capture: { XCTFail() })
            XCTAssertNotNil(tap)
            await tap?.value
            XCTAssertTrue(access.canTap(generation: 2))
        }
    }

    func testBackgroundingCancelsTapEvenWhenRenewalReturnsSuccess() async {
        let access = FastLaneShutterAccess()
        let tap = access.tap(generation: 2, stillReady: { _ in true }, authorize: { _ in
            access.cancelTap()
            return true
        }, capture: { XCTFail() })
        XCTAssertNotNil(tap)
        await tap?.value
        XCTAssertTrue(access.canTap(generation: 2))
    }
}
