import Foundation

/// One result for the Session View's property area. The authentication, access,
/// and property repositories can finish independently, but the view renders only
/// this resolved state.
enum SessionHubDisplayState: Equatable {
    enum Loading: Equatable {
        case initial
        case reconnecting
        case syncing
    }

    enum Ready: Equatable {
        case noOrganization
        case empty
        case noMatches
        case properties
        case cachedProperties(CachedStatus)
    }

    enum CachedStatus: Equatable {
        case offline
        case reconnecting
        case reconnectFailed
    }

    enum Failure: Equatable {
        case offline
        case organization
        case properties
        case reconnect
    }

    case loading(Loading)
    case ready(Ready)
    case error(Failure)
}

struct SessionHubDisplayInput {
    let networkAvailable: Bool
    let requiresAuthentication: Bool
    let organizationReady: Bool
    let organizationLoadFailed: Bool
    let hasActiveOrganization: Bool
    let initialLoading: Bool
    let reconnecting: Bool
    let reconnectFailed: Bool
    let propertyLoadState: AppState.InitialPropertyListLoadState
    let hasProperties: Bool
    let hasDisplayedPropertiesForActiveOrganization: Bool
    let propertyLoading: Bool
    let organizationSwitchLoading: Bool
    let confirmedInitialEmpty: Bool
    let showStartupPlaceholders: Bool
    let hasNoPropertiesInView: Bool
    let hasNoMatches: Bool

    func resolve() -> SessionHubDisplayState {
        let canKeepDisplayedProperties = hasActiveOrganization && hasProperties &&
            hasDisplayedPropertiesForActiveOrganization
        if !networkAvailable && canKeepDisplayedProperties {
            return .ready(.cachedProperties(.offline))
        }
        if !networkAvailable { return .error(.offline) }

        // Once an offline session regains a connection, keep one refresh message
        // visible while authentication, organization, and properties settle.
        if reconnecting {
            return canKeepDisplayedProperties
                ? .ready(.cachedProperties(.reconnecting)) : .loading(.reconnecting)
        }
        if reconnectFailed {
            return canKeepDisplayedProperties
                ? .ready(.cachedProperties(.reconnectFailed)) : .error(.reconnect)
        }

        if requiresAuthentication && !organizationReady {
            return organizationLoadFailed ? .error(.organization) : .loading(.initial)
        }

        let needsFirstRemoteList = requiresAuthentication && hasActiveOrganization && !hasProperties
        if needsFirstRemoteList && propertyLoadState == .failed &&
            !initialLoading && !propertyLoading && !organizationSwitchLoading {
            return .error(.properties)
        }
        if initialLoading || (needsFirstRemoteList && !confirmedInitialEmpty) {
            return .loading(.initial)
        }
        if requiresAuthentication && !hasActiveOrganization {
            return .ready(.noOrganization)
        }
        if showStartupPlaceholders { return .loading(.syncing) }

        if hasNoPropertiesInView {
            if requiresAuthentication &&
                (propertyLoadState != .loaded || (!hasProperties && !confirmedInitialEmpty)) {
                return .loading(.initial)
            }
            return .ready(.empty)
        }
        return hasNoMatches ? .ready(.noMatches) : .ready(.properties)
    }
}
