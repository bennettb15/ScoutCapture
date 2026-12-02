import Foundation

/// Prints the model field names used by the debug schema tool.
enum SessionSchemaPrinter {
    static func printSchema() {
        let sampleSession = SessionMetadata(
            schemaVersion: 5,
            propertyID: UUID(),
            sessionID: UUID(),
            propertyNameAtCapture: nil,
            propertyNameAtExport: nil,
            startedAt: Date(),
            endedAt: nil,
            status: .draft,
            isBaselineSession: false,
            exportedAt: nil,
            appVersion: "debug",
            deviceModel: "debug",
            osVersion: "debug",
            shots: [],
            issues: []
        )

        let sampleShot = ShotMetadata(
            shotID: UUID(),
            propertyID: UUID(),
            sessionID: UUID(),
            createdAt: Date(),
            updatedAt: Date(),
            building: "",
            elevation: "",
            detailType: "",
            angleIndex: 1,
            shotKey: "",
            isGuided: false,
            isFlagged: false,
            issueID: nil,
            issueStatus: nil,
            noteText: nil,
            noteCategory: nil,
            originalFilename: "",
            originalRelativePath: "",
            originalByteSize: nil,
            storageBucket: nil,
            storagePath: nil,
            checksumSHA256: nil,
            byteSize: nil,
            uploadState: "pending",
            uploadAttempts: 0,
            lastUploadError: nil,
            stampedFilename: nil,
            stampedRelativePath: nil,
            captureMode: nil,
            lens: nil,
            exifOrientation: nil,
            orientation: nil,
            latitude: nil,
            longitude: nil,
            accuracyMeters: nil,
            imageWidth: nil,
            imageHeight: nil
        )

        print("---- SessionMetadata Fields ----")
        for child in Mirror(reflecting: sampleSession).children {
            if let label = child.label {
                print(label)
            }
        }

        print("")
        print("---- ShotMetadata Fields ----")
        for child in Mirror(reflecting: sampleShot).children {
            if let label = child.label {
                print(label)
            }
        }
    }
}
