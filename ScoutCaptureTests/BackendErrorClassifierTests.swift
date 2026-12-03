import XCTest
import Supabase
@testable import ScoutCapture

final class BackendErrorClassifierTests: XCTestCase {
    private let classifier = SupabaseBackendErrorClassifier()

    func testMissingStorageObjectRequiresConfirmedNotFound() {
        XCTAssertTrue(classifier.isMissingStorageObject(StorageError(statusCode: "404", message: "Missing")))
        XCTAssertTrue(classifier.isMissingStorageObject(StorageError(statusCode: "400", message: "Object not found")))
        XCTAssertFalse(classifier.isMissingStorageObject(StorageError(statusCode: "400", message: "Invalid path")))
        XCTAssertFalse(classifier.isMissingStorageObject(NSError(domain: "network", code: -1)))
    }

    func testDuplicateKeyRequiresPostgrestCode() {
        XCTAssertTrue(classifier.isDuplicateKey(PostgrestError(code: "23505", message: "duplicate")))
        XCTAssertFalse(classifier.isDuplicateKey(PostgrestError(code: "42501", message: "denied")))
        XCTAssertFalse(classifier.isDuplicateKey(StorageError(statusCode: "409", message: "duplicate")))
    }

    func testMigrationCategoriesPreserveBackendErrorRules() {
        let url = URL(string: "https://example.supabase.co")!
        let rateLimit = HTTPURLResponse(url: url, statusCode: 429, httpVersion: nil, headerFields: nil)!
        XCTAssertEqual(
            classifier.legacyMigrationCategory(for: HTTPError(data: Data(), response: rateLimit)),
            "transient_transport_failure"
        )
        XCTAssertEqual(
            classifier.legacyMigrationCategory(for: PostgrestError(code: "42501", message: "denied")),
            "permission_denied"
        )
        XCTAssertEqual(
            classifier.legacyMigrationCategory(for: PostgrestError(code: "23505", message: "duplicate")),
            "request_rejected"
        )
        XCTAssertEqual(
            classifier.legacyMigrationCategory(for: StorageError(statusCode: "503", message: "unavailable")),
            "transient_transport_failure"
        )
        XCTAssertNil(classifier.legacyMigrationCategory(for: NSError(domain: "other", code: 1)))
    }
}
