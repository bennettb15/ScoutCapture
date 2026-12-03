import Foundation

/// Local session, metadata, and path inputs used to build the camera gallery.
struct ReportLibraryReadSources {
    let sessions: any SessionCatalogReading
    let metadata: any SessionMetadataReading
    let files: any SessionFileLocating
    let mediaFiles: any ReportLibraryMediaFileReading

    init(
        sessions: any SessionCatalogReading,
        metadata: any SessionMetadataReading,
        files: any SessionFileLocating,
        mediaFiles: any ReportLibraryMediaFileReading = LocalReportLibraryMediaFileReader()
    ) {
        self.sessions = sessions
        self.metadata = metadata
        self.files = files
        self.mediaFiles = mediaFiles
    }
}
