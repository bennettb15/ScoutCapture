import Foundation

/// Checks whether session JSON is structurally eligible for export diagnostics.
protocol SessionExportValidating {
    func isExportValid(_ metadata: SessionMetadata, phase: String) -> Bool
}

struct LocalSessionExportValidator: SessionExportValidating {
    let store: LocalStore

    func isExportValid(_ metadata: SessionMetadata, phase: String) -> Bool {
        store.validateExport(metadata, phase: phase).passed
    }
}
