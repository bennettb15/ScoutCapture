import Foundation

protocol BackendErrorClassifying {
    func isMissingStorageObject(_ error: Error) -> Bool
    func isDuplicateKey(_ error: Error) -> Bool
    func legacyMigrationCategory(for error: Error) -> String?
}
