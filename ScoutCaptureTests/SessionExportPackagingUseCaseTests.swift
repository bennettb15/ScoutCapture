import XCTest
@testable import ScoutCapture

final class SessionExportPackagingUseCaseTests: XCTestCase {
    func testPassesFormattedCameraFilenameAndExpectedPathsToPackager() throws {
        let formatter = PackagingFormatter()
        let packager = PackagingRecorder()
        let propertyID = UUID()
        let sessionID = UUID()
        let root = URL(fileURLWithPath: "/export")

        let result = try SessionExportPackagingUseCase(
            formatter: formatter, packager: packager
        ).package(
            exportRoot: root,
            expectedPaths: ["session.json", "validation.txt"],
            propertyName: "Test", propertyID: propertyID, sessionID: sessionID
        )

        XCTAssertEqual(formatter.propertyName, "Test")
        XCTAssertEqual(formatter.propertyID, propertyID)
        XCTAssertEqual(formatter.sessionID, sessionID)
        if case .some(.cameraAndGallery) = formatter.style {
            // Camera exports keep their existing filename style.
        } else {
            XCTFail("Expected camera and gallery ZIP filename style")
        }
        XCTAssertEqual(packager.root, root)
        XCTAssertEqual(packager.filename, "camera.zip")
        XCTAssertEqual(packager.expectedPaths, ["session.json", "validation.txt"])
        XCTAssertEqual(result.file.finalURL.lastPathComponent, "camera.zip")

        let galleryURL = try SessionExportPackagingUseCase(
            formatter: formatter, packager: packager
        ).packageGallery(
            exportRoot: root, propertyName: "Test",
            propertyID: propertyID, sessionID: sessionID
        )
        XCTAssertEqual(packager.galleryRoot, root)
        XCTAssertEqual(packager.galleryFilename, "camera.zip")
        XCTAssertEqual(galleryURL.lastPathComponent, "camera.zip")
    }
}

private final class PackagingFormatter: SessionExportZipFilenameFormatting {
    var propertyName: String?
    var propertyID: UUID?
    var sessionID: UUID?
    var style: SessionExportZipFilenameStyle?

    func filename(
        propertyName: String, propertyID: UUID?, sessionID: UUID?,
        style: SessionExportZipFilenameStyle
    ) -> String {
        self.propertyName = propertyName
        self.propertyID = propertyID
        self.sessionID = sessionID
        self.style = style
        return "camera.zip"
    }
}

private final class PackagingRecorder: SessionExportZipPackaging {
    var root: URL?
    var filename: String?
    var expectedPaths: Set<String>?
    var galleryRoot: URL?
    var galleryFilename: String?

    func package(
        exportRoot: URL, filename: String, expectedPaths: Set<String>
    ) throws -> SessionExportZipPackage {
        root = exportRoot
        self.filename = filename
        self.expectedPaths = expectedPaths
        let file = SessionExportZipFileWriteReceipt(
            temporaryURL: exportRoot.appendingPathComponent(filename),
            finalURL: exportRoot.appendingPathComponent(filename),
            temporarySize: 1, finalSize: 1
        )
        return SessionExportZipPackage(file: file, entryPaths: [], actualPaths: expectedPaths)
    }

    func packageGallery(exportRoot: URL, filename: String) throws -> URL {
        galleryRoot = exportRoot
        galleryFilename = filename
        return exportRoot.appendingPathComponent(filename)
    }
}
