import Foundation

struct OfflineReplaySelectionPolicy {
    static let noteReconnectSource = "app_issue_note_reconnect"

    struct Selection {
        let replayable: [OfflineQueuedMutation]
        let eligibleCount: Int
        let skippedBackoffCount: Int
        let cappedReplayCount: Int
        let attemptLimit: Int?
    }

    static func select(
        _ mutations: [OfflineQueuedMutation],
        source: String,
        now: Date,
        automaticLaunchAttemptLimit: Int
    ) -> Selection {
        var skippedBackoffCount = 0
        let eligible = mutations.filter { mutation in
            if source.hasPrefix("app_issue_note") && mutation.operation != "add_issue_note" {
                return false
            }
            if mutation.isAcknowledgedHistoricalDebt {
                return false
            }
            if mutation.status == .failed,
               source != noteReconnectSource,
               let nextAttemptAt = mutation.nextAttemptAt,
               now < nextAttemptAt {
                skippedBackoffCount += 1
                return false
            }
            switch mutation.status {
            case .pending, .failed:
                return true
            case .inFlight, .completed:
                return false
            }
        }
        .sorted { lhs, rhs in
            if lhs.createdAt != rhs.createdAt {
                return lhs.createdAt < rhs.createdAt
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        let attemptLimit = source.hasPrefix("launch") ? automaticLaunchAttemptLimit : nil
        let replayable: [OfflineQueuedMutation]
        let cappedReplayCount: Int
        if let attemptLimit, eligible.count > attemptLimit {
            replayable = Array(eligible.prefix(attemptLimit))
            cappedReplayCount = eligible.count - attemptLimit
        } else {
            replayable = eligible
            cappedReplayCount = 0
        }
        return Selection(
            replayable: replayable,
            eligibleCount: eligible.count,
            skippedBackoffCount: skippedBackoffCount,
            cappedReplayCount: cappedReplayCount,
            attemptLimit: attemptLimit
        )
    }

    static func backoffInterval(forAttemptCount attemptCount: Int) -> TimeInterval {
        switch attemptCount {
        case ...0: return 0
        case 1: return 30
        case 2: return 120
        case 3: return 600
        default: return 1800
        }
    }
}
