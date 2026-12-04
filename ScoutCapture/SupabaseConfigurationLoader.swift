import Foundation

/// Supplies the backend target and configuration without depending on AppState.
protocol SupabaseConfigurationLoading {
    func load(
        bundle: Bundle,
        environment: [String: String],
        debugOverrideAllowed: Bool
    ) -> SupabaseRuntimeConfiguration
}

struct SupabaseConfigurationLoader: SupabaseConfigurationLoading {
    func load(
        bundle: Bundle,
        environment: [String: String],
        debugOverrideAllowed: Bool
    ) -> SupabaseRuntimeConfiguration {
        let profileValue = (bundle.object(forInfoDictionaryKey: "SCOUTCAPTURE_BACKEND_PROFILE") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "dev2"
        let backendProfile = SupabaseRuntimeConfiguration.BackendProfile(rawValue: profileValue) ?? .invalid
        let productionSnapshotValidationAllowed = Self.boolEnvironmentValue(
            for: SupabaseRuntimeConfiguration.productionSnapshotValidationEnvKey,
            environment: environment
        )
        let productionSnapshotHydrationAllowed = Self.boolEnvironmentValue(
            for: SupabaseRuntimeConfiguration.productionSnapshotHydrationEnvKey,
            environment: environment
        )
        #if DEBUG
        let overrideAllowed = true
        #else
        let overrideAllowed = debugOverrideAllowed
        #endif
        if overrideAllowed {
            let rawOverrideURL = environment["SCOUTCAPTURE_SUPABASE_URL"]?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let rawOverrideAnonKey = environment["SCOUTCAPTURE_SUPABASE_ANON_KEY"]?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if rawOverrideURL?.isEmpty == false || rawOverrideAnonKey?.isEmpty == false {
                let overrideURL = rawOverrideURL.flatMap(Self.validSupabaseURL(from:))
                let overrideAnonKey = rawOverrideAnonKey?.isEmpty == false ? rawOverrideAnonKey : nil
                let isValid = overrideURL != nil && overrideAnonKey != nil
                return SupabaseRuntimeConfiguration(
                    url: isValid ? overrideURL : nil,
                    anonKey: isValid ? overrideAnonKey : nil,
                    source: isValid ? .environmentOverride : .invalidEnvironmentOverride,
                    backendProfile: backendProfile,
                    overrideURLRawValue: rawOverrideURL,
                    overrideAnonKeyPresent: rawOverrideAnonKey?.isEmpty == false,
                    productionSnapshotValidationAllowed: productionSnapshotValidationAllowed,
                    productionSnapshotHydrationAllowed: productionSnapshotHydrationAllowed
                )
            }
        }

        let rawURL = (bundle.object(forInfoDictionaryKey: "SUPABASE_URL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let rawAnonKey = (bundle.object(forInfoDictionaryKey: "SUPABASE_ANON_KEY") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return SupabaseRuntimeConfiguration(
            url: rawURL.flatMap(Self.validSupabaseURL(from:)),
            anonKey: rawAnonKey,
            source: .infoPlist,
            backendProfile: backendProfile,
            productionSnapshotValidationAllowed: productionSnapshotValidationAllowed,
            productionSnapshotHydrationAllowed: productionSnapshotHydrationAllowed
        )
    }

    private static func boolEnvironmentValue(
        for key: String,
        environment: [String: String]
    ) -> Bool {
        guard let rawValue = environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else {
            return false
        }
        switch rawValue {
        case "1", "true", "yes", "on":
            return true
        default:
            return false
        }
    }

    private static func validSupabaseURL(from rawValue: String) -> URL? {
        guard let url = URL(string: rawValue),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host?.isEmpty == false else {
            return nil
        }
        return url
    }
}
