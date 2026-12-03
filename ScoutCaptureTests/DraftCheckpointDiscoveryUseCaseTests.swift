import Foundation
import XCTest
@testable import ScoutCapture

final class DraftCheckpointDiscoveryUseCaseTests: XCTestCase {
    private struct Reader: SessionCatalogReading {
        let sessionsByPropertyID: [UUID: [Session]]
        let failingPropertyID: UUID?

        func fetchSessions(propertyID: UUID) throws -> [Session] {
            if propertyID == failingPropertyID {
                throw NSError(domain: "test", code: 1)
            }
            return sessionsByPropertyID[propertyID] ?? []
        }

        func fetchSessionsForCacheBuild(propertyID: UUID) throws -> [Session] {
            try fetchSessions(propertyID: propertyID)
        }
    }

    func testDiscoversOnlyAccessibleVisibleDraftsInPropertyOrder() {
        let allowedOrg = UUID()
        let deniedOrg = UUID()
        let firstProperty = Property(orgId: allowedOrg, name: "First")
        let deniedProperty = Property(orgId: deniedOrg, name: "Denied")
        let secondProperty = Property(orgId: allowedOrg, name: "Second")
        let firstDraft = Session(propertyID: firstProperty.id)
        let completed = Session(propertyID: firstProperty.id, status: .completed)
        let deletedDraft = Session(propertyID: firstProperty.id, deletedAt: Date())
        let deniedDraft = Session(propertyID: deniedProperty.id)
        let secondDraft = Session(propertyID: secondProperty.id)
        let reader = Reader(
            sessionsByPropertyID: [
                firstProperty.id: [firstDraft, completed, deletedDraft],
                deniedProperty.id: [deniedDraft],
                secondProperty.id: [secondDraft]
            ],
            failingPropertyID: nil
        )
        let result = DraftCheckpointDiscoveryUseCase(sessionCatalogReader: reader).discover(
            properties: [firstProperty, deniedProperty, secondProperty],
            canAccessOrganization: { $0 == allowedOrg }
        )
        XCTAssertEqual(result, [
            DraftCheckpointCandidate(propertyID: firstProperty.id, sessionID: firstDraft.id),
            DraftCheckpointCandidate(propertyID: secondProperty.id, sessionID: secondDraft.id)
        ])
    }

    func testOneLocalReadFailureDoesNotHideOtherDrafts() {
        let organizationID = UUID()
        let broken = Property(orgId: organizationID, name: "Broken")
        let healthy = Property(orgId: organizationID, name: "Healthy")
        let draft = Session(propertyID: healthy.id)
        let reader = Reader(
            sessionsByPropertyID: [healthy.id: [draft]],
            failingPropertyID: broken.id
        )
        let result = DraftCheckpointDiscoveryUseCase(sessionCatalogReader: reader).discover(
            properties: [broken, healthy], canAccessOrganization: { _ in true }
        )
        XCTAssertEqual(result, [DraftCheckpointCandidate(propertyID: healthy.id, sessionID: draft.id)])
    }
}
