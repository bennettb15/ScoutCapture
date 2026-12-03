import Foundation

/// Builds the default local adapters from one storage source.
struct LocalRepositoryComposition {
    let store: LocalStore

    var fastLaneCurrentGalleryReader: any FastLaneCurrentGalleryReading {
        LocalFastLaneCurrentGalleryReader(localStore: store)
    }

    var fastLanePreviousGalleryReader: any FastLanePreviousGalleryReading {
        LocalFastLanePreviousGalleryReader(localStore: store)
    }

    var propertyCacheStore: any PropertyCacheStoring { LocalPropertyCacheStore(store: store) }
    var propertyCatalogWriter: any PropertyCatalogWriting { LocalPropertyCatalogWriter(store: store) }
    var organizationCatalogStore: any OrganizationCatalogStoring { LocalOrganizationCatalogStore(store: store) }
    var legacyMigrationLedgerStore: any LegacyMigrationLedgerStoring { LocalLegacyMigrationLedgerStore(store: store) }
    var sessionFileLocator: any SessionFileLocating { LocalSessionFileLocator(store: store) }
    var propertyDeltaLocalRepository: any PropertyDeltaLocalRepository { LocalStorePropertyDeltaRepository(store: store) }
    var guidedShotRepository: any GuidedShotRepository { LocalStoreGuidedShotRepository(store: store) }
    var guidedReclassificationEditor: any GuidedReclassificationEditing { LocalGuidedReclassificationEditor(store: store) }
    var issueReclassificationEditor: any IssueReclassificationEditing { LocalIssueReclassificationEditor(store: store) }
    var sessionCatalogWriter: any SessionCatalogWriting { LocalSessionCatalogWriter(store: store) }
    var sessionMetadataWriter: any SessionMetadataWriting { LocalSessionMetadataWriter(store: store) }
    var localDataLifecycle: any LocalDataLifecycleManaging { LocalStoreDataLifecycleManager(store: store) }
    var sessionMediaMaintenance: any SessionMediaMaintaining { LocalSessionMediaMaintenance(store: store) }
    var sessionExportValidator: any SessionExportValidating { LocalSessionExportValidator(store: store) }
    var pendingExportDataPreparer: any PendingExportDataPreparing { LocalPendingExportDataPreparer(store: store) }
    var shotLifecycleStore: any ShotLifecycleStoring { LocalShotLifecycleStore(store: store) }
    var sessionMetadataReader: any SessionMetadataReading { LocalSessionMetadataReader(store: store) }
    var capturedShotMetadataWriter: any CapturedShotMetadataWriting { LocalCapturedShotMetadataWriter(store: store) }
    var guidedReferenceImageStore: any GuidedReferenceImageStoring { LocalGuidedReferenceImageStore(store: store) }
    var reportLibraryFileDeleter: any ReportLibraryFileDeleting { LocalReportLibraryFileDeleter(store: store) }
    var reportOriginalPhotoFileWriter: any ReportOriginalPhotoFileWriting { LocalReportOriginalPhotoFileWriter(store: store) }
    var shotStorageMetadataWriter: any ShotStorageMetadataWriting { LocalShotStorageMetadataWriter(store: store) }
    var guidedReferenceMergeStore: any GuidedReferenceMergeStoring { LocalGuidedReferenceMergeStore(store: store) }
    var fastRuntimeSideControlRowsReader: any FastRuntimeSideControlRowsReading { LocalFastRuntimeSideControlRowsReader(store: store) }
    var portalPunchlistOverlayApplier: any PortalPunchlistOverlayApplying { LocalPortalPunchlistOverlayApplier(store: store) }
    var observationReferenceMerger: any ObservationReferenceMerging { LocalObservationReferenceMerger(store: store) }
    var observationCatalogWriter: any ObservationCatalogWriting { LocalObservationCatalogWriter(store: store) }
    var observationReopenStore: any ObservationReopenPersisting { LocalObservationReopenStore(store: store) }
    var observationCatalogReader: any ObservationCatalogReading { LocalObservationCatalogReader(store: store) }
    var sessionCatalogReader: any SessionCatalogReading { LocalSessionCatalogReader(store: store) }
    var sessionArchiveReader: any SessionArchiveReading { LocalSessionArchiveReader(store: store) }
    var sessionArchiveSnapshotStore: any SessionArchiveSnapshotStoring { LocalSessionArchiveSnapshotStore(store: store) }
    var snapshotUploadWorkStore: any SnapshotUploadWorkStoring { LocalSnapshotUploadWorkStore(store: store) }
    var offlineMutationQueueStore: any OfflineMutationQueueStoring { LocalOfflineMutationQueueStore(store: store) }
    var mediaRecoveryLocalFileResolver: any MediaRecoveryLocalFileResolving { LocalMediaRecoveryFileResolver(store: store) }
    var fastRuntimeOriginalFileHandler: any FastRuntimeOriginalFileHandling { LocalFastRuntimeOriginalFileHandler(store: store) }
}
