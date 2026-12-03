import Foundation
import Supabase

protocol BackendErrorClassifying {
    func isMissingStorageObject(_ error: Error) -> Bool
    func isDuplicateKey(_ error: Error) -> Bool
    func legacyMigrationCategory(for error: Error) -> String?
}

struct SupabaseBackendErrorClassifier: BackendErrorClassifying {
    func isMissingStorageObject(_ error: Error) -> Bool {
        guard let storageError = error as? StorageError else { return false }
        if storageError.statusCode == "404" { return true }
        return storageError.statusCode == "400" &&
            storageError.message.localizedCaseInsensitiveContains("not found")
    }

    func isDuplicateKey(_ error: Error) -> Bool {
        (error as? PostgrestError)?.code == "23505"
    }

    func legacyMigrationCategory(for error: Error) -> String? {
        if let httpError = error as? HTTPError {
            return Self.category(for: httpError.response.statusCode)
        }

        if let postgrestError = error as? PostgrestError {
            let code = postgrestError.code?.uppercased() ?? ""
            let message = postgrestError.message.lowercased()
            if code == "42501" { return "permission_denied" }
            if code == "57014" || code == "57P03" || code == "53300" || code == "53400"
                || code == "40001" || code == "40P01" || code.hasPrefix("08") {
                return "transient_transport_failure"
            }
            if message.contains("timeout") || message.contains("timed out")
                || message.contains("temporar") || message.contains("try again")
                || message.contains("rate limit") || message.contains("too many requests")
                || message.contains("connection") && message.contains("closed") {
                return "transient_transport_failure"
            }
            if code.hasPrefix("22") || code.hasPrefix("23") || code.hasPrefix("42") {
                return "request_rejected"
            }
            return nil
        }

        if let storageError = error as? StorageError {
            if let statusCode = Int(storageError.statusCode ?? ""),
               let category = Self.category(for: statusCode) {
                return category
            }
            let message = storageError.message.lowercased()
            if message.contains("timeout") || message.contains("temporar")
                || message.contains("try again") || message.contains("rate limit")
                || message.contains("too many requests") {
                return "transient_transport_failure"
            }
        }
        return nil
    }

    private static func category(for statusCode: Int) -> String? {
        switch statusCode {
        case 408, 425, 429, 500 ... 599: "transient_transport_failure"
        case 401, 403: "permission_denied"
        case 400 ... 499: "request_rejected"
        default: nil
        }
    }
}
