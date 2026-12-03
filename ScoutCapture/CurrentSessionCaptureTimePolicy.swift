import Foundation

struct CurrentSessionCaptureTimePolicy {
    func contains(_ timestamp: Date, session: Session?) -> Bool {
        guard let session else { return false }
        if timestamp < session.startedAt { return false }
        if let endedAt = session.endedAt, timestamp > endedAt { return false }
        return true
    }
}
