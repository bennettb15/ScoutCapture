import XCTest
@testable import ScoutCapture

final class PropertyRefreshAuthorityTests: XCTestCase {
    private let userID = UUID()
    private let orgID = UUID()

    private func property(id: UUID = UUID(), orgID: UUID) -> Property {
        Property(id: id, orgId: orgID, name: "Test")
    }

    private func begin(_ manager: PropertyRefreshAuthorityManager,
                       priority: PropertyRefreshPriority = .background,
                       source: String = "test",
                       orgID: UUID? = nil) -> PropertyRefreshAuthority {
        manager.begin(orgID: orgID ?? self.orgID, priority: priority, source: source,
                      userID: userID, contextGeneration: 1)
    }

    private func shouldApply(_ manager: PropertyRefreshAuthorityManager,
                             _ authority: PropertyRefreshAuthority,
                             properties: [Property],
                             fingerprint: String,
                             currentUserID: UUID? = nil) -> Bool {
        manager.shouldApply(
            properties: properties, fingerprint: fingerprint, authority: authority,
            replacingOrganizationID: nil, currentUserID: currentUserID ?? userID,
            currentContextGeneration: 1
        )
    }

    func testStaleAuthContextCannotApplyRefresh() {
        let manager = PropertyRefreshAuthorityManager()
        let authority = begin(manager)
        XCTAssertFalse(shouldApply(manager, authority, properties: [property(orgID: orgID)],
                                   fingerprint: "one", currentUserID: UUID()))
        XCTAssertFalse(manager.shouldApply(
            properties: [property(orgID: orgID)], fingerprint: "one", authority: authority,
            replacingOrganizationID: nil, currentUserID: userID,
            currentContextGeneration: 2
        ))
    }

    func testDuplicatePropertyIDsCannotApplyRefresh() {
        let manager = PropertyRefreshAuthorityManager()
        let authority = begin(manager)
        let duplicate = property(orgID: orgID)
        XCTAssertFalse(shouldApply(manager, authority, properties: [duplicate, duplicate],
                                   fingerprint: "duplicate"))
    }

    func testLaterEqualPriorityRefreshRejectsEarlierResult() {
        let manager = PropertyRefreshAuthorityManager()
        let earlier = begin(manager)
        let later = begin(manager)
        XCTAssertFalse(shouldApply(manager, earlier, properties: [property(orgID: orgID)],
                                   fingerprint: "earlier"))
        XCTAssertTrue(shouldApply(manager, later, properties: [property(orgID: orgID)],
                                  fingerprint: "later"))
    }

    func testHigherPriorityResultCanApplyAfterLaterLowerPriorityStarted() {
        let manager = PropertyRefreshAuthorityManager()
        let foreground = begin(manager, priority: .foreground)
        _ = begin(manager, priority: .background)
        XCTAssertTrue(shouldApply(manager, foreground, properties: [property(orgID: orgID)],
                                  fingerprint: "foreground"))
    }

    func testLowerPriorityCannotReplaceDifferentAppliedResult() {
        let manager = PropertyRefreshAuthorityManager()
        let foreground = begin(manager, priority: .foreground)
        XCTAssertTrue(shouldApply(manager, foreground, properties: [property(orgID: orgID)],
                                  fingerprint: "foreground"))
        let fallback = begin(manager, priority: .fallback, source: "background_fast_local")
        XCTAssertFalse(shouldApply(manager, fallback, properties: [], fingerprint: "fallback"))
    }

    func testSameFingerprintWithDifferentCountCannotApply() {
        let manager = PropertyRefreshAuthorityManager()
        let first = begin(manager)
        XCTAssertTrue(shouldApply(manager, first, properties: [property(orgID: orgID)],
                                  fingerprint: "same"))
        let second = begin(manager)
        XCTAssertFalse(shouldApply(manager, second, properties: [], fingerprint: "same"))
    }

    func testResetClearsAppliedStateAndTokenSequence() {
        let manager = PropertyRefreshAuthorityManager()
        let first = begin(manager, priority: .foreground)
        XCTAssertTrue(shouldApply(manager, first, properties: [property(orgID: orgID)],
                                  fingerprint: "before"))
        manager.reset()
        let after = begin(manager, priority: .fallback)
        XCTAssertEqual(after.token, 1)
        XCTAssertTrue(shouldApply(manager, after, properties: [], fingerprint: "after"))
    }
}
