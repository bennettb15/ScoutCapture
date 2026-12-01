import Foundation

enum PropertyRefreshPriority: Int {
    case fallback = 0
    case background = 1
    case foreground = 2
}

struct PropertyRefreshAuthority {
    let token: UInt64
    let orgID: UUID?
    let priority: PropertyRefreshPriority
    let userID: UUID?
    let contextGeneration: UInt64
    let source: String
}

protocol PropertyRefreshAuthorizing: AnyObject {
    func begin(orgID: UUID?, priority: PropertyRefreshPriority, source: String,
               userID: UUID?, contextGeneration: UInt64) -> PropertyRefreshAuthority
    func shouldApply(properties: [Property], fingerprint: String,
                     authority: PropertyRefreshAuthority?, replacingOrganizationID: UUID?,
                     currentUserID: UUID?, currentContextGeneration: UInt64) -> Bool
    func reset()
}

final class PropertyRefreshAuthorityManager: PropertyRefreshAuthorizing {
    private struct AppliedState {
        let priority: PropertyRefreshPriority
        let fingerprint: String
        let orgScopedCount: Int
    }

    private var nextToken: UInt64 = 0
    private var newestStartedByOrg: [UUID: PropertyRefreshAuthority] = [:]
    private var lastAppliedByOrg: [UUID: AppliedState] = [:]

    func begin(orgID: UUID?, priority: PropertyRefreshPriority, source: String,
               userID: UUID?, contextGeneration: UInt64) -> PropertyRefreshAuthority {
        nextToken &+= 1
        let authority = PropertyRefreshAuthority(
            token: nextToken, orgID: orgID, priority: priority, userID: userID,
            contextGeneration: contextGeneration, source: source
        )
        if let orgID { newestStartedByOrg[orgID] = authority }
        return authority
    }

    func shouldApply(properties: [Property], fingerprint: String,
                     authority: PropertyRefreshAuthority?, replacingOrganizationID: UUID?,
                     currentUserID: UUID?, currentContextGeneration: UInt64) -> Bool {
        guard let authority else { return true }

        guard authority.userID == currentUserID,
              authority.contextGeneration == currentContextGeneration else {
            print("[RefreshAuthority] reject reason=stale_auth_context " +
                  "source=\(authority.source) token=\(authority.token)")
            return false
        }

        guard let organizationID = replacingOrganizationID ?? authority.orgID else {
            return true
        }

        let orgProperties = properties.filter { $0.orgId == organizationID }
        let uniquePropertyIDs = Set(orgProperties.map(\.id))
        guard uniquePropertyIDs.count == orgProperties.count else {
            print("[RefreshAuthority] reject reason=duplicate_property_ids " +
                  "source=\(authority.source) token=\(authority.token) " +
                  "orgID=\(organizationID.uuidString) " +
                  "orgScopedCount=\(orgProperties.count) uniqueCount=\(uniquePropertyIDs.count)")
            return false
        }

        if let newestAuthority = newestStartedByOrg[organizationID],
           newestAuthority.token != authority.token,
           newestAuthority.priority.rawValue >= authority.priority.rawValue {
            print("[RefreshAuthority] reject reason=newer_or_higher_priority_refresh_exists " +
                  "source=\(authority.source) token=\(authority.token) " +
                  "orgID=\(organizationID.uuidString) " +
                  "newestToken=\(newestAuthority.token) newestPriority=\(newestAuthority.priority.rawValue)")
            return false
        }

        if let lastAppliedState = lastAppliedByOrg[organizationID] {
            if lastAppliedState.fingerprint == fingerprint &&
                lastAppliedState.orgScopedCount != orgProperties.count {
                print("[RefreshAuthority] reject reason=fingerprint_count_mismatch " +
                      "source=\(authority.source) token=\(authority.token) " +
                      "orgID=\(organizationID.uuidString) " +
                      "fingerprint=\(fingerprint) " +
                      "incomingCount=\(orgProperties.count) appliedCount=\(lastAppliedState.orgScopedCount)")
                return false
            }

            if lastAppliedState.priority.rawValue > authority.priority.rawValue &&
                (lastAppliedState.fingerprint != fingerprint ||
                 lastAppliedState.orgScopedCount != orgProperties.count) {
                let isExpectedNormalFallbackRejection =
                    authority.priority == .fallback && authority.source == "background_fast_local"
                if !isExpectedNormalFallbackRejection {
                    print("[RefreshAuthority] reject reason=lower_priority_cannot_override " +
                          "source=\(authority.source) token=\(authority.token) " +
                          "orgID=\(organizationID.uuidString) " +
                          "incomingPriority=\(authority.priority.rawValue) " +
                          "appliedPriority=\(lastAppliedState.priority.rawValue)")
                }
                return false
            }
        }

        lastAppliedByOrg[organizationID] = AppliedState(
            priority: authority.priority, fingerprint: fingerprint,
            orgScopedCount: orgProperties.count
        )
        return true
    }

    func reset() {
        nextToken = 0
        newestStartedByOrg = [:]
        lastAppliedByOrg = [:]
    }
}
