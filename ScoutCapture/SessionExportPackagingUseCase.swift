import Foundation

struct SessionExportPackagingUseCase {
    let formatter: any SessionExportZipFilenameFormatting
    let packager: any SessionExportZipPackaging

    func package(
        exportRoot: URL,
        expectedPaths: Set<String>,
        propertyName: String,
        propertyID: UUID?,
        sessionID: UUID?
    ) throws -> SessionExportZipPackage {
        let filename = formatter.filename(
            propertyName: propertyName,
            propertyID: propertyID,
            sessionID: sessionID,
            style: .cameraAndGallery
        )
        return try packager.package(
            exportRoot: exportRoot,
            filename: filename,
            expectedPaths: expectedPaths
        )
    }

    func packageGallery(
        exportRoot: URL,
        propertyName: String,
        propertyID: UUID?,
        sessionID: UUID?
    ) throws -> URL {
        let filename = formatter.filename(
            propertyName: propertyName,
            propertyID: propertyID,
            sessionID: sessionID,
            style: .cameraAndGallery
        )
        return try packager.packageGallery(exportRoot: exportRoot, filename: filename)
    }
}
