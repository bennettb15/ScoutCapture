import Foundation

/// The replaceable data and service ports used by app features.
struct AppRepositorySet {
    var issueWrite: any IssueWriteRepository
    var issueRead: any IssueReadRepository
    var fieldResolutionPolicy: any FieldResolutionPolicyRepository
    var sessionUploadIntent: any SessionUploadIntentRepository
    var activityEvent: any ActivityEventRepository
    var reportPackage: any ReportPackageRepository
    var propertyStatus: any PropertyStatusRepository
    var userProfileRead: any UserProfileReadRepository
    var organizationAccess: any OrganizationAccessRepository
    var authentication: any AuthenticationRepository
    var sessionRead: any SessionReadRepository
    var sessionWrite: any SessionWriteRepository
    var shotRead: any ShotReadRepository
    var mediaTransfer: any MediaTransferRepository
    var draftCheckpoint: any DraftCheckpointRepository
    var shotWrite: any ShotWriteRepository
    var propertyWrite: any PropertyWriteRepository
    var propertyList: any PropertyListRepository
    var propertySupportRead: any PropertySupportReadRepository
}
