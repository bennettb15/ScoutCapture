import Foundation
import Supabase

/// Builds the current backend client and its repository implementations.
protocol SupabaseBackendRuntimeBuilding {
    func makeRepositories(
        configuration: SupabaseRuntimeConfiguration,
        authenticationOverride: (any AuthenticationRepository)?,
        userProfileReadOverride: (any UserProfileReadRepository)?
    ) -> AppRepositorySet?
}

struct SupabaseBackendRuntimeBuilder: SupabaseBackendRuntimeBuilding {
    func makeRepositories(
        configuration: SupabaseRuntimeConfiguration,
        authenticationOverride: (any AuthenticationRepository)?,
        userProfileReadOverride: (any UserProfileReadRepository)?
    ) -> AppRepositorySet? {
        guard let url = configuration.url, let anonKey = configuration.anonKey else { return nil }
        let client = SupabaseClient(supabaseURL: url, supabaseKey: anonKey)
        return SupabaseRepositoryComposition.make(
            client: client, configuration: configuration,
            authenticationOverride: authenticationOverride,
            userProfileReadOverride: userProfileReadOverride
        )
    }
}
