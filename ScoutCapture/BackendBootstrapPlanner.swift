import Foundation

enum BackendBootstrapDisposition: Equatable {
    case disabled
    case authenticationOnly
    case unavailable
    case configured
}

/// Chooses the startup path after configuration and feature flags are loaded.
protocol BackendBootstrapPlanning {
    func disposition(
        flags: BackendFeatureFlags,
        configuration: SupabaseRuntimeConfiguration,
        hasAuthenticationOverride: Bool
    ) -> BackendBootstrapDisposition
}

struct BackendBootstrapPlanner: BackendBootstrapPlanning {
    func disposition(
        flags: BackendFeatureFlags,
        configuration: SupabaseRuntimeConfiguration,
        hasAuthenticationOverride: Bool
    ) -> BackendBootstrapDisposition {
        guard flags.supabaseEnabled else { return .disabled }
        guard configuration.isConfigured, configuration.isApprovedV2BackendTarget else {
            return hasAuthenticationOverride ? .authenticationOnly : .unavailable
        }
        return .configured
    }
}
