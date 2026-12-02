import Foundation

/// Supplies the startup feature flags without tying AppState to their storage format.
protocol BackendFeatureFlagLoading {
    func load(
        bundle: Bundle,
        userDefaults: UserDefaults,
        environment: [String: String],
        allowSessionSnapshotEnvironmentOverride: Bool,
        allowSessionSnapshotKillSwitchEnvironmentOverride: Bool
    ) -> BackendFeatureFlags
}

struct BackendFeatureFlagLoader: BackendFeatureFlagLoading {
    func load(
        bundle: Bundle,
        userDefaults: UserDefaults,
        environment: [String: String],
        allowSessionSnapshotEnvironmentOverride: Bool,
        allowSessionSnapshotKillSwitchEnvironmentOverride: Bool
    ) -> BackendFeatureFlags {
        BackendFeatureFlags.load(
            bundle: bundle,
            userDefaults: userDefaults,
            environment: environment,
            allowSessionSnapshotEnvironmentOverride: allowSessionSnapshotEnvironmentOverride,
            allowSessionSnapshotKillSwitchEnvironmentOverride: allowSessionSnapshotKillSwitchEnvironmentOverride
        )
    }
}
