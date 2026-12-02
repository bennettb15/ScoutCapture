import Foundation

/// Persists the manually run legacy migration ledger and preflight report.
protocol LegacyMigrationLedgerStoring {
    func legacyMigrationLedgerURL() -> URL
    func legacyMigrationSummaryReportURL() -> URL
    func loadLegacyMigrationLedger() throws -> LegacyMigrationPreflightLedger
    func writeLegacyMigrationLedger(_ ledger: LegacyMigrationPreflightLedger) throws
    func writeLegacyMigrationPreflightArtifacts(
        ledger: LegacyMigrationPreflightLedger,
        reportText: String
    ) throws -> LegacyMigrationPreflightArtifacts
}

struct LocalLegacyMigrationLedgerStore: LegacyMigrationLedgerStoring {
    let store: LocalStore

    func legacyMigrationLedgerURL() -> URL {
        store.legacyMigrationLedgerURL()
    }

    func legacyMigrationSummaryReportURL() -> URL {
        store.legacyMigrationSummaryReportURL()
    }

    func loadLegacyMigrationLedger() throws -> LegacyMigrationPreflightLedger {
        try store.loadLegacyMigrationLedger()
    }

    func writeLegacyMigrationLedger(_ ledger: LegacyMigrationPreflightLedger) throws {
        try store.writeLegacyMigrationLedger(ledger)
    }

    func writeLegacyMigrationPreflightArtifacts(
        ledger: LegacyMigrationPreflightLedger,
        reportText: String
    ) throws -> LegacyMigrationPreflightArtifacts {
        try store.writeLegacyMigrationPreflightArtifacts(ledger: ledger, reportText: reportText)
    }
}
