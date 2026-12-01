import XCTest
@testable import ScoutCapture

final class GuidedLifecycleEditorTests: XCTestCase {
    private enum StoreFailure: Error { case failed }

    private final class FakeRepository: GuidedShotRepository {
        var rows: [GuidedShot]
        var saves = 0
        var failSave = false

        init(_ rows: [GuidedShot]) { self.rows = rows }

        func fetch(propertyID: UUID) throws -> [GuidedShot] { rows }

        func save(_ shots: [GuidedShot], propertyID: UUID) throws {
            if failSave { throw StoreFailure.failed }
            rows = shots
            saves += 1
        }
    }

    func testRetireSavesTrimmedReasonAndPreservesPhoto() throws {
        let linkedPhoto = Shot()
        let row = GuidedShot(
            title: "North overview", shot: linkedPhoto, isCompleted: true,
            skipReason: .obstructed, skipSessionID: UUID()
        )
        let untouched = GuidedShot(title: "East overview")
        let repository = FakeRepository([row, untouched])
        let editor = GuidedLifecycleEditor(repository: repository)
        let sessionID = UUID()
        let date = Date(timeIntervalSince1970: 1_800_000_000)

        XCTAssertTrue(try editor.retire(
            propertyID: UUID(), sessionID: sessionID, guidedShotID: row.id,
            reason: "  Duplicate angle \n", at: date
        ))
        XCTAssertEqual(repository.rows[0].status, .retired)
        XCTAssertTrue(repository.rows[0].isRetired)
        XCTAssertEqual(repository.rows[0].retiredAt, date)
        XCTAssertEqual(repository.rows[0].retiredReason, "Duplicate angle")
        XCTAssertEqual(repository.rows[0].retiredInSessionID, sessionID)
        XCTAssertNil(repository.rows[0].skipReason)
        XCTAssertNil(repository.rows[0].skipSessionID)
        XCTAssertEqual(repository.rows[0].shot, linkedPhoto)
        XCTAssertTrue(repository.rows[0].isCompleted)
        XCTAssertEqual(repository.rows[1], untouched)
        XCTAssertEqual(repository.saves, 1)
    }

    func testRestoreClearsRetirementAndKeepsPreservedPhoto() throws {
        let photo = Shot()
        let row = GuidedShot(
            status: .retired, title: "North overview", shot: photo,
            isCompleted: true, isRetired: true,
            retiredAt: Date(), retiredReason: "Duplicate angle",
            retiredInSessionID: UUID()
        )
        let repository = FakeRepository([row])
        let editor = GuidedLifecycleEditor(repository: repository)
        let sessionID = UUID()
        let date = Date(timeIntervalSince1970: 1_800_000_000)

        XCTAssertTrue(try editor.restore(
            propertyID: UUID(), sessionID: sessionID,
            guidedShotID: row.id, at: date
        ))
        XCTAssertEqual(repository.rows[0].status, .active)
        XCTAssertFalse(repository.rows[0].isRetired)
        XCTAssertNil(repository.rows[0].retiredAt)
        XCTAssertNil(repository.rows[0].retiredReason)
        XCTAssertNil(repository.rows[0].retiredInSessionID)
        XCTAssertEqual(repository.rows[0].reassignedAt, date)
        XCTAssertEqual(repository.rows[0].reassignedInSessionID, sessionID)
        XCTAssertEqual(repository.rows[0].shot, photo)
    }

    func testInvalidReasonMissingRowAndSaveFailureDoNotPersist() throws {
        let row = GuidedShot(title: "North overview")
        let repository = FakeRepository([row])
        let editor = GuidedLifecycleEditor(repository: repository)
        let propertyID = UUID(), sessionID = UUID()

        XCTAssertFalse(try editor.retire(
            propertyID: propertyID, sessionID: sessionID,
            guidedShotID: row.id, reason: "  \n", at: Date()
        ))
        XCTAssertFalse(try editor.retire(
            propertyID: propertyID, sessionID: sessionID,
            guidedShotID: UUID(), reason: "duplicate", at: Date()
        ))
        XCTAssertFalse(try editor.restore(
            propertyID: propertyID, sessionID: sessionID,
            guidedShotID: UUID(), at: Date()
        ))
        XCTAssertEqual(repository.saves, 0)

        repository.failSave = true
        XCTAssertThrowsError(try editor.retire(
            propertyID: propertyID, sessionID: sessionID,
            guidedShotID: row.id, reason: "duplicate", at: Date()
        ))
        XCTAssertEqual(repository.rows[0], row)
    }

    func testGuidedRowReasonRoundTripsAndOldRowsRemainDecodable() throws {
        let row = GuidedShot(
            status: .retired, title: "North overview", isRetired: true,
            retiredReason: "Duplicate angle"
        )
        let data = try JSONEncoder().encode(row)
        XCTAssertEqual(try JSONDecoder().decode(GuidedShot.self, from: data).retiredReason, "Duplicate angle")

        var oldRow = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        oldRow.removeValue(forKey: "retiredReason")
        let oldData = try JSONSerialization.data(withJSONObject: oldRow)
        XCTAssertNil(try JSONDecoder().decode(GuidedShot.self, from: oldData).retiredReason)
    }
}
