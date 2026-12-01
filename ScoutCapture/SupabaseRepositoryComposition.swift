import Foundation
import Supabase

/// The only place that assembles Supabase adapters for the 2.0 app.
enum SupabaseRepositoryComposition {
    static func make(
        client: SupabaseClient,
        configuration: SupabaseRuntimeConfiguration,
        authenticationOverride: (any AuthenticationRepository)? = nil,
        userProfileReadOverride: (any UserProfileReadRepository)? = nil
    ) -> AppRepositorySet {
        let authentication = authenticationOverride ?? SupabaseAuthenticationRepository(
            client: client, configuration: configuration
        )
        let userProfiles = userProfileReadOverride ?? SupabaseUserProfileReadRepository(client: client)
        return AppRepositorySet(
            issueWrite: SupabaseIssueWriteRepository(client: client),
            issueRead: SupabaseIssueReadRepository(client: client),
            fieldResolutionPolicy: SupabaseFieldResolutionPolicyRepository(client: client),
            sessionUploadIntent: SupabaseSessionUploadIntentRepository(client: client),
            activityEvent: SupabaseActivityEventRepository(client: client),
            reportPackage: SupabaseReportPackageRepository(client: client),
            propertyStatus: SupabasePropertyStatusRepository(client: client),
            userProfileRead: userProfiles,
            organizationAccess: SupabaseOrganizationAccessRepository(client: client, profiles: userProfiles),
            authentication: authentication,
            sessionRead: SupabaseSessionReadRepository(client: client),
            sessionWrite: SupabaseSessionWriteRepository(client: client),
            shotRead: SupabaseShotReadRepository(client: client),
            mediaTransfer: SupabaseMediaTransferRepository(
                client: client, configuration: configuration, authentication: authentication
            ),
            draftCheckpoint: SupabaseDraftCheckpointRepository(client: client),
            shotWrite: SupabaseShotWriteRepository(client: client),
            propertyWrite: SupabasePropertyWriteRepository(client: client),
            propertyList: SupabasePropertyListRepository(client: client),
            propertySupportRead: SupabasePropertySupportReadRepository(client: client)
        )
    }
}
