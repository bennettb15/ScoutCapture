import Foundation

extension AppState: GuidedReferenceFileChecking {
    func guidedReferenceFileExists(atPath path: String) -> Bool {
        ReportAssetPathResolver.fileExists(atPath: path)
    }
}
