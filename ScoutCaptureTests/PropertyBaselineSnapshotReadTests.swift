import Foundation
import Supabase
import XCTest
@testable import ScoutCapture

private final class BaselineReadURLProtocol: URLProtocol {
    static var reply: ((URLRequest) -> Data)?
    static var requests: [URL] = []
    private static let lock = NSLock()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        Self.lock.lock()
        Self.requests.append(url)
        let data = Self.reply?(request) ?? Data("[]".utf8)
        Self.lock.unlock()
        let response = HTTPURLResponse(
            url: url, statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    static func reset(reply: @escaping (URLRequest) -> Data) {
        lock.lock()
        requests = []
        self.reply = reply
        lock.unlock()
    }
}

@MainActor
final class PropertyBaselineSnapshotReadTests: XCTestCase {
    private let propertyID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    private let organizationID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    private let baselineID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!

    private func repository() -> SupabasePropertySupportReadRepository {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [BaselineReadURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let client = SupabaseClient(
            supabaseURL: URL(string: "https://baseline-read.test")!,
            supabaseKey: "test-key",
            options: SupabaseClientOptions(global: .init(session: session))
        )
        return SupabasePropertySupportReadRepository(client: client)
    }

    func testExistingBaselinePointerNeedsNoSnapshotLookup() async throws {
        BaselineReadURLProtocol.reset { [baselineID] _ in
            Data("[{\"baseline_session_id\":\"\(baselineID.uuidString)\"}]".utf8)
        }
        let result = try await repository().baselineSessionID(
            propertyID: propertyID, organizationID: organizationID
        )
        XCTAssertEqual(result, baselineID)
        XCTAssertEqual(BaselineReadURLProtocol.requests.count, 1)
        XCTAssertTrue(BaselineReadURLProtocol.requests[0].path.hasSuffix("/properties"))
    }

    func testCompletedFullSnapshotUnlocksWhenPointerIsMissing() async throws {
        BaselineReadURLProtocol.reset { [baselineID] request in
            guard request.url?.path.hasSuffix("/session_snapshots") == true else {
                return Data("[{\"baseline_session_id\":null}]".utf8)
            }
            return Data("[{\"session_id\":\"\(baselineID.uuidString)\"}]".utf8)
        }
        let result = try await repository().baselineSessionID(
            propertyID: propertyID, organizationID: organizationID
        )
        XCTAssertEqual(result, baselineID)
        XCTAssertEqual(BaselineReadURLProtocol.requests.count, 2)
        let query = try XCTUnwrap(URLComponents(
            url: BaselineReadURLProtocol.requests[1], resolvingAgainstBaseURL: false
        )?.queryItems)
        func value(_ name: String) -> String? { query.first { $0.name == name }?.value }
        XCTAssertEqual(value("snapshot_kind"), "eq.completed")
        XCTAssertEqual(value("session_status"), "eq.completed")
        XCTAssertEqual(value("is_sealed"), "eq.true")
        XCTAssertEqual(value("manifest->>sessionType"), "eq.full_documentation")
        XCTAssertEqual(value("superseded_at"), "is.NULL")
        XCTAssertEqual(value("property_id"), "eq.\(propertyID.uuidString.lowercased())")
        XCTAssertEqual(value("org_id"), "eq.\(organizationID.uuidString.lowercased())")
    }

    func testNoCompletedFullSnapshotDoesNotUnlock() async throws {
        BaselineReadURLProtocol.reset { request in
            request.url?.path.hasSuffix("/properties") == true
                ? Data("[{\"baseline_session_id\":null}]".utf8)
                : Data("[]".utf8)
        }
        let result = try await repository().baselineSessionID(
            propertyID: propertyID, organizationID: organizationID
        )
        XCTAssertNil(result)
        XCTAssertEqual(BaselineReadURLProtocol.requests.count, 3)
        let finalQuery = URLComponents(
            url: BaselineReadURLProtocol.requests[2], resolvingAgainstBaseURL: false
        )?.queryItems
        XCTAssertEqual(finalQuery?.first { $0.name == "manifest->>session_type" }?.value,
                       "eq.full_documentation")
    }
}
