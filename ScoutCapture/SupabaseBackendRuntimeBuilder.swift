import Foundation
import Supabase

/// Builds the current backend client and its repository implementations.
protocol SupabaseBackendRuntimeBuilding {
    func makeClient(configuration: SupabaseRuntimeConfiguration) -> SupabaseClient?
    func makeRepositories(
        client: SupabaseClient,
        configuration: SupabaseRuntimeConfiguration,
        authenticationOverride: (any AuthenticationRepository)?,
        userProfileReadOverride: (any UserProfileReadRepository)?
    ) -> AppRepositorySet
}

struct SupabaseBackendRuntimeBuilder: SupabaseBackendRuntimeBuilding {
    func makeClient(configuration: SupabaseRuntimeConfiguration) -> SupabaseClient? {
        guard let url = configuration.url, let anonKey = configuration.anonKey else { return nil }
        return SupabaseClient(supabaseURL: url, supabaseKey: anonKey)
    }

    func makeRepositories(
        client: SupabaseClient,
        configuration: SupabaseRuntimeConfiguration,
        authenticationOverride: (any AuthenticationRepository)?,
        userProfileReadOverride: (any UserProfileReadRepository)?
    ) -> AppRepositorySet {
        SupabaseRepositoryComposition.make(
            client: client, configuration: configuration,
            authenticationOverride: authenticationOverride,
            userProfileReadOverride: userProfileReadOverride
        )
    }
}
