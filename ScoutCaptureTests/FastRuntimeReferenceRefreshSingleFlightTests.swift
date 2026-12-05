import XCTest
@testable import ScoutCapture

@MainActor
final class FastRuntimeReferenceRefreshSingleFlightTests: XCTestCase {
    func testConcurrentReadsForSamePropertyShareOneRequest() async {
        let singleFlight = FastRuntimeReferenceRefreshSingleFlight()
        let propertyID = UUID()
        let organizationID = UUID()
        var requestCount = 0
        let operation: @MainActor () async -> Bool = {
            requestCount += 1
            try? await Task.sleep(for: .milliseconds(100))
            return true
        }

        let first = Task {
            await singleFlight.run(
                propertyID: propertyID, organizationID: organizationID,
                operation: operation
            )
        }
        let second = Task {
            await singleFlight.run(
                propertyID: propertyID, organizationID: organizationID,
                operation: operation
            )
        }

        let results = await [first.value, second.value]
        XCTAssertEqual(results, [true, true])
        XCTAssertEqual(requestCount, 1)
    }
}
