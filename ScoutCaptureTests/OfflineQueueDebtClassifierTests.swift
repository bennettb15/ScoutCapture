import Foundation
import XCTest
@testable import ScoutCapture

final class OfflineQueueDebtClassifierTests: XCTestCase {
    private func summary(decodeError: String? = nil) -> QueueDebtPayloadSummary {
        QueueDebtPayloadSummary(
            payloadKind: "property",
            payloadOrgID: nil,
            payloadPropertyID: nil,
            payloadSessionID: nil,
            propertyName: nil,
            sessionStatus: nil,
            sessionStartedAt: nil,
            updatedBy: nil,
            decodeError: decodeError
        )
    }

    func testPropertyRLSAndSessionParentRLSRemainDistinct() {
        XCTAssertEqual(OfflineQueueDebtClassifier.classify(
            operation: "upsert_property",
            lastErrorCategory: .authOrRLS,
            lastErrorMessage: "row-level security on properties",
            payloadSummary: summary()
        ), .staleRLSPropertyUpsert)
        XCTAssertEqual(OfflineQueueDebtClassifier.classify(
            operation: "upsert_session",
            lastErrorCategory: .authOrRLS,
            lastErrorMessage: "row-level security on properties",
            payloadSummary: summary()
        ), .staleRLSSessionParentProperty)
    }

    func testSessionTableRLSStaysManualReview() {
        XCTAssertEqual(OfflineQueueDebtClassifier.classify(
            operation: "upsert_session",
            lastErrorCategory: .authOrRLS,
            lastErrorMessage: "row-level security on sessions",
            payloadSummary: summary()
        ), .manualReview)
    }

    func testNetworkPrecedesDecodeFailureAndMalformedPayloadIsUnknown() {
        XCTAssertEqual(OfflineQueueDebtClassifier.classify(
            operation: "upsert_property",
            lastErrorCategory: .network,
            lastErrorMessage: "offline",
            payloadSummary: summary(decodeError: "bad JSON")
        ), .retryCandidate)
        XCTAssertEqual(OfflineQueueDebtClassifier.classify(
            operation: "upsert_property",
            lastErrorCategory: .unknown,
            lastErrorMessage: "invalid record",
            payloadSummary: summary(decodeError: "bad JSON")
        ), .unknown)
    }

    func testExistingAppStateClassificationNameStillResolves() {
        XCTAssertEqual(AppState.QueueDebtClassification.manualReview.rawValue, "manual_review")
    }
}
