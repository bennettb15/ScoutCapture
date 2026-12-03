import Foundation

/// Completion, report, and maintenance outcomes shared with camera and diagnostics UI.
enum FastRuntimeResults {
    struct FastRuntimePrototypeCleanupResult: Equatable {
        let indexDeleted: Bool
        let draftFolderDeleted: Bool
        let tempFoldersDeletedCount: Int
        let claimReleaseAttemptCount: Int
        let claimReleaseSuccessCount: Int
        let claimReleaseMessages: [String]

        var summary: String {
            [
                "index_deleted=\(indexDeleted)",
                "draft_folder_deleted=\(draftFolderDeleted)",
                "temp_folders_deleted=\(tempFoldersDeletedCount)",
                "claim_release_success=\(claimReleaseSuccessCount)/\(claimReleaseAttemptCount)"
            ].joined(separator: " ")
        }
    }

    typealias FastRuntimeCompleteDryRunShotSummary = FastRuntimeCompletionShotSummary

    struct FastRuntimeCompleteDryRunResult: Equatable, Identifiable {
        let id = UUID()
        let isValid: Bool
        let propertyID: UUID
        let sessionID: UUID
        let sessionType: SessionType
        let orgID: UUID?
        let ownerUserID: UUID?
        let ownerEmail: String?
        let ownerDeviceID: String?
        let metadataSource: String
        let photoCount: Int
        let metadataPhotoCount: Int
        let missingFilesCount: Int
        let missingFields: [String]
        let warnings: [String]
        let corruptMetadataMessage: String?
        let totalBytes: Int64
        let wouldCreate: [String]
        let wouldUpload: [String]
        let shots: [FastRuntimeCompleteDryRunShotSummary]

        var title: String {
            isValid ? "Complete Dry Run Valid" : "Complete Dry Run Failed"
        }

        var summary: String {
            [
                "valid=\(isValid)",
                "photos=\(photoCount)",
                "metadata=\(metadataPhotoCount)",
                "missing_files=\(missingFilesCount)",
                "session_type=\(sessionType.rawValue)"
            ].joined(separator: " ")
        }
    }

    typealias FastRuntimeOriginalUploadProgress = OriginalUploadProgressRecord
    typealias FastRuntimePreparedOriginalUpload = PreparedOriginalUploadRecord

    struct FastRuntimeCompleteUploadShotResult: Equatable, Identifiable {
        let id: UUID
        let localFilePath: String
        let storageBucket: String?
        let storagePath: String?
        let byteSize: Int?
        let checksumSHA256: String?
        let uploaded: Bool
        let errorMessage: String?
    }

    struct FastRuntimeCompleteUploadResult: Equatable, Identifiable {
        let id = UUID()
        let success: Bool
        let dryRun: FastRuntimeCompleteDryRunResult
        let uploadedFilesCount: Int
        let createdRowsSummary: [String]
        let sessionStatus: String
        let propertyStatus: String
        let packageSummary: String
        let lockReleased: Bool
        let localDraftMarkedUploaded: Bool
        let errorMessage: String?
        let diagnostics: [String]
        let shots: [FastRuntimeCompleteUploadShotResult]
        let totalMilliseconds: Double
        var serverCompletedSnapshotID: UUID? = nil

        var title: String {
            success ? "Fast Upload Complete" : "Fast Upload Failed"
        }
    }

    struct FastRuntimeReportPackageFileCandidate: Equatable, Identifiable {
        let id = UUID()
        let reportType: String
        let storageBucket: String
        let storagePath: String
        let filename: String
    }

    struct FastRuntimeReportPackageDryRunShot: Equatable, Identifiable {
        let id: UUID
        let captureKind: String?
        let storageBucket: String?
        let storagePath: String?
        let storageObjectExists: Bool
        let shotByteSize: Int?
        let storageByteSize: Int?
        let checksumSHA256: String?
        let uploadState: String
    }

    struct FastRuntimeReportPackageDryRunResult: Equatable, Identifiable {
        let id = UUID()
        let isValid: Bool
        let propertyID: UUID
        let sessionID: UUID?
        let sessionType: SessionType
        let orgID: UUID?
        let sessionStatus: String?
        let propertyStatus: String?
        let propertyStatusPendingExportSessionID: UUID?
        let snapshotID: UUID?
        let snapshotStorageBucket: String?
        let snapshotStoragePath: String?
        let snapshotPayloadBytes: Int?
        let rawSessionJSONSHA256: String?
        let snapshotPayloadSHA256: String?
        let reportPackageID: UUID?
        let reportPackageIdempotencyKey: String?
        let reportMode: String
        let emailWordingType: String
        let shotCount: Int
        let storageObjectCount: Int
        let missingFields: [String]
        let errors: [String]
        let warnings: [String]
        let wouldCreate: [String]
        let fileCandidates: [FastRuntimeReportPackageFileCandidate]
        let shots: [FastRuntimeReportPackageDryRunShot]
        let sideEffectCounts: [String: Int]
        let totalMilliseconds: Double

        var title: String {
            isValid ? "Report Package Dry Run Valid" : "Report Package Dry Run Failed"
        }
    }

    struct FastRuntimeReportHandoffResult: Equatable, Identifiable {
        let id = UUID()
        let success: Bool
        let dryRun: FastRuntimeReportPackageDryRunResult
        let snapshotID: UUID?
        let snapshotPath: String?
        let snapshotBucket: String?
        let snapshotPayloadSHA256: String?
        let rawSessionJSONSHA256: String?
        let sessionID: UUID?
        let sessionType: SessionType
        let reportMode: String
        let shotCount: Int?
        let idempotencyKey: String?
        let dispatchExpected: Bool?
        let dispatchStatus: String?
        let reused: Bool?
        let functionStatus: String
        let errorMessage: String?
        let totalMilliseconds: Double

        var title: String {
            success ? "Fast Report Handoff Succeeded" : "Fast Report Handoff Failed"
        }
    }

    struct FastRuntimePendingExportCleanupResult: Equatable, Identifiable {
        let id = UUID()
        let success: Bool
        let dryRun: FastRuntimeReportPackageDryRunResult
        let sessionID: UUID?
        let propertyStatus: String?
        let errorMessage: String?
        let totalMilliseconds: Double

        var title: String {
            success ? "Pending Export Marked Delivered" : "Pending Export Cleanup Failed"
        }
    }
}
