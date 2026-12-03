import Foundation

struct DraftCheckpointPolicy {
    static func fingerprint(
        rawSessionJSONSHA256: String,
        notes: String?,
        sha256Hex: (Data) -> String
    ) -> String {
        sha256Hex(Data("\(rawSessionJSONSHA256)|\(notes ?? "")".utf8))
    }

    static func retryDelay(
        afterFailureCount attempts: Int,
        isNetworkAvailable: Bool
    ) -> TimeInterval? {
        guard attempts < 5, isNetworkAvailable else { return nil }
        return min(120, Double(15 * attempts))
    }
}
