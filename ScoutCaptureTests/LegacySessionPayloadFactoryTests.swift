import Foundation
import XCTest
@testable import ScoutCapture

final class LegacySessionPayloadFactoryTests: XCTestCase {
    private let propertyID = UUID()
    private let sessionID = UUID()
    private let organizationID = UUID()
    private let actorID = UUID()
    private let lockOwnerID = UUID()

    private func metadata(name: String? = "Captured name") -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12,
            propertyID: propertyID,
            sessionID: sessionID,
            propertyNameAtCapture: name,
            propertyNameAtExport: nil,
            captureProfile: "residential",
            startedAt: Date(timeIntervalSince1970: 1_000),
            endedAt: Date(timeIntervalSince1970: 2_000),
            status: .completed,
            isBaselineSession: false,
            exportedAt: Date(timeIntervalSince1970: 3_000),
            isSealed: true,
            firstDeliveredAt: Date(timeIntervalSince1970: 4_000),
            reExportExpiresAt: Date(timeIntervalSince1970: 5_000),
            appVersion: "test",
            deviceModel: "test",
            osVersion: "test",
            shots: [],
            issues: []
        )
    }

    func testMapsSessionLifecycleAndCoordinationFields() {
        let property = Property(id: propertyID, captureProfile: .residential, name: "Current name")
        let session = Session(propertyID: propertyID, captureProfile: .commercial)
        let lockTime = Date(timeIntervalSince1970: 6_000)
        let payload = LegacySessionPayloadFactory.make(
            sessionID: sessionID,
            propertyID: propertyID,
            organizationID: organizationID,
            property: property,
            metadata: metadata(),
            session: session,
            updatedBy: actorID,
            lockedByUserID: lockOwnerID,
            lockedByDeviceID: "  device-1  ",
            lockedAt: lockTime,
            coordinationTier1Snapshot: "snapshot"
        )
        XCTAssertEqual(payload.id, sessionID)
        XCTAssertEqual(payload.orgID, organizationID)
        XCTAssertEqual(payload.propertyID, propertyID)
        XCTAssertEqual(payload.title, "Captured name")
        XCTAssertEqual(payload.status, "completed")
        XCTAssertEqual(payload.startedAt, Date(timeIntervalSince1970: 1_000).ISO8601Format())
        XCTAssertEqual(payload.completedAt, Date(timeIntervalSince1970: 2_000).ISO8601Format())
        XCTAssertEqual(payload.exportedAt, Date(timeIntervalSince1970: 3_000).ISO8601Format())
        XCTAssertEqual(payload.firstDeliveredAt, Date(timeIntervalSince1970: 4_000).ISO8601Format())
        XCTAssertEqual(payload.reExportExpiresAt, Date(timeIntervalSince1970: 5_000).ISO8601Format())
        XCTAssertEqual(payload.captureProfile, "commercial")
        XCTAssertEqual(payload.updatedBy, actorID)
        XCTAssertEqual(payload.lockedByUserID, lockOwnerID)
        XCTAssertEqual(payload.lockedByDeviceID, "device-1")
        XCTAssertEqual(payload.lockedAt, lockTime.ISO8601Format())
        XCTAssertEqual(payload.coordinationTier1Snapshot, "snapshot")
        XCTAssertEqual(payload.isSealed, true)
    }

    func testFallsBackToCurrentPropertyTitleAndProfile() {
        let property = Property(id: propertyID, captureProfile: .residential, name: "Current name")
        let payload = LegacySessionPayloadFactory.make(
            sessionID: sessionID,
            propertyID: propertyID,
            organizationID: organizationID,
            property: property,
            metadata: metadata(name: nil),
            session: nil,
            updatedBy: nil,
            lockedByUserID: nil,
            lockedByDeviceID: "   ",
            lockedAt: nil,
            coordinationTier1Snapshot: nil
        )
        XCTAssertEqual(payload.title, "Current name")
        XCTAssertEqual(payload.captureProfile, "residential")
        XCTAssertNil(payload.lockedByDeviceID)
    }
}
