import Foundation

/// Redacts paths, media data, URLs, and credential-looking tokens before display.
enum DiagnosticsTextPreview {
    static func redact(_ message: String) -> String {
        let rawTokens = message.split(separator: " ").map(String.init)
        let redactedPathTokens = rawTokens.enumerated()
            .map { index, token -> String in
                let lower = token.lowercased()
                let previousLower = index > 0 ? rawTokens[index - 1].lowercased() : ""
                if token.hasPrefix("/") || token.hasPrefix("file:") {
                    return "[path]"
                }
                if lower.hasPrefix("data:image") ||
                    lower.hasPrefix("data:video") ||
                    lower.hasPrefix("data:application/octet-stream") {
                    return "[media]"
                }
                if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
                    return "[url]"
                }
                if previousLower == "token" || previousLower == "bearer" || previousLower == "jwt" {
                    return "[redacted]"
                }
                if lower.hasPrefix("token=") ||
                    lower.hasPrefix("access_token=") ||
                    lower.hasPrefix("authorization=") ||
                    lower.hasPrefix("signedurl=") ||
                    lower.contains("token=") ||
                    lower.contains("access_token=") ||
                    lower.contains("signature=") {
                    return "[redacted]"
                }
                return token
            }
            .joined(separator: " ")
        let maxLength = 240
        guard redactedPathTokens.count > maxLength else { return redactedPathTokens }
        return String(redactedPathTokens.prefix(maxLength))
    }

    static func preview(_ value: String?, maxLength: Int = 96) -> String? {
        guard let value else { return nil }
        let sanitized = redact(value)
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sanitized.isEmpty else { return nil }
        guard sanitized.count > maxLength else { return sanitized }
        return String(sanitized.prefix(max(0, maxLength))) + "..."
    }
}
