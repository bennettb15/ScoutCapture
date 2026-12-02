import XCTest
@testable import ScoutCapture

final class SessionFileLocatorTests: XCTestCase {
    func testSessionPathsResolveAnExistingOriginalAndRejectMissingMedia() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SessionFileLocator-(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let locator = LocalSessionFileLocator(store: LocalStore(testStorageRootURL: root))
        let propertyID = UUID(), sessionID = UUID()
        let sessionURL = locator.sessionFolderURL(propertyID: propertyID, sessionID: sessionID)
        XCTAssertEqual(locator.sessionJSONURL(propertyID: propertyID, sessionID: sessionID),
                       sessionURL.appendingPathComponent("session.json"))
        let originalsURL = locator.originalsFolderURL(propertyID: propertyID, sessionID: sessionID)
        let originalURL = originalsURL.appendingPathComponent("photo.jpg")
        try FileManager.default.createDirectory(at: originalsURL, withIntermediateDirectories: true)
        try Data("photo".utf8).write(to: originalURL)
        XCTAssertEqual(locator.resolveSessionRelativeFileURL(
            propertyID: propertyID, sessionID: sessionID, relativePath: "Originals/photo.jpg"
        ), originalURL)
        XCTAssertNil(locator.resolveSessionRelativeFileURL(
            propertyID: propertyID, sessionID: sessionID, relativePath: "Originals/missing.jpg"
        ))
    }
}
