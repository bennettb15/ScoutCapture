import XCTest
@testable import ScoutCapture

@MainActor
final class FastLanePreviousGalleryReaderTests: XCTestCase {
    private func fixture() throws -> (URL, LocalStore, ActiveCaptureContext) {
        let root = URL(fileURLWithPath: "/Volumes/Samsung 4TB/Codex/tmp/ScoutCapture", isDirectory: true)
            .appendingPathComponent("PreviousGalleryReader-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = LocalStore(testStorageRootURL: root)
        let orgID = UUID()
        _ = try store.createOrganization(Organization(id: orgID, name: "Gallery Test"))
        let property = try store.createProperty(Property(
            orgId: orgID, folderId: "gallery-test", name: "Gallery Test", address: "100 Test Way"
        ))
        let context = ActiveCaptureContext(
            sessionID: UUID(), propertyID: property.id, orgID: orgID,
            sessionType: .fullDocumentation, ownerUserID: UUID(), ownerEmail: nil,
            ownerDeviceID: "test-device", createdAt: Date(), status: .draft, statusReason: nil
        )
        return (root, store, context)
    }

    private func shot(
        id: UUID = UUID(),
        context: ActiveCaptureContext,
        session: Session,
        date: Date,
        filename: String,
        angle: Int = 1,
        guided: Bool = false,
        issueID: UUID? = nil,
        issueStatus: String? = nil
    ) -> ShotMetadata {
        ShotMetadata(
            shotID: id, propertyID: context.propertyID, sessionID: session.id,
            createdAt: date, updatedAt: date,
            building: "B1", elevation: "North", detailType: "Overview", angleIndex: angle,
            shotKey: "b1|north|overview|\(angle)", isGuided: guided,
            isFlagged: issueID != nil, issueID: issueID, issueStatus: issueStatus,
            noteText: nil, noteCategory: nil, originalFilename: filename,
            originalRelativePath: "Originals/\(filename)", originalByteSize: nil,
            stampedFilename: nil, stampedRelativePath: nil,
            captureMode: nil, lens: nil, exifOrientation: nil,
            latitude: nil, longitude: nil, accuracyMeters: nil,
            imageWidth: nil, imageHeight: nil
        )
    }

    func testSelectsLastExportedCompletedSessionWithoutShowingOlderFallback() throws {
        let (root, store, context) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let reader = LocalFastLanePreviousGalleryReader(localStore: store)
        let older = Session(propertyID: context.propertyID, startedAt: Date(timeIntervalSinceReferenceDate: 10), status: .completed)
        let newer = Session(propertyID: context.propertyID, startedAt: Date(timeIntervalSinceReferenceDate: 20), status: .completed)
        let current = Session(id: context.sessionID, propertyID: context.propertyID, startedAt: Date(timeIntervalSinceReferenceDate: 30), status: .draft)
        XCTAssertEqual(reader.selectSession(context: context, sessions: [older, newer, current], lastExportedSessionID: nil)?.id, newer.id)
        XCTAssertEqual(reader.selectSession(context: context, sessions: [older, newer, current], lastExportedSessionID: older.id)?.id, older.id)
        XCTAssertNil(reader.selectSession(context: context, sessions: [older], lastExportedSessionID: newer.id))
    }

    func testLoadsRelevantPhotosAndRequestsOnlyMissingOriginals() throws {
        let (root, store, context) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let session = try store.upsertSession(Session(
            propertyID: context.propertyID, startedAt: Date(timeIntervalSinceReferenceDate: 10), status: .completed
        ))
        try store.ensureSessionMetadata(for: session)
        let folder = store.sessionFolderURL(propertyID: context.propertyID, sessionID: session.id)
        let originals = folder.appendingPathComponent("Originals", isDirectory: true)
        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        let guidedID = UUID()
        let guidedFilename = "\(guidedID.uuidString).jpg"
        try Data([1, 2, 3]).write(to: originals.appendingPathComponent(guidedFilename))
        let guided = shot(id: guidedID, context: context, session: session, date: Date(timeIntervalSinceReferenceDate: 11), filename: guidedFilename, guided: true)
        let missingID = UUID()
        let activeIssue = shot(id: missingID, context: context, session: session, date: Date(timeIntervalSinceReferenceDate: 12), filename: "\(missingID.uuidString).jpg", issueID: UUID(), issueStatus: "active")
        let unrelatedGuided = shot(context: context, session: session, date: Date(timeIntervalSinceReferenceDate: 13), filename: "other.jpg", angle: 2, guided: true)
        let resolvedIssue = shot(context: context, session: session, date: Date(timeIntervalSinceReferenceDate: 14), filename: "resolved.jpg", issueID: UUID(), issueStatus: "resolved")
        var metadata = try store.loadSessionMetadata(propertyID: context.propertyID, sessionID: session.id)
        metadata.shots = [unrelatedGuided, resolvedIssue, activeIssue, guided]
        try store.saveSessionMetadataAtomically(propertyID: context.propertyID, sessionID: session.id, metadata: metadata)

        let result = LocalFastLanePreviousGalleryReader(localStore: store).load(
            context: context, session: session, observations: [], activeGuidedShotIDs: [guided.shotID]
        )
        XCTAssertEqual(result.sessionID, session.id)
        XCTAssertEqual(result.items.map { $0.shot.shotID }, [guided.shotID, activeIssue.shotID])
        XCTAssertEqual(result.items.first?.asset.fileURL.lastPathComponent, guidedFilename)
        XCTAssertEqual(result.hydrationRequests.count, 1)
        XCTAssertEqual(result.hydrationRequests.first?.shotID, activeIssue.shotID)
        XCTAssertEqual(result.hydrationRequests.first?.relativePath, "Originals/\(missingID.uuidString).jpg")
    }

    func testFollowUpPreviousGalleryKeepsNewGuidedAnglesWithoutCurrentCaptureIDs() throws {
        let (root, store, base) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let context = ActiveCaptureContext(
            sessionID: base.sessionID, propertyID: base.propertyID, orgID: base.orgID,
            sessionType: .fullDocumentation, fullDocumentationMode: .followUp,
            ownerUserID: base.ownerUserID, ownerEmail: nil,
            ownerDeviceID: "test-device", createdAt: Date(), status: .draft, statusReason: nil
        )
        let session = try store.upsertSession(Session(
            propertyID: context.propertyID,
            sessionType: .fullDocumentation,
            fullDocumentationMode: .followUp,
            status: .completed,
            isSealed: true
        ))
        try store.ensureSessionMetadata(for: session)
        let firstID = UUID()
        let secondID = UUID()
        let first = shot(
            id: firstID, context: context, session: session, date: Date(timeIntervalSinceReferenceDate: 10),
            filename: "\(firstID.uuidString).jpg", guided: true
        )
        let second = shot(
            id: secondID, context: context, session: session, date: Date(timeIntervalSinceReferenceDate: 20),
            filename: "\(secondID.uuidString).jpg", angle: 2, guided: true
        )
        var metadata = try store.loadSessionMetadata(propertyID: context.propertyID, sessionID: session.id)
        metadata.shots = [first, second]
        try store.saveSessionMetadataAtomically(
            propertyID: context.propertyID, sessionID: session.id, metadata: metadata
        )

        let result = LocalFastLanePreviousGalleryReader(localStore: store).load(
            context: context, session: session, observations: [], activeGuidedShotIDs: []
        )
        XCTAssertEqual(result.items.map { $0.shot.shotID }, [firstID, secondID])
        XCTAssertEqual(Set(result.hydrationRequests.map(\.shotID)), [firstID, secondID])
    }

    func testPreviousGalleryOmitsSameSessionRejectedRetakeButKeepsEarlierSessionHistory() throws {
        let (root, store, base) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let context = ActiveCaptureContext(
            sessionID: base.sessionID, propertyID: base.propertyID, orgID: base.orgID,
            sessionType: .fullDocumentation, fullDocumentationMode: .followUp,
            ownerUserID: base.ownerUserID, ownerEmail: nil,
            ownerDeviceID: "test-device", createdAt: Date(), status: .draft, statusReason: nil
        )
        let session = try store.upsertSession(Session(
            propertyID: context.propertyID, sessionType: .fullDocumentation,
            fullDocumentationMode: .followUp, status: .completed, isSealed: true
        ))
        try store.ensureSessionMetadata(for: session)
        let discardedID = UUID()
        let keptID = UUID()
        let historicalID = UUID()
        var discarded = shot(id: discardedID, context: context, session: session,
            date: Date(timeIntervalSinceReferenceDate: 10), filename: "discarded.jpg", guided: true)
        discarded.lifecycleState = .superseded
        discarded.hiddenFromGallery = false
        discarded.supersededByShotID = keptID
        let kept = shot(id: keptID, context: context, session: session,
            date: Date(timeIntervalSinceReferenceDate: 20), filename: "kept.jpg", guided: true)
        var historical = shot(id: historicalID, context: context, session: session,
            date: Date(timeIntervalSinceReferenceDate: 30), filename: "historical.jpg",
            angle: 2, guided: true)
        historical.supersededByShotID = UUID() // replacement belongs to a later session
        var metadata = try store.loadSessionMetadata(propertyID: context.propertyID, sessionID: session.id)
        metadata.shots = [discarded, kept, historical]
        try store.saveSessionMetadataAtomically(
            propertyID: context.propertyID, sessionID: session.id, metadata: metadata
        )

        let result = LocalFastLanePreviousGalleryReader(localStore: store).load(
            context: context, session: session, observations: [], activeGuidedShotIDs: []
        )
        XCTAssertEqual(result.items.map { $0.shot.shotID }, [keptID, historicalID])
    }
}
