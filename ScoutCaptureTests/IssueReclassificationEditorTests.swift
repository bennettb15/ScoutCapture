import XCTest
@testable import ScoutCapture

@MainActor
final class IssueReclassificationEditorTests: XCTestCase {
    private final class SpyEditor: IssueReclassificationEditing {
        var request: IssueReclassificationRequest?

        func reclassify(
            _ request: IssueReclassificationRequest,
            nextAngle: (Observation, String, String, String) -> Int
        ) throws -> IssueReclassificationResult? {
            self.request = request
            return IssueReclassificationResult(
                linkedShotID: nil, updatedCurrentShotID: nil,
                building: "B1", elevation: "South", detailType: "Roofline",
                angleIndex: 2,
                shotKey: ShotMetadata.makeShotKey(
                    building: "B1", elevation: "South",
                    detailType: "Roofline", angleIndex: 2
                )
            )
        }
    }

    private func makeStore() throws -> (LocalStore, Property, URL) {
        let root = URL(
            fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture",
            isDirectory: true
        ).appendingPathComponent("IssueReclass-\(UUID().uuidString)", isDirectory: true)
        let store = LocalStore(testStorageRootURL: root)
        let org = try store.createOrganization(Organization(name: "Test Organization"))
        let property = try store.createProperty(Property(
            orgId: org.id, name: "Test Property", address: "100 Test Way"
        ))
        return (store, property, root)
    }

    func testLocalEditorUpdatesIssueWithoutAddingAPhoto() throws {
        let (store, property, root) = try makeStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let issue = Observation(
            propertyID: property.id, statement: "Crack", status: .active,
            building: "B1", targetElevation: "North", detailType: "Overview"
        )
        _ = try store.createObservation(issue)
        let sessionID = UUID()
        let editedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let request = IssueReclassificationRequest(
            propertyID: property.id, sessionID: sessionID,
            observationID: issue.id, building: " ", elevation: "South",
            detailType: "Roofline", durableDraftRoot: root,
            activeDraftRoot: nil, editedAt: editedAt
        )
        let result = try XCTUnwrap(LocalIssueReclassificationEditor(store: store).reclassify(
            request, nextAngle: { observed, building, elevation, detail in
                XCTAssertEqual(observed.id, issue.id)
                XCTAssertEqual(building, "B1")
                XCTAssertEqual(elevation, "South")
                XCTAssertEqual(detail, "Roofline")
                return 5
            }
        ))
        let updated = try XCTUnwrap(store.fetchObservations(propertyID: property.id).first)
        XCTAssertEqual(updated.building, "B1")
        XCTAssertEqual(updated.targetElevation, "South")
        XCTAssertEqual(updated.detailType, "Roofline")
        XCTAssertEqual(updated.targetAngleIndex, 5)
        XCTAssertEqual(updated.updatedInSessionID, sessionID)
        XCTAssertTrue(updated.historyEvents.contains {
            $0.kind == .reclassified && $0.afterValue == "B1 South Roofline"
        })
        XCTAssertNil(result.linkedShotID)
        XCTAssertNil(result.updatedCurrentShotID)
        XCTAssertEqual(result.shotKey, ShotMetadata.makeShotKey(
            building: "B1", elevation: "South", detailType: "Roofline", angleIndex: 5
        ))
    }

    func testAppStateUsesInjectedIssueEditor() throws {
        let (store, property, root) = try makeStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "IssueReclass-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        defaults.set(false, forKey: "supabase_read_enabled")
        defaults.set(false, forKey: "shadow_write_enabled")
        let spy = SpyEditor()
        let appState = AppState(
            localStore: store, userDefaults: defaults,
            issueReclassificationEditor: spy
        )
        appState._debugRefreshPropertiesLocallyForTests()
        let sessionID = UUID(), issueID = UUID()
        XCTAssertTrue(appState.fastRuntimeReclassifyObservation(
            propertyID: property.id, sessionID: sessionID, observationID: issueID,
            building: "B1", elevation: "South", detailType: "Roofline"
        ))
        XCTAssertEqual(spy.request?.propertyID, property.id)
        XCTAssertEqual(spy.request?.sessionID, sessionID)
        XCTAssertEqual(spy.request?.observationID, issueID)
    }
}
