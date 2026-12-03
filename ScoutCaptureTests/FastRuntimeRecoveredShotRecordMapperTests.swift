import Foundation
import XCTest
@testable import ScoutCapture

final class FastRuntimeRecoveredShotRecordMapperTests: XCTestCase {
    func testGuidedExteriorRecoveryPreservesIdentityAndCaptureMetadata() {
        let property = Property(name: "Test property", address: "123 Main")
        let session = Session(propertyID: property.id)
        let orgID = UUID()
        let issueID = UUID()
        let shotID = UUID()
        let date = Date(timeIntervalSince1970: 12345)
        let metadata = SessionMetadata(
            schemaVersion: 1, propertyID: property.id, sessionID: session.id,
            propertyNameAtCapture: property.name, propertyNameAtExport: nil,
            captureProfile: "residential", startedAt: date, endedAt: nil,
            status: .draft, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "iPhone", osVersion: "26",
            shots: [], issues: []
        )
        let shot = ShotMetadata(
            shotID: shotID, propertyID: property.id, sessionID: session.id,
            createdAt: date, updatedAt: date, building: "B2", elevation: "North",
            detailType: "Overview", angleIndex: 3, trade: "Masonry", priority: "Medium",
            shotKey: "b2|north|overview|3", isGuided: true, isFlagged: true,
            issueID: issueID, issueStatus: "open", captureKind: "retake",
            firstCaptureKind: "captured", noteText: "Crack", noteCategory: nil,
            originalFilename: "shot.jpg", originalRelativePath: "Originals/shot.jpg",
            originalByteSize: 42, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: "photo", lens: "wide", exifOrientation: nil,
            latitude: 39.1, longitude: -82.9, accuracyMeters: 3,
            imageWidth: 100, imageHeight: 200
        )
        let destination = URL(fileURLWithPath: "/draft/Originals/shot.jpg")
        let record = FastRuntimeRecoveredShotRecordMapper().record(
            shot: shot, session: session, metadata: metadata, property: property,
            organizationID: orgID, destination: destination
        )

        XCTAssertEqual(record.id, shotID)
        XCTAssertEqual(record.sessionID, session.id)
        XCTAssertEqual(record.propertyID, property.id)
        XCTAssertEqual(record.orgID, orgID)
        XCTAssertEqual(record.capturedAt, date)
        XCTAssertEqual(record.localFilePath, destination.path)
        XCTAssertEqual(record.originalRelativePath, "Originals/shot.jpg")
        XCTAssertEqual(record.captureKind, "retake")
        XCTAssertEqual(record.firstCaptureKind, "captured")
        XCTAssertEqual(record.captureLocationMode, "Exterior")
        XCTAssertEqual(record.metadataContext?.captureIntentSource, "guided")
        XCTAssertEqual(record.metadataContext?.shotKey, "b2|north|overview|3")
        XCTAssertEqual(record.metadataContext?.angleIndex, 3)
        XCTAssertEqual(record.metadataContext?.issueID, issueID)
        XCTAssertEqual(record.metadataContext?.trade, "Masonry")
        XCTAssertEqual(record.metadataContext?.priority, "Medium")
        XCTAssertEqual(record.metadataContext?.detailNote, "Crack")
        XCTAssertEqual(record.metadataContext?.propertyAddress, "123 Main")
        XCTAssertEqual(record.metadataContext?.latitude, 39.1)
    }

    func testInteriorRecoveryDefaultsMissingCaptureKind() {
        let property = Property(name: "Inside")
        let session = Session(propertyID: property.id)
        let date = Date(timeIntervalSince1970: 1)
        let metadata = SessionMetadata(
            schemaVersion: 1, propertyID: property.id, sessionID: session.id,
            propertyNameAtCapture: property.name, propertyNameAtExport: nil,
            startedAt: date, endedAt: nil, status: .draft,
            isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "iPad", osVersion: "26",
            shots: [], issues: []
        )
        let shot = ShotMetadata(
            shotID: UUID(), propertyID: property.id, sessionID: session.id,
            createdAt: date, updatedAt: date, building: "B1", elevation: "Interior",
            detailType: "Kitchen", angleIndex: 1, shotKey: "b1|interior|kitchen|1",
            isGuided: false, isFlagged: false, issueID: nil, issueStatus: nil,
            noteText: nil, noteCategory: nil, originalFilename: "inside.jpg",
            originalRelativePath: "Originals/inside.jpg", originalByteSize: nil,
            stampedFilename: nil, stampedRelativePath: nil, captureMode: nil,
            lens: nil, exifOrientation: nil, latitude: nil, longitude: nil,
            accuracyMeters: nil, imageWidth: nil, imageHeight: nil
        )
        let record = FastRuntimeRecoveredShotRecordMapper().record(
            shot: shot, session: session, metadata: metadata, property: property,
            organizationID: UUID(), destination: URL(fileURLWithPath: "/draft/Originals/inside.jpg")
        )
        XCTAssertEqual(record.captureLocationMode, "Interior")
        XCTAssertEqual(record.metadataContext?.locationMode, "Interior")
        XCTAssertEqual(record.metadataContext?.captureIntentSource, "free")
        XCTAssertEqual(record.captureKind, "captured")
        XCTAssertEqual(record.firstCaptureKind, "captured")
    }
}
