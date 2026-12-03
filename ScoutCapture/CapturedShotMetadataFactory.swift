import Foundation

struct CapturedShotMetadataInput {
    let shot: Shot
    let propertyID: UUID
    let sessionID: UUID
    let imageByteSize: Int
    let building: String
    let elevation: String
    let detailType: String
    let angleIndex: Int
    let isGuided: Bool
    let isFlagged: Bool
    let issueID: UUID?
    let issueStatus: String?
    let captureKind: String?
    let firstCaptureKind: String?
    let note: String?
    let trade: String
    let priority: String
    let actorUserID: UUID?
    let actorEmail: String?
    let captureMode: String
    let lens: String?
    let exifOrientation: Int
    let latitude: Double?
    let longitude: Double?
    let accuracyMeters: Double?
    let imageWidth: Int?
    let imageHeight: Int?
}

enum CapturedShotMetadataFactory {
    static func make(_ input: CapturedShotMetadataInput) -> ShotMetadata {
        let localIdentifier = input.shot.imageLocalIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let fileNameFromIdentifier = localIdentifier.isEmpty
            ? ""
            : URL(fileURLWithPath: localIdentifier).lastPathComponent
        let originalFilename = fileNameFromIdentifier.isEmpty
            ? OriginalPhotoFormat.defaultFilename(for: input.shot.id)
            : fileNameFromIdentifier
        let elevation = CanonicalElevation.normalize(input.elevation) ?? input.elevation
        let angleIndex = max(1, input.angleIndex)
        let actorEmail = input.actorEmail?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var metadata = ShotMetadata(
            shotID: input.shot.id,
            propertyID: input.propertyID,
            sessionID: input.sessionID,
            createdAt: input.shot.capturedAt,
            updatedAt: input.shot.capturedAt,
            capturedByUserID: input.actorUserID,
            capturedByEmail: actorEmail?.isEmpty == true ? nil : actorEmail,
            uploadedByUserID: input.actorUserID,
            uploadedByEmail: actorEmail?.isEmpty == true ? nil : actorEmail,
            building: input.building,
            elevation: elevation,
            detailType: input.detailType,
            angleIndex: angleIndex,
            trade: (input.isFlagged && !input.trade.isEmpty) ? input.trade : nil,
            priority: (input.isFlagged && !input.priority.isEmpty) ? input.priority : nil,
            shotKey: ShotMetadata.makeShotKey(
                building: input.building,
                elevation: elevation,
                detailType: input.detailType,
                angleIndex: angleIndex
            ),
            isGuided: input.isGuided,
            isFlagged: input.isFlagged,
            issueID: input.issueID,
            issueStatus: input.issueStatus,
            captureKind: input.captureKind,
            firstCaptureKind: input.firstCaptureKind,
            noteText: input.note,
            noteCategory: nil,
            originalFilename: originalFilename,
            originalRelativePath: "Originals/\(originalFilename)",
            originalByteSize: input.imageByteSize,
            storageBucket: nil,
            storagePath: nil,
            checksumSHA256: nil,
            byteSize: input.imageByteSize,
            uploadState: "pending",
            uploadAttempts: 0,
            lastUploadError: nil,
            stampedFilename: nil,
            stampedRelativePath: nil,
            captureMode: input.captureMode,
            lens: input.lens,
            exifOrientation: input.exifOrientation,
            latitude: input.latitude,
            longitude: input.longitude,
            accuracyMeters: input.accuracyMeters,
            imageWidth: input.imageWidth,
            imageHeight: input.imageHeight
        )
        let stampedFilename = "\(readableStampedBaseName(for: metadata)).jpg"
        metadata.stampedFilename = stampedFilename
        metadata.stampedRelativePath = "Stamped/\(stampedFilename)"
        return metadata
    }

    private static func readableStampedBaseName(for shot: ShotMetadata) -> String {
        let datePart = exportFilenameDateFormatter.string(from: shot.updatedAt)
        let anglePart = "A\(max(1, shot.angleIndex))"
        let parts = [
            sanitizeStampFilenamePart(shot.building),
            sanitizeStampFilenamePart(shot.elevation),
            sanitizeStampFilenamePart(shot.detailType),
            anglePart,
            datePart
        ].filter { !$0.isEmpty }
        let joined = parts.joined(separator: "_")
        return joined.isEmpty ? shot.shotID.uuidString : joined
    }

    private static func sanitizeStampFilenamePart(_ raw: String) -> String {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "_")
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        let scalars = normalized.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let collapsed = String(scalars)
            .replacingOccurrences(of: "__", with: "_")
            .trimmingCharacters(in: CharacterSet(charactersIn: "_-"))
        return String(collapsed.prefix(40))
    }

    private static let exportFilenameDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter
    }()
}
