import Combine
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

private extension UIImage.Orientation {
    init(from orientation: CGImagePropertyOrientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

// MARK: - Report Library Model (SCOUT file storage per property/session)

final class ReportLibraryModel: ObservableObject {
    typealias MediaHydrationHandler = @Sendable ([AppState.OperationalMediaHydrationRequest]) async -> Bool
    enum SavePhotoError: Error {
        case missingCGImage
        case imageDestinationCreateFailed
        case imageDestinationFinalizeFailed
        case directoryMissing(String)
        case writeFailed(Error)
        case setAttributesFailed(Error)

        var shortReason: String {
            switch self {
            case .missingCGImage:
                return "Missing image"
            case .imageDestinationCreateFailed:
                return "Destination create"
            case .imageDestinationFinalizeFailed:
                return "Finalize"
            case .directoryMissing:
                return "Directory missing"
            case .writeFailed:
                return "Write"
            case .setAttributesFailed:
                return "Set attributes"
            }
        }
    }

    struct EmbeddedCaptureTime {
        let captureDate: Date
        let localDateTimeString: String
        let subsecString: String
        let tzOffsetString: String
        let iso8601WithOffset: String

        init(captureDate: Date) {
            self.captureDate = captureDate
            self.localDateTimeString = ReportLibraryModel.exifTimestampFormatter.string(from: captureDate)
            self.subsecString = ReportLibraryModel.exifSubsecFormatter.string(from: captureDate)
            self.tzOffsetString = ReportLibraryModel.exifOffsetString(for: captureDate)
            self.iso8601WithOffset = ReportLibraryModel.iso8601WithOffsetString(for: captureDate)
        }
    }

    struct EmbeddedMetadataContext {
        var propertyID: UUID?
        var propertyName: String?
        var propertyAddress: String?
        var sessionID: UUID?
        var shotID: UUID?
        var shotKey: String?
        var building: String?
        var elevation: String?
        var detailType: String?
        var angleIndex: Int?
        var trade: String?
        var priority: String? = nil
        var isGuided: Bool?
        var isFlagged: Bool?
        var issueStatus: String?
        var detailNote: String?
        var captureMode: String?
        var lens: String?
        var orientation: String?
        var capturedExifOrientationRaw: UInt32?
        var latitude: Double?
        var longitude: Double?
        var accuracyMeters: Double?
        var appVersion: String?
        var osVersion: String?
        var deviceModel: String?
        var schemaVersion: Int?
    }

    static func sourceExifOrientationRaw(from data: Data) -> UInt32? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let raw = (properties[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value,
              (1...8).contains(raw) else { return nil }
        return raw
    }

    static func cgOrientationRawFromDevice(_ orientation: UIDeviceOrientation) -> UInt32 {
        switch orientation {
        case .portrait:
            return CGImagePropertyOrientation.right.rawValue
        case .portraitUpsideDown:
            return CGImagePropertyOrientation.left.rawValue
        case .landscapeLeft:
            return CGImagePropertyOrientation.up.rawValue
        case .landscapeRight:
            return CGImagePropertyOrientation.down.rawValue
        default:
            return CGImagePropertyOrientation.right.rawValue
        }
    }

    @Published private(set) var assets: [ReportAsset] = []
    @Published private(set) var albumTitle: String = ""
    private let activeAlbumTitleKey = "scout.activeReport.albumTitle.v1"
    private let fileManager = FileManager.default
    private var propertyID: UUID?
    private var sessionID: UUID?
    private var readSources: ReportLibraryReadSources?
    private var fileDeleter: (any ReportLibraryFileDeleting)?
    private var originalPhotoFileWriter: (any ReportOriginalPhotoFileWriting)?
    private var mediaHydrationHandler: MediaHydrationHandler?
    private var pendingHydrationSignature: String?
    private var pendingHydrationSessionID: UUID?

    static func imageDimensions(at url: URL) -> (width: Int, height: Int) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return (0, 0)
        }

        let width = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let height = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        return (width, height)
    }

    init() {
        albumTitle = UserDefaults.standard.string(forKey: activeAlbumTitleKey) ?? ""
    }

    func setActiveReportTitle(_ title: String) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)

        if t != albumTitle {
            albumTitle = t
            UserDefaults.standard.set(t, forKey: activeAlbumTitleKey)
        } else {
            albumTitle = t
            UserDefaults.standard.set(t, forKey: activeAlbumTitleKey)
        }
    }

    func fetchMatchingReportAlbums(completion: @escaping ([String]) -> Void) {
        DispatchQueue.main.async {
            completion([])
        }
    }

    func setSessionContext(propertyID: UUID?, sessionID: UUID?) {
        self.propertyID = propertyID
        self.sessionID = sessionID
        reloadAssets()
    }

    func setReadSources(_ sources: ReportLibraryReadSources) {
        readSources = sources
    }

    func setFileDeleter(_ deleter: any ReportLibraryFileDeleting) {
        fileDeleter = deleter
    }

    func setOriginalPhotoFileWriter(_ writer: any ReportOriginalPhotoFileWriting) {
        originalPhotoFileWriter = writer
    }

    func setMediaHydrationHandler(_ handler: MediaHydrationHandler?) {
        mediaHydrationHandler = handler
    }

    private func galleryRelativePathCandidates(for shot: ShotMetadata) -> [String] {
        let existing = shot.originalRelativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !existing.isEmpty {
            return [existing]
        }
        let originalFilename = shot.originalFilename.trimmingCharacters(in: .whitespacesAndNewlines)
        if !originalFilename.isEmpty {
            return ["Originals/\(originalFilename)"]
        }
        return [
            "Originals/\(OriginalPhotoFormat.defaultFilename(for: shot.shotID))",
            "Originals/\(OriginalPhotoFormat.legacyHEICFilename(for: shot.shotID))"
        ]
    }

    func reloadAssets() {
        guard let propertyID, let sessionID, let readSources else {
            assets = []
            return
        }
        if pendingHydrationSessionID != sessionID {
            pendingHydrationSessionID = sessionID
            pendingHydrationSignature = nil
        }
        let sessionFolder = readSources.files.sessionFolderURL(propertyID: propertyID, sessionID: sessionID)
        let originals = readSources.files.originalsFolderURL(propertyID: propertyID, sessionID: sessionID)
        let sessionWindow: (start: Date, end: Date?)? = {
            guard let session = (try? readSources.sessions.fetchSessions(propertyID: propertyID))?.first(where: { $0.id == sessionID }) else {
                return nil
            }
            return (session.startedAt, session.endedAt)
        }()

        // Fast path: build the gallery list from session metadata without touching image bytes.
        // This keeps current/previous toggles responsive even when iCloud files are cold.
        var out: [ReportAsset] = []
        let loadedMetadata = try? readSources.metadata.loadSessionMetadata(propertyID: propertyID, sessionID: sessionID)
        let hasMetadataRows = !(loadedMetadata?.shots.isEmpty ?? true)
        if let metadata = loadedMetadata, hasMetadataRows {
            var missingRequests: [AppState.OperationalMediaHydrationRequest] = []
            out = metadata.shots
                .filter { $0.isActiveForDefaultWorkflows }
                .sorted { lhs, rhs in
                    if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
                    return lhs.shotID.uuidString < rhs.shotID.uuidString
                }
                .compactMap { shot in
                    guard shot.sessionID == sessionID else { return nil }
                    // Only surface shots that belong to this session's capture window.
                    if let window = sessionWindow {
                        if shot.createdAt < window.start { return nil }
                        if let end = window.end, shot.createdAt > end { return nil }
                    }
                    let relativeCandidates = self.galleryRelativePathCandidates(for: shot)
                    guard let primaryRelative = relativeCandidates.first, !primaryRelative.isEmpty else { return nil }
                    let url = relativeCandidates
                        .map { sessionFolder.appendingPathComponent($0, isDirectory: false) }
                        .first { fileManager.fileExists(atPath: $0.path) }
                    guard let url else {
                        missingRequests.append(
                            AppState.OperationalMediaHydrationRequest(
                                propertyID: propertyID,
                                sessionID: sessionID,
                                shotID: shot.shotID,
                                relativePathOverride: primaryRelative
                            )
                        )
                        return nil
                    }
                    let filename = shot.originalFilename.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? url.lastPathComponent
                        : shot.originalFilename
                    return ReportAsset(
                        localIdentifier: url.path,
                        fileURL: url,
                        creationDate: shot.createdAt,
                        pixelWidth: 0,
                        pixelHeight: 0,
                        originalFilename: filename
                    )
                }

            let requests = Array(Set(missingRequests))
            if requests.isEmpty {
                pendingHydrationSignature = nil
            } else {
                let signature = requests
                    .sorted {
                        if $0.sessionID != $1.sessionID {
                            return $0.sessionID.uuidString < $1.sessionID.uuidString
                        }
                        return $0.shotID.uuidString < $1.shotID.uuidString
                    }
                    .map { "\($0.sessionID.uuidString.lowercased())|\($0.shotID.uuidString.lowercased())" }
                    .joined(separator: ",")
                if signature != pendingHydrationSignature, let mediaHydrationHandler {
                    pendingHydrationSignature = signature
                    Task { @MainActor [weak self] in
                        let started = await mediaHydrationHandler(requests)
                        guard let self else { return }
                        if started {
                            if self.propertyID == propertyID, self.sessionID == sessionID {
                                self.reloadAssets()
                            }
                        } else {
                            self.pendingHydrationSignature = nil
                        }
                    }
                }
            }
        }

        // Fallback for older/missing metadata: enumerate originals folder, still avoiding dimension reads.
        if out.isEmpty, !hasMetadataRows, fileManager.fileExists(atPath: originals.path) {
            let urls = (try? fileManager.contentsOfDirectory(
                at: originals,
                includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            )) ?? []
            out = urls.compactMap { url in
                guard let attrs = try? fileManager.attributesOfItem(atPath: url.path) else { return nil }
                let created = (attrs[.creationDate] as? Date) ?? (attrs[.modificationDate] as? Date)
                let localId = url.path
                return ReportAsset(
                    localIdentifier: localId,
                    fileURL: url,
                    creationDate: created,
                    pixelWidth: 0,
                    pixelHeight: 0,
                    originalFilename: url.lastPathComponent
                )
            }
            .sorted { lhs, rhs in
                (lhs.creationDate ?? .distantPast) < (rhs.creationDate ?? .distantPast)
            }
        }

        DispatchQueue.main.async {
            self.assets = out
        }
    }

    func reloadSessionAssets(propertyID: UUID, sessionID: UUID) {
        setSessionContext(propertyID: propertyID, sessionID: sessionID)
    }

    func warmUpAlbumIfAuthorized() {
        guard propertyID == nil, sessionID == nil else { return }
        reloadAssets()
    }

    func savePhotoDataToSession(
        data: Data,
        propertyID: UUID,
        sessionID: UUID,
        shotID: UUID,
        captureDate: Date,
        metadataContext: EmbeddedMetadataContext? = nil,
        preferredFilename: String? = nil,
        completion: @escaping (Bool, String?, String?) -> Void
    ) {
        guard let originalPhotoFileWriter else {
            completion(false, nil, "Storage unavailable")
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let savedPath = try originalPhotoFileWriter.writeOriginal(
                    propertyID: propertyID, sessionID: sessionID, shotID: shotID,
                    captureDate: captureDate, preferredFilename: preferredFilename
                ) {
                    try self.encodeImageData(
                        from: data,
                        outputType: OriginalPhotoFormat.utType,
                        captureTime: EmbeddedCaptureTime(captureDate: captureDate),
                        metadataContext: metadataContext,
                        compressionQuality: OriginalPhotoFormat.quality
                    )
                }
                self.debugLogWrittenImageProperties(at: URL(fileURLWithPath: savedPath))
                DispatchQueue.main.async {
                    self.reloadAssets()
                    completion(true, savedPath, nil)
                }
            } catch {
                DispatchQueue.main.async {
                    let typed = (error as? SavePhotoError) ?? .writeFailed(error)
                    if case let .directoryMissing(path) = typed {
                        self.debugLogSaveStage("save original failed directory missing path=\(path)")
                    }
                    self.debugLogSaveStage("save original failed stage=\(typed.shortReason) error=\(error)")
                    if case .writeFailed = typed {
                        completion(false, nil, "Write \(error.localizedDescription)")
                    } else {
                        completion(false, nil, typed.shortReason)
                    }
                }
            }
        }
    }

    private func encodeImageData(
        from sourceData: Data,
        outputType: UTType,
        captureTime: EmbeddedCaptureTime,
        metadataContext: EmbeddedMetadataContext?,
        compressionQuality: CGFloat
    ) throws -> Data {
        guard let source = CGImageSourceCreateWithData(sourceData as CFData, nil),
              let sourceCGImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw SavePhotoError.missingCGImage
        }
        let sourceProps = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]) ?? [:]
        let sourceOrientationRaw = (sourceProps[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value
        let capturedOrientationRaw = metadataContext?.capturedExifOrientationRaw
        let resolvedOrientationRaw = sourceOrientationRaw ?? capturedOrientationRaw ?? 1
        debugLogSaveStage(
            "orientation capturedRaw=\(capturedOrientationRaw.map(String.init) ?? "nil") sourceRaw=\(sourceOrientationRaw.map(String.init) ?? "nil") resolvedRaw=\(resolvedOrientationRaw)"
        )
        debugLogSaveStage("encode source pixelWidth=\(sourceCGImage.width) pixelHeight=\(sourceCGImage.height)")
        let image = normalizeToUprightPixels(sourceCGImage, orientationRaw: resolvedOrientationRaw)
        debugLogSaveStage("encode upright pixelWidth=\(image.width) pixelHeight=\(image.height)")
        var mergedProps = sourceProps
        mergedProps.removeValue(forKey: kCGImagePropertyGPSDictionary)
        var exif = (mergedProps[kCGImagePropertyExifDictionary] as? [CFString: Any]) ?? [:]
        var tiff = (mergedProps[kCGImagePropertyTIFFDictionary] as? [CFString: Any]) ?? [:]
        exif[kCGImagePropertyExifDateTimeOriginal] = captureTime.localDateTimeString
        exif[kCGImagePropertyExifDateTimeDigitized] = captureTime.localDateTimeString
        exif[kCGImagePropertyExifSubsecTimeOriginal] = captureTime.subsecString
        exif[kCGImagePropertyExifSubsecTimeDigitized] = captureTime.subsecString
        exif[kCGImagePropertyExifOffsetTimeOriginal] = captureTime.tzOffsetString
        exif[kCGImagePropertyExifOffsetTimeDigitized] = captureTime.tzOffsetString
        exif[kCGImagePropertyExifOffsetTime] = captureTime.tzOffsetString
        tiff[kCGImagePropertyTIFFDateTime] = captureTime.localDateTimeString
        if let userComment = scoutStructuredComment(
            captureTime: captureTime,
            metadataContext: metadataContext
        ) {
            exif[kCGImagePropertyExifUserComment] = userComment
        }
        mergedProps[kCGImagePropertyExifDictionary] = exif
        mergedProps[kCGImagePropertyTIFFDictionary] = tiff
        mergedProps[kCGImagePropertyOrientation] = 1
        tiff[kCGImagePropertyTIFFOrientation] = 1
        mergedProps[kCGImagePropertyTIFFDictionary] = tiff
        debugLogSaveStage("orientation writeTag exif/tiff=1")

        if let gps = makeGPSDictionary(
            latitude: metadataContext?.latitude,
            longitude: metadataContext?.longitude,
            altitude: nil,
            accuracyMeters: metadataContext?.accuracyMeters,
            captureTime: captureTime
        ) {
            mergedProps[kCGImagePropertyGPSDictionary] = gps
        }
        let descriptionLines = makeHumanReadableDescriptionLines(
            captureTime: captureTime,
            metadataContext: metadataContext
        )
        let descriptionText = descriptionLines.joined(separator: "\n")
        if !descriptionText.isEmpty {
            tiff[kCGImagePropertyTIFFImageDescription] = descriptionText
            mergedProps[kCGImagePropertyTIFFDictionary] = tiff
            var iptc = (mergedProps[kCGImagePropertyIPTCDictionary] as? [CFString: Any]) ?? [:]
            iptc[kCGImagePropertyIPTCCaptionAbstract] = descriptionText
            let keywords = makeKeywordList(metadataContext: metadataContext)
            if !keywords.isEmpty {
                iptc[kCGImagePropertyIPTCKeywords] = keywords
            }
            mergedProps[kCGImagePropertyIPTCDictionary] = iptc
        }
        mergedProps[kCGImageDestinationLossyCompressionQuality] = compressionQuality

        debugLogMetadataKeys(mergedProps, captureTime: captureTime, metadataContext: metadataContext)

        let destinationData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            destinationData,
            outputType.identifier as CFString,
            1,
            nil
        ) else {
            throw SavePhotoError.imageDestinationCreateFailed
        }

        if let xmpMetadata = buildXMPMetadata(
            from: source,
            captureTime: captureTime,
            metadataContext: metadataContext
        ) {
            CGImageDestinationAddImageAndMetadata(
                destination,
                image,
                xmpMetadata,
                mergedProps as CFDictionary
            )
        } else {
            CGImageDestinationAddImage(destination, image, mergedProps as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else {
            throw SavePhotoError.imageDestinationFinalizeFailed
        }
        return destinationData as Data
    }

    // Fast capture saves the camera JPEG first. Image I/O copies its compressed image data
    // while adding the same Scout EXIF/IPTC/XMP fields used by the normal capture path.
    func annotatedFastOriginalJPEGData(
        from sourceData: Data,
        captureDate: Date,
        metadataContext: EmbeddedMetadataContext
    ) throws -> Data {
        guard let source = CGImageSourceCreateWithData(sourceData as CFData, nil),
              CGImageSourceGetType(source) as String? == UTType.jpeg.identifier else {
            throw SavePhotoError.missingCGImage
        }
        let captureTime = EmbeddedCaptureTime(captureDate: captureDate)
        let xmp = buildXMPMetadata(from: source, captureTime: captureTime, metadataContext: metadataContext)
            ?? CGImageMetadataCreateMutable()
        func set(_ dictionary: CFString, _ key: CFString, _ value: CFTypeRef) {
            _ = CGImageMetadataSetValueMatchingImageProperty(xmp, dictionary, key, value)
        }
        set(kCGImagePropertyExifDictionary, kCGImagePropertyExifDateTimeOriginal, captureTime.localDateTimeString as CFString)
        set(kCGImagePropertyExifDictionary, kCGImagePropertyExifDateTimeDigitized, captureTime.localDateTimeString as CFString)
        set(kCGImagePropertyExifDictionary, kCGImagePropertyExifSubsecTimeOriginal, captureTime.subsecString as CFString)
        set(kCGImagePropertyExifDictionary, kCGImagePropertyExifSubsecTimeDigitized, captureTime.subsecString as CFString)
        set(kCGImagePropertyExifDictionary, kCGImagePropertyExifOffsetTimeOriginal, captureTime.tzOffsetString as CFString)
        set(kCGImagePropertyExifDictionary, kCGImagePropertyExifOffsetTimeDigitized, captureTime.tzOffsetString as CFString)
        if let comment = scoutStructuredComment(captureTime: captureTime, metadataContext: metadataContext) {
            set(kCGImagePropertyExifDictionary, kCGImagePropertyExifUserComment, comment as CFString)
        }
        set(kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFDateTime, captureTime.localDateTimeString as CFString)
        let caption = makeHumanReadableDescriptionLines(
            captureTime: captureTime, metadataContext: metadataContext
        ).joined(separator: "\n")
        if !caption.isEmpty {
            set(kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFImageDescription, caption as CFString)
            set(kCGImagePropertyIPTCDictionary, kCGImagePropertyIPTCCaptionAbstract, caption as CFString)
            let keywords = makeKeywordList(metadataContext: metadataContext)
            if !keywords.isEmpty {
                set(kCGImagePropertyIPTCDictionary, kCGImagePropertyIPTCKeywords, keywords as CFArray)
            }
        }

        var options: [CFString: Any] = [
            kCGImageDestinationMetadata: xmp,
            kCGImageDestinationMergeMetadata: true
        ]
        if let latitude = metadataContext.latitude, let longitude = metadataContext.longitude {
            set(kCGImagePropertyGPSDictionary, kCGImagePropertyGPSLatitude, abs(latitude) as CFNumber)
            set(kCGImagePropertyGPSDictionary, kCGImagePropertyGPSLatitudeRef, (latitude >= 0 ? "N" : "S") as CFString)
            set(kCGImagePropertyGPSDictionary, kCGImagePropertyGPSLongitude, abs(longitude) as CFNumber)
            set(kCGImagePropertyGPSDictionary, kCGImagePropertyGPSLongitudeRef, (longitude >= 0 ? "E" : "W") as CFString)
            if let accuracy = metadataContext.accuracyMeters, accuracy >= 0 {
                set(kCGImagePropertyGPSDictionary, kCGImagePropertyGPSHPositioningError, accuracy as CFNumber)
            }
            set(kCGImagePropertyGPSDictionary, kCGImagePropertyGPSDateStamp, Self.gpsDateFormatter.string(from: captureDate) as CFString)
            set(kCGImagePropertyGPSDictionary, kCGImagePropertyGPSTimeStamp, Self.gpsTimeFormatter.string(from: captureDate) as CFString)
        } else {
            // This strips source EXIF GPS and equivalent XMP GPS tags when permission is absent.
            options[kCGImageMetadataShouldExcludeGPS] = true
        }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output, UTType.jpeg.identifier as CFString, 1, nil
        ) else {
            throw SavePhotoError.imageDestinationCreateFailed
        }
        var copyError: Unmanaged<CFError>?
        guard CGImageDestinationCopyImageSource(destination, source, options as CFDictionary, &copyError) else {
            let error = copyError?.takeRetainedValue()
            throw SavePhotoError.writeFailed(error.map { $0 as Error } ??
                NSError(domain: "ScoutCapture.Metadata", code: 1, userInfo: [NSLocalizedDescriptionKey: "JPEG metadata copy failed."]))
        }
        return output as Data
    }

    private func normalizeToUprightPixels(_ image: CGImage, orientationRaw: UInt32) -> CGImage {
        let orientation = CGImagePropertyOrientation(rawValue: orientationRaw) ?? .up
        let uiOrientation = UIImage.Orientation(from: orientation)
        if uiOrientation == .up {
            return image
        }
        let uiImage = UIImage(cgImage: image, scale: 1.0, orientation: uiOrientation)
        let size = uiImage.size
        guard size.width > 0, size.height > 0 else { return image }
        let width = Int(size.width.rounded(.up))
        let height = Int(size.height.rounded(.up))
        guard width > 0, height > 0,
              let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ) else {
            return image
        }

        context.interpolationQuality = .high
        context.setFillColor(UIColor.black.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)

        UIGraphicsPushContext(context)
        uiImage.draw(in: CGRect(origin: .zero, size: CGSize(width: width, height: height)))
        UIGraphicsPopContext()

        return context.makeImage() ?? image
    }

    private static let exifTimestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter
    }()

    private static let exifSubsecFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "SSS"
        return formatter
    }()

    private static func exifOffsetString(for date: Date) -> String {
        let seconds = TimeZone.current.secondsFromGMT(for: date)
        let sign = seconds >= 0 ? "+" : "-"
        let absolute = abs(seconds)
        let hours = absolute / 3600
        let minutes = (absolute % 3600) / 60
        return String(format: "%@%02d:%02d", sign, hours, minutes)
    }

    private static func iso8601WithOffsetString(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ssXXXXX"
        return formatter.string(from: date)
    }

    private static let humanDescriptionDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "MM-dd-yyyy h:mm:ss a"
        return formatter
    }()

    private func makeGPSDictionary(
        latitude: Double?,
        longitude: Double?,
        altitude: Double?,
        accuracyMeters: Double?,
        captureTime: EmbeddedCaptureTime
    ) -> [CFString: Any]? {
        guard let latitude, let longitude else { return nil }
        var gps: [CFString: Any] = [:]
        gps[kCGImagePropertyGPSLatitude] = abs(latitude)
        gps[kCGImagePropertyGPSLatitudeRef] = latitude >= 0 ? "N" : "S"
        gps[kCGImagePropertyGPSLongitude] = abs(longitude)
        gps[kCGImagePropertyGPSLongitudeRef] = longitude >= 0 ? "E" : "W"
        if let altitude {
            gps[kCGImagePropertyGPSAltitude] = abs(altitude)
            gps[kCGImagePropertyGPSAltitudeRef] = altitude >= 0 ? 0 : 1
        }
        if let accuracyMeters, accuracyMeters >= 0 {
            gps[kCGImagePropertyGPSHPositioningError] = accuracyMeters
        }
        gps[kCGImagePropertyGPSDateStamp] = Self.gpsDateFormatter.string(from: captureTime.captureDate)
        gps[kCGImagePropertyGPSTimeStamp] = Self.gpsTimeFormatter.string(from: captureTime.captureDate)
        return gps
    }

    private static let gpsDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy:MM:dd"
        return formatter
    }()

    private static let gpsTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    private func makeHumanReadableDescriptionLines(
        captureTime: EmbeddedCaptureTime,
        metadataContext: EmbeddedMetadataContext?
    ) -> [String] {
        guard let metadataContext else { return [] }
        var lines: [String] = []
        let propertyName = metadataContext.propertyName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !propertyName.isEmpty {
            lines.append(propertyName)
        }
        let building = metadataContext.building?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let elevation = metadataContext.elevation?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let detailType = metadataContext.detailType?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let angle = metadataContext.angleIndex.map { "Angle \($0)" } ?? ""
        let trade = metadataContext.trade?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let priority = metadataContext.priority?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let line2Parts = [building, elevation, detailType, angle, trade, priority].filter { !$0.isEmpty }
        if !line2Parts.isEmpty {
            lines.append(line2Parts.joined(separator: " | "))
        }
        lines.append(Self.humanDescriptionDateFormatter.string(from: captureTime.captureDate))
        if metadataContext.isFlagged == true {
            let note = metadataContext.detailNote?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !note.isEmpty {
                lines.append(note)
            }
        }
        return lines
    }

    private func makeKeywordList(metadataContext: EmbeddedMetadataContext?) -> [String] {
        guard let metadataContext else { return [] }
        var keywords: [String] = ["SCOUT"]
        let maybeValues: [String?] = [
            metadataContext.propertyName,
            metadataContext.building,
            metadataContext.elevation,
            metadataContext.detailType,
            metadataContext.trade,
            metadataContext.priority
        ]
        for value in maybeValues {
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty {
                keywords.append(trimmed)
            }
        }
        if let angle = metadataContext.angleIndex {
            keywords.append("Angle \(angle)")
        }
        if metadataContext.isGuided == true {
            keywords.append("Guided")
        } else {
            keywords.append("Free")
        }
        if metadataContext.isFlagged == true {
            keywords.append("Flagged")
        }
        let issueStatus = metadataContext.issueStatus?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        if issueStatus.contains("resolved") {
            keywords.append("IssueResolved")
        } else if metadataContext.isFlagged == true {
            keywords.append("IssueActive")
        }
        return Array(NSOrderedSet(array: keywords)) as? [String] ?? keywords
    }

    private func scoutStructuredComment(
        captureTime: EmbeddedCaptureTime,
        metadataContext: EmbeddedMetadataContext?
    ) -> String? {
        guard let metadataContext else { return nil }
        var fields: [String: String] = [:]
        func put(_ key: String, _ value: String?) {
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty {
                fields[key] = trimmed
            }
        }
        put("propertyID", metadataContext.propertyID?.uuidString)
        put("propertyName", metadataContext.propertyName)
        put("propertyAddress", metadataContext.propertyAddress)
        put("sessionID", metadataContext.sessionID?.uuidString)
        put("shotID", metadataContext.shotID?.uuidString)
        put("shotKey", metadataContext.shotKey)
        put("building", metadataContext.building)
        put("elevation", metadataContext.elevation)
        put("detailType", metadataContext.detailType)
        put("angleIndex", metadataContext.angleIndex.map(String.init))
        put("isGuided", metadataContext.isGuided.map { $0 ? "true" : "false" })
        put("isFlagged", metadataContext.isFlagged.map { $0 ? "true" : "false" })
        put("captureMode", metadataContext.captureMode)
        put("lens", metadataContext.lens)
        put("orientation", metadataContext.orientation)
        put("appVersion", metadataContext.appVersion)
        put("osVersion", metadataContext.osVersion)
        put("deviceModel", metadataContext.deviceModel)
        put("schemaVersion", metadataContext.schemaVersion.map(String.init))
        put("issueStatus", metadataContext.issueStatus)
        put("issueNote", metadataContext.detailNote)
        put("trade", metadataContext.trade)
        put("priority", metadataContext.priority)
        put("captureDateLocal", captureTime.localDateTimeString)
        put("captureDateISO8601", captureTime.iso8601WithOffset)
        if let accuracy = metadataContext.accuracyMeters {
            put("gpsAccuracyMeters", String(format: "%.3f", accuracy))
        }
        guard !fields.isEmpty else { return nil }
        let ordered = fields.keys.sorted().map { "\($0)=\(fields[$0] ?? "")" }
        return ordered.joined(separator: ";")
    }

    private func buildXMPMetadata(
        from source: CGImageSource?,
        captureTime: EmbeddedCaptureTime,
        metadataContext: EmbeddedMetadataContext?
    ) -> CGMutableImageMetadata? {
        guard let metadataContext else { return nil }
        let baseMetadata = source.flatMap { CGImageSourceCopyMetadataAtIndex($0, 0, nil) }
        let mutable = baseMetadata.flatMap(CGImageMetadataCreateMutableCopy) ?? CGImageMetadataCreateMutable()
        var registrationError: Unmanaged<CFError>?
        _ = CGImageMetadataRegisterNamespaceForPrefix(
            mutable,
            "https://scoutcapture.app/ns/1.0/" as CFString,
            "scout" as CFString,
            &registrationError
        )
        setXMPTag(mutable, path: "xmp:CreateDate", value: captureTime.iso8601WithOffset)
        setXMPTag(mutable, path: "xmp:ModifyDate", value: captureTime.iso8601WithOffset)
        setXMPTag(mutable, path: "scout:propertyID", value: metadataContext.propertyID?.uuidString)
        setXMPTag(mutable, path: "scout:propertyName", value: metadataContext.propertyName)
        setXMPTag(mutable, path: "scout:propertyAddress", value: metadataContext.propertyAddress)
        setXMPTag(mutable, path: "scout:sessionID", value: metadataContext.sessionID?.uuidString)
        setXMPTag(mutable, path: "scout:shotID", value: metadataContext.shotID?.uuidString)
        setXMPTag(mutable, path: "scout:shotKey", value: metadataContext.shotKey)
        setXMPTag(mutable, path: "scout:building", value: metadataContext.building)
        setXMPTag(mutable, path: "scout:elevation", value: metadataContext.elevation)
        setXMPTag(mutable, path: "scout:detailType", value: metadataContext.detailType)
        setXMPTag(mutable, path: "scout:angleIndex", value: metadataContext.angleIndex.map(String.init))
        setXMPTag(mutable, path: "scout:isGuided", value: metadataContext.isGuided.map { $0 ? "true" : "false" })
        setXMPTag(mutable, path: "scout:isFlagged", value: metadataContext.isFlagged.map { $0 ? "true" : "false" })
        setXMPTag(mutable, path: "scout:captureMode", value: metadataContext.captureMode)
        setXMPTag(mutable, path: "scout:lens", value: metadataContext.lens)
        setXMPTag(mutable, path: "scout:orientation", value: metadataContext.orientation)
        setXMPTag(mutable, path: "scout:appVersion", value: metadataContext.appVersion)
        setXMPTag(mutable, path: "scout:osVersion", value: metadataContext.osVersion)
        setXMPTag(mutable, path: "scout:deviceModel", value: metadataContext.deviceModel)
        setXMPTag(mutable, path: "scout:schemaVersion", value: metadataContext.schemaVersion.map(String.init))
        setXMPTag(mutable, path: "scout:issueStatus", value: metadataContext.issueStatus)
        setXMPTag(mutable, path: "scout:issueNote", value: metadataContext.detailNote)
        setXMPTag(mutable, path: "scout:trade", value: metadataContext.trade)
        setXMPTag(mutable, path: "scout:priority", value: metadataContext.priority)
        if let accuracy = metadataContext.accuracyMeters {
            setXMPTag(mutable, path: "scout:gpsAccuracyMeters", value: String(format: "%.3f", accuracy))
        }
        return mutable
    }

    private func setXMPTag(_ metadata: CGMutableImageMetadata, path: String, value: String?) {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return }
        let components = path.split(separator: ":", maxSplits: 1).map(String.init)
        guard components.count == 2 else { return }
        let prefix = components[0]
        let name = components[1]
        let namespace: String
        switch prefix {
        case "xmp":
            namespace = "http://ns.adobe.com/xap/1.0/"
        case "scout":
            namespace = "https://scoutcapture.app/ns/1.0/"
        default:
            return
        }
        guard let tag = CGImageMetadataTagCreate(
            namespace as CFString,
            prefix as CFString,
            name as CFString,
            .string,
            trimmed as CFString
        ) else {
            return
        }
        CGImageMetadataSetTagWithPath(metadata, nil, path as CFString, tag)
    }

    private func debugLogSaveStage(_ message: String) {
#if DEBUG
        print("[SavePhoto] \(message)")
#endif
    }

    private func debugLogMetadataKeys(
        _ metadata: [CFString: Any],
        captureTime: EmbeddedCaptureTime,
        metadataContext: EmbeddedMetadataContext?
    ) {
#if DEBUG
        let topKeys = metadata.keys.map { $0 as String }.sorted()
        let exifKeys = ((metadata[kCGImagePropertyExifDictionary] as? [CFString: Any]) ?? [:]).keys.map { $0 as String }.sorted()
        let tiffKeys = ((metadata[kCGImagePropertyTIFFDictionary] as? [CFString: Any]) ?? [:]).keys.map { $0 as String }.sorted()
        let gpsKeys = ((metadata[kCGImagePropertyGPSDictionary] as? [CFString: Any]) ?? [:]).keys.map { $0 as String }.sorted()
        let exifDict = (metadata[kCGImagePropertyExifDictionary] as? [CFString: Any]) ?? [:]
        let hasDateTimeOriginal = exifDict[kCGImagePropertyExifDateTimeOriginal] != nil
        let gpsDict = (metadata[kCGImagePropertyGPSDictionary] as? [CFString: Any]) ?? [:]
        let hasGpsAccuracy = gpsDict[kCGImagePropertyGPSHPositioningError] != nil
        print("[SavePhoto] captureDate=\(captureTime.captureDate) localDateTimeString=\(captureTime.localDateTimeString) tzOffset=\(captureTime.tzOffsetString) iso8601WithOffset=\(captureTime.iso8601WithOffset)")
        let accuracyText = metadataContext?.accuracyMeters.map { String(format: "%.3f", $0) } ?? "nil"
        print("[SavePhoto] gps present=\(gpsDict.isEmpty ? "NO" : "YES") accuracyMeters=\(accuracyText)")
        print("[SavePhoto] metadata top-level keys: \(topKeys)")
        print("[SavePhoto] metadata EXIF keys: \(exifKeys)")
        print("[SavePhoto] metadata TIFF keys: \(tiffKeys)")
        print("[SavePhoto] metadata GPS keys: \(gpsKeys)")
        print("[SavePhoto] metadata has DateTimeOriginal=\(hasDateTimeOriginal) has GPSHPositioningError=\(hasGpsAccuracy)")
#endif
    }

    private func fileSizeBytes(at url: URL) -> Int {
        guard let attrs = try? fileManager.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber else {
            return 0
        }
        return size.intValue
    }

    private func debugLogWrittenImageProperties(at url: URL) {
#if DEBUG
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            debugLogSaveStage("written image readback failed path=\(url.path)")
            return
        }
        let pixelWidth = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let pixelHeight = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        let orientation = (props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 0
        debugLogSaveStage("written image props pixelWidth=\(pixelWidth) pixelHeight=\(pixelHeight) orientation=\(orientation)")
#endif
    }

    func deleteAssetsFromAlbum(localIdentifiers: [String], completion: @escaping (Bool) -> Void) {
        deleteFiles(localIdentifiers: localIdentifiers, completion: completion)
    }

    func deleteAssetsFromLibrary(localIdentifiers: [String], completion: @escaping (Bool) -> Void) {
        deleteFiles(localIdentifiers: localIdentifiers, completion: completion)
    }

    private func deleteFiles(localIdentifiers: [String], completion: @escaping (Bool) -> Void) {
        let ids = Array(Set(localIdentifiers))
        guard !ids.isEmpty else {
            completion(true)
            return
        }
        guard let fileDeleter else {
            completion(false)
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let success = fileDeleter.deleteFiles(localIdentifiers: ids)
            DispatchQueue.main.async {
                self.reloadAssets()
                completion(success)
            }
        }
    }

}


 
