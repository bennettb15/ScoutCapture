import Foundation
import SwiftUI

enum SessionHubPropertyFilter {
    case all
    case drafts
    case pendingExport
}

struct SessionHubPropertyListItem {
    let name: String
    let clientLine: String?
    let addressLine: String?
    let hasDraft: Bool
    let hasPendingExport: Bool
}

/// Pure Session View search and counter-filter policy.
protocol SessionHubPropertyListProjecting {
    func includes(
        _ item: SessionHubPropertyListItem,
        query: String,
        filter: SessionHubPropertyFilter
    ) -> Bool
}

struct SessionHubPropertyListProjector: SessionHubPropertyListProjecting {
    func includes(
        _ item: SessionHubPropertyListItem,
        query: String,
        filter: SessionHubPropertyFilter
    ) -> Bool {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !normalized.isEmpty {
            let fields = [item.name, item.clientLine ?? "", item.addressLine ?? ""]
            guard fields.contains(where: {
                $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().contains(normalized)
            }) else { return false }
        }
        switch filter {
        case .all: return true
        case .drafts: return item.hasDraft
        case .pendingExport: return item.hasPendingExport
        }
    }
}

private struct SessionHubPropertyListProjectorKey: EnvironmentKey {
    static let defaultValue: any SessionHubPropertyListProjecting = SessionHubPropertyListProjector()
}

extension EnvironmentValues {
    var sessionHubPropertyListProjector: any SessionHubPropertyListProjecting {
        get { self[SessionHubPropertyListProjectorKey.self] }
        set { self[SessionHubPropertyListProjectorKey.self] = newValue }
    }
}
