import XCTest
@testable import ScoutCapture

final class DraftReconciliationTests: XCTestCase {
    func testTerminalProofMatchesOnlyTheSameVisitAndAccount() throws {
        let pid = UUID(), sid = UUID(), org = UUID(), actor = UUID()
        let summary = FastRuntimeSavedDraftSummary(
            propertyID: pid, sessionID: sid, orgID: org, sessionType: .fullDocumentation,
            ownerUserID: actor, ownerEmail: nil, ownerDeviceID: nil,
            createdAt: Date(), updatedAt: Date(), photoCount: 1,
            lastLocationMode: nil, lastMetadataContext: nil, draftRootPath: "", metadataPath: "")
        for outcome in ["discarded", "exported"] {
            let data = try JSONSerialization.data(withJSONObject: [
                "property_id": pid.uuidString, "session_id": sid.uuidString, "outcome": outcome])
            let row = try JSONDecoder().decode(TerminalDraft.self, from: data)
            XCTAssertTrue(row.matches(summary, orgID: org, userID: actor))
            XCTAssertFalse(row.matches(summary, orgID: UUID(), userID: actor))
            XCTAssertFalse(row.matches(summary, orgID: org, userID: UUID()))
        }
        XCTAssertFalse(TerminalDraft(propertyID: pid, sessionID: UUID(), outcome: .discarded)
            .matches(summary, orgID: org, userID: actor))
        XCTAssertFalse(TerminalDraft(propertyID: UUID(), sessionID: sid, outcome: .exported)
            .matches(summary, orgID: org, userID: actor))
    }

    func testRetireOnlyTheMatchingFolderAndPreserveDeviceOnlyWork() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let pid = UUID(), old = UUID(), newer = UUID()
        let property = root.appendingPathComponent("Drafts").appendingPathComponent(pid.uuidString)
        for id in [old, newer] {
            let path = property.appendingPathComponent(id.uuidString)
            try fm.createDirectory(at: path, withIntermediateDirectories: true)
            try Data([1, 2]).write(to: path.appendingPathComponent("photo"))
        }
        try RetiredDraftFiles.retire(root: root, identity: .init(propertyID: pid, sessionID: old), verified: true)
        XCTAssertFalse(fm.fileExists(atPath: property.appendingPathComponent(old.uuidString).path))
        XCTAssertTrue(fm.fileExists(atPath: property.appendingPathComponent(newer.uuidString).path))
        try RetiredDraftFiles.retire(root: root, identity: .init(propertyID: pid, sessionID: newer), verified: false)
        let preserved = root.appendingPathComponent("UnverifiedOriginals")
            .appendingPathComponent(pid.uuidString).appendingPathComponent(newer.uuidString)
        XCTAssertEqual(try Data(contentsOf: preserved.appendingPathComponent("photo")), Data([1, 2]))
    }
}
