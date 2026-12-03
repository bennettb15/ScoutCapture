import XCTest
@testable import ScoutCapture

final class GuidedHistoricalMediaHydrationPlanTests: XCTestCase {
    private func shot(session: Session, flagged: Bool = false) -> ShotMetadata {
        ShotMetadata(
            shotID: UUID(), propertyID: session.propertyID, sessionID: session.id,
            createdAt: session.startedAt, updatedAt: session.startedAt,
            building: "B1", elevation: "North", detailType: "Overview",
            angleIndex: 1, shotKey: "b1|north|overview|1",
            isGuided: true, isFlagged: flagged,
            issueID: flagged ? UUID() : nil, issueStatus: flagged ? "active" : nil,
            noteText: nil, noteCategory: nil,
            originalFilename: "photo.jpg", originalRelativePath: "Originals/photo.jpg",
            originalByteSize: 10, stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    private func metadata(session: Session, shots: [ShotMetadata]) -> SessionMetadata {
        SessionMetadata(
            schemaVersion: 12, propertyID: session.propertyID, sessionID: session.id,
            propertyNameAtCapture: "Test", propertyNameAtExport: nil,
            startedAt: session.startedAt, endedAt: session.endedAt,
            status: session.status, isBaselineSession: false, exportedAt: nil,
            appVersion: "2.0", deviceModel: "Test", osVersion: "Test",
            shots: shots, issues: []
        )
    }

    private func guided() -> GuidedShot {
        GuidedShot(
            title: "B1 N Overview", building: "B1", targetElevation: "North",
            detailType: "Overview", angleIndex: 1
        )
    }

    func testRequestsMissingPriorOrdinaryGuidedPhoto() {
        let propertyID = UUID()
        let prior = Session(
            propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 100),
            status: .completed
        )
        let current = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 200))
        let photo = shot(session: prior)
        let request = GuidedHistoricalMediaHydrationPlan().request(
            propertyID: propertyID, currentSession: current, baselineSessionID: nil,
            guidedShot: guided(), orderedSessions: [current, prior],
            metadataForSession: { $0 == prior.id ? self.metadata(session: prior, shots: [photo]) : nil },
            imageAvailability: { _, _ in
                GuidedHistoricalImageAvailability(
                    absolutePath: "/missing/photo.jpg", relativePath: "Originals/photo.jpg", exists: false
                )
            }
        )
        XCTAssertEqual(request?.sessionID, prior.id)
        XCTAssertEqual(request?.shotID, photo.shotID)
        XCTAssertEqual(request?.relativePathOverride, "Originals/photo.jpg")
    }

    func testAvailablePhotoAndFlaggedPhotoDoNotRequestHydration() {
        let propertyID = UUID()
        let prior = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 100))
        let current = Session(propertyID: propertyID, startedAt: Date(timeIntervalSince1970: 200))
        let ordinary = shot(session: prior)
        let flagged = shot(session: prior, flagged: true)
        let plan = GuidedHistoricalMediaHydrationPlan()
        let available = plan.request(
            propertyID: propertyID, currentSession: current, baselineSessionID: nil,
            guidedShot: guided(), orderedSessions: [prior, current],
            metadataForSession: { $0 == prior.id ? self.metadata(session: prior, shots: [ordinary]) : nil },
            imageAvailability: { _, _ in
                GuidedHistoricalImageAvailability(
                    absolutePath: "/present/photo.jpg", relativePath: "Originals/photo.jpg", exists: true
                )
            }
        )
        let issueOnly = plan.request(
            propertyID: propertyID, currentSession: current, baselineSessionID: nil,
            guidedShot: guided(), orderedSessions: [prior, current],
            metadataForSession: { $0 == prior.id ? self.metadata(session: prior, shots: [flagged]) : nil },
            imageAvailability: { _, _ in
                GuidedHistoricalImageAvailability(
                    absolutePath: "/missing/photo.jpg", relativePath: "Originals/photo.jpg", exists: false
                )
            }
        )
        XCTAssertNil(available)
        XCTAssertNil(issueOnly)
    }
}
