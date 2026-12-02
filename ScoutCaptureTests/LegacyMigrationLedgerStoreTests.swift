import XCTest
@testable import ScoutCapture

final class LegacyMigrationLedgerStoreTests: XCTestCase {
    func testPreflightArtifactsAndLedgerUpdatesSurviveReload() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("LegacyMigrationLedger-(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalLegacyMigrationLedgerStore(store: LocalStore(testStorageRootURL: root))
        let summary = LegacyMigrationPreflightLedger.Summary(
            propertyCount: 0, sessionCount: 0, shotCount: 0, mediaCount: 0,
            eligiblePropertyCount: 0, eligibleSessionCount: 0,
            eligibleShotCount: 0, eligibleMediaCount: 0,
            b1PropertyCount: 0, b1SessionCount: 0, b1ShotCount: 0,
            b2WarningPropertyCount: 0, b2WarningSessionCount: 0,
            b2WarningShotCount: 0, missingMediaCount: 0
        )
        let organizationID = UUID()
        var ledger = LegacyMigrationPreflightLedger(
            generatedAt: Date(), activeOrganizationID: organizationID,
            authenticatedUserID: nil, summary: summary,
            properties: [], sessions: [], shots: [], media: []
        )
        let artifacts = try store.writeLegacyMigrationPreflightArtifacts(
            ledger: ledger, reportText: "Preflight test report"
        )
        XCTAssertEqual(artifacts.ledgerURL, store.legacyMigrationLedgerURL())
        XCTAssertEqual(artifacts.reportURL, store.legacyMigrationSummaryReportURL())
        XCTAssertEqual(try String(contentsOf: artifacts.reportURL, encoding: .utf8), "Preflight test report")
        XCTAssertEqual(try store.loadLegacyMigrationLedger().activeOrganizationID, organizationID)

        ledger.schemaVersion += 1
        try store.writeLegacyMigrationLedger(ledger)
        XCTAssertEqual(try store.loadLegacyMigrationLedger().schemaVersion, ledger.schemaVersion)
    }
}
