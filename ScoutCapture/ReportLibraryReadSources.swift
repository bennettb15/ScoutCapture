import Foundation

/// Local session, metadata, and path inputs used to build the camera gallery.
struct ReportLibraryReadSources {
    let sessions: any SessionCatalogReading
    let metadata: any SessionMetadataReading
    let files: any SessionFileLocating
}
