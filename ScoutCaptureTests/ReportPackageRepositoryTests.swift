import XCTest
@testable import ScoutCapture

@MainActor
private final class FakeReportPackageRepository: ReportPackageRepository {
    func packageCount(sessionID: UUID) async throws -> Int { 2 }
    func packageFileCount(sessionID: UUID) async throws -> Int { 3 }
    func handoff(_ request: ReportHandoffRequest) async throws -> ReportHandoffResponse {
        let data = Data("{\"ok\":true,\"session_id\":\"\(request.sessionID)\",\"dispatch_expected\":true}".utf8)
        return try JSONDecoder().decode(ReportHandoffResponse.self, from: data)
    }
}

@MainActor
final class ReportPackageRepositoryTests: XCTestCase {
    func testReplacementPreservesReportHandoffContract() async throws {
        let repository: any ReportPackageRepository = FakeReportPackageRepository()
        let sessionID = UUID()
        let packageCount = try await repository.packageCount(sessionID: sessionID)
        let fileCount = try await repository.packageFileCount(sessionID: sessionID)
        XCTAssertEqual(packageCount, 2)
        XCTAssertEqual(fileCount, 3)

        let request = ReportHandoffRequest(
            orgID: UUID().uuidString.lowercased(), propertyID: UUID().uuidString.lowercased(),
            sessionID: sessionID.uuidString.lowercased(), sessionType: "full_documentation",
            reportMode: "all", fullDocumentationMode: "complete_capture")
        let payload = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: String])
        XCTAssertEqual(payload["sessionID"], sessionID.uuidString.lowercased())
        XCTAssertEqual(payload["reportMode"], "all")

        let response = try await repository.handoff(request)
        XCTAssertEqual(response.ok, true)
        XCTAssertEqual(response.sessionID, sessionID)
        XCTAssertEqual(response.dispatchExpected, true)
    }
}
