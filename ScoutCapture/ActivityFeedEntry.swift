import Foundation

struct ActivityFeedEntry: Equatable, Identifiable {
    let id: UUID
    let orgID: UUID
    let sessionID: UUID?
    let eventType: String
    let createdAt: Date
    let displayTitle: String
    let displaySubtitle: String
}
