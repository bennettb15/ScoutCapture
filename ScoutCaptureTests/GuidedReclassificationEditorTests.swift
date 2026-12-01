import XCTest
@testable import ScoutCapture

@MainActor
final class GuidedReclassificationEditorTests: XCTestCase {
    private final class SpyEditor: GuidedReclassificationEditing {
        var request: GuidedReclassificationRequest?

        func reclassify(
            _ request: GuidedReclassificationRequest,
            nextAngle: (GuidedShot, String, String, String) -> Int
        ) throws -> GuidedReclassificationResult? {
            self.request = request
            return GuidedReclassificationResult(
                linkedShotID: nil, building: "B1", elevation: "South",
                detailType: "Roofline", angleIndex: 2,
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
        ).appendingPathComponent("GuidedReclass-\(UUID().uuidString)", isDirectory: true)
        let store = LocalStore(testStorageRootURL: root)
        let org = try store.createOrganization(Organization(name: "Test Organization"))
        let property = try store.createProperty(Property(
            orgId: org.id, name: "Test Property", address: "100 Test Way"
        ))
        return (store, property, root)
    }

    func testLocalEditorUpdatesPendingRowWithoutMakingAPhoto() throws {
        let (store, property, root) = try makeStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let row = GuidedShot(
            title: "B1 North Overview", building: "B1",
            targetElevation: "North", detailType: "Overview", angleIndex: 2
        )
        try store.saveGuidedShots([row], propertyID: property.id)
        let sessionID = UUID()
        let editedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let request = GuidedReclassificationRequest(
            propertyID: property.id, sessionID: sessionID,
            guidedShotID: row.id, building: "  ",
            elevation: "South", detailType: "Roofline",
            durableDraftRoot: root.appendingPathComponent("Draft", isDirectory: true),
            activeDraftRoot: nil, editedAt: editedAt
        )

        let result = try XCTUnwrap(LocalGuidedReclassificationEditor(store: store).reclassify(
            request, nextAngle: { guided, building, elevation, detail in
                XCTAssertEqual(guided.id, row.id)
                XCTAssertEqual(building, "B1")
                XCTAssertEqual(elevation, "South")
                XCTAssertEqual(detail, "Roofline")
                return 5
            }
        ))
        let updated = try XCTUnwrap(store.fetchGuidedShots(propertyID: property.id).first)
        XCTAssertEqual(updated.title, "B1 South Roofline")
        XCTAssertEqual(updated.angleIndex, 5)
        XCTAssertEqual(updated.labelEditedAt, editedAt)
        XCTAssertEqual(updated.labelEditedInSessionID, sessionID)
        XCTAssertNil(updated.shot)
        XCTAssertNil(result.linkedShotID)
        XCTAssertEqual(result.shotKey, ShotMetadata.makeShotKey(
            building: "B1", elevation: "South", detailType: "Roofline", angleIndex: 5
        ))
    }

    func testAppStateUsesInjectedEditor() throws {
        let (store, property, root) = try makeStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "GuidedReclass-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "supabase_enabled")
        defaults.set(false, forKey: "supabase_read_enabled")
        defaults.set(false, forKey: "shadow_write_enabled")
        let spy = SpyEditor()
        let appState = AppState(
            localStore: store, userDefaults: defaults,
            guidedReclassificationEditor: spy
        )
        appState._debugRefreshPropertiesLocallyForTests()
        let sessionID = UUID(), guidedID = UUID()

        XCTAssertTrue(appState.fastRuntimeReclassifyGuidedShot(
            propertyID: property.id, sessionID: sessionID, guidedShotID: guidedID,
            building: "B1", elevation: "South", detailType: "Roofline"
        ))
        XCTAssertEqual(spy.request?.propertyID, property.id)
        XCTAssertEqual(spy.request?.sessionID, sessionID)
        XCTAssertEqual(spy.request?.guidedShotID, guidedID)
    }
}
