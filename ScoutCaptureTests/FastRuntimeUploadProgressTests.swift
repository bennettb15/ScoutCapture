import Foundation
import XCTest
@testable import ScoutCapture

@MainActor
private final class FakeOriginalUploadProgressStore: OriginalUploadProgressStoring {
    var saved: [UUID: OriginalUploadProgressRecord] = [:]

    func progress(for propertyID: UUID) -> OriginalUploadProgressRecord? { saved[propertyID] }
    func propertyIDs() -> [UUID] { Array(saved.keys) }
    func save(_ progress: OriginalUploadProgressRecord) { saved[progress.propertyID] = progress }
    func remove(for propertyID: UUID) { saved.removeValue(forKey: propertyID) }
}

@MainActor
final class FastRuntimeUploadProgressTests: XCTestCase {
    func testUserDefaultsAdapterPreservesExistingProgressKey() throws {
        let suite = "OriginalUploadProgress-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let propertyID = UUID()
        let key = "scoutcapture.fast-original-upload-progress.\(propertyID.uuidString.lowercased())"
        let progress = OriginalUploadProgressRecord(
            organizationID: UUID(), ownerUserID: UUID(), propertyID: propertyID,
            sessionID: UUID(), totalCount: 2, confirmedShotIDs: [UUID()], phase: .uploading
        )
        let data = try JSONEncoder().encode(progress)
        defaults.set(data, forKey: key)

        let store = UserDefaultsOriginalUploadProgressStore(userDefaults: defaults)
        XCTAssertEqual(store.progress(for: propertyID), progress)
        XCTAssertEqual(store.propertyIDs(), [propertyID])
        store.remove(for: propertyID)
        XCTAssertNil(defaults.data(forKey: key))
        store.save(progress)
        XCTAssertEqual(store.progress(for: propertyID), progress)
        XCTAssertNotNil(defaults.data(forKey: key))
    }

    func testAppStateReadsProgressFromInjectedStoreWithoutClient() throws {
        let orgID = UUID()
        let userID = UUID()
        let propertyID = UUID()
        let store = FakeOriginalUploadProgressStore()
        let progress = AppState.FastRuntimeOriginalUploadProgress(
            organizationID: orgID, ownerUserID: userID,
            propertyID: propertyID, sessionID: UUID(), totalCount: 2,
            confirmedShotIDs: [UUID()], phase: .uploading
        )
        store.save(progress)
        let suite = "InjectedOriginalUploadProgress-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults,
            originalUploadProgressStore: store,
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        app._debugSetOfflineReplayEnvironmentForTests(
            activeOrganizationID: orgID, clientConfigured: false,
            authenticatedUserID: userID
        )
        XCTAssertTrue(app.propertyRowOriginalUploadProgressLabel(propertyID: propertyID)?.hasSuffix("1/2") == true)
        XCTAssertFalse(app.hasReportProcessingOnThisDevice())
        var processing = progress
        processing.phase = .processingReports
        store.save(processing)
        XCTAssertTrue(app.hasReportProcessingOnThisDevice())

        func checkoutLabel(owner: UUID) -> String? {
            app._debugReplacePropertyStatusCacheWithoutReconcileForTests([
                AppState.PropertyStatusRecord(
                    propertyID: propertyID, orgID: orgID, status: .occupied,
                    activeSessionID: progress.sessionID, draftSessionID: nil, pendingExportSessionID: nil,
                    lastExportedSessionID: nil, ownerUserID: owner, ownerDeviceID: nil,
                    heartbeatAt: nil, updatedAt: Date(), updatedBy: owner, statusReason: "capture_active", revision: 1
                )
            ])
            return app.propertyCheckoutLabel(
                for: propertyID, showingUploadProgress: app.propertyRowOriginalUploadProgressLabel(propertyID: propertyID) != nil
            )
        }
        XCTAssertNil(checkoutLabel(owner: userID), "Report processing replaces Resume")
        store.save(progress)
        XCTAssertNil(checkoutLabel(owner: userID), "Uploading replaces Resume")
        XCTAssertEqual(checkoutLabel(owner: UUID()), "Checked Out")
        store.remove(for: propertyID)
        XCTAssertEqual(checkoutLabel(owner: userID), "Resume Session")
    }

    func testReportProcessingClearsForItsDeliveredSessionAfterNewerExport() async throws {
        let orgID = UUID()
        let userID = UUID()
        let propertyID = UUID()
        let olderSessionID = UUID()
        let newerSessionID = UUID()
        let store = FakeOriginalUploadProgressStore()
        let suite = "DeliveredOriginalUploadProgress-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(suite)),
            userDefaults: defaults,
            originalUploadProgressStore: store,
            environment: [:],
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        app._debugSetOfflineReplayEnvironmentForTests(
            activeOrganizationID: orgID, clientConfigured: false,
            authenticatedUserID: userID
        )
        app._debugReplacePropertyStatusCacheWithoutReconcileForTests([
            AppState.PropertyStatusRecord(
                propertyID: propertyID, orgID: orgID, status: .exported,
                activeSessionID: nil, draftSessionID: nil, pendingExportSessionID: nil,
                lastExportedSessionID: newerSessionID, ownerUserID: userID,
                ownerDeviceID: nil, heartbeatAt: nil, updatedAt: Date(),
                updatedBy: userID, statusReason: "test_newer_export", revision: 1
            )
        ])
        store.save(AppState.FastRuntimeOriginalUploadProgress(
            organizationID: orgID, ownerUserID: userID,
            propertyID: propertyID, sessionID: olderSessionID,
            totalCount: 2, confirmedShotIDs: [], phase: .processingReports
        ))

        await app.reconcileDeliveredOriginalUploadProgress(propertyIDs: [UUID(), propertyID]) { sessionID, checkedPropertyID, checkedOrgID in
            XCTAssertEqual(sessionID, olderSessionID)
            XCTAssertEqual(checkedPropertyID, propertyID)
            XCTAssertEqual(checkedOrgID, orgID)
            return nil
        }
        XCTAssertEqual(app.propertyRowOriginalUploadProgressLabel(propertyID: propertyID), "Report processing")

        await app.reconcileDeliveredOriginalUploadProgress(propertyIDs: [propertyID]) { _, _, _ in
            throw NSError(domain: "test", code: 1)
        }
        XCTAssertNotNil(store.progress(for: propertyID))

        await app.reconcileDeliveredOriginalUploadProgress(propertyIDs: [propertyID]) { _, _, _ in Date() }
        XCTAssertNil(store.progress(for: propertyID))
        XCTAssertNil(app.propertyRowOriginalUploadProgressLabel(propertyID: propertyID))
    }

    func testSavedProgressKeepsPhotoCountAcrossRelaunch() throws {
        let confirmed = Set((0..<15).map { _ in UUID() })
        let progress = AppState.FastRuntimeOriginalUploadProgress(
            organizationID: UUID(),
            ownerUserID: UUID(),
            propertyID: UUID(),
            sessionID: UUID(),
            totalCount: 70,
            confirmedShotIDs: confirmed,
            phase: .uploading
        )
        let restored = try JSONDecoder().decode(
            AppState.FastRuntimeOriginalUploadProgress.self,
            from: JSONEncoder().encode(progress)
        )
        XCTAssertEqual(restored.confirmedCount, 15)
        XCTAssertEqual(restored.totalCount, 70)
        XCTAssertEqual(restored.confirmedShotIDs, confirmed)
    }

    func testPreparedPhotoManifestSurvivesRelaunch() throws {
        let shotID = UUID()
        let fileURL = URL(fileURLWithPath: "/saved/photos/original.jpg")
        let prepared = AppState.FastRuntimePreparedOriginalUpload(
            shotID: shotID,
            localPath: fileURL.path,
            fileURL: fileURL,
            storagePath: "originals/saved.jpg",
            checksumSHA256: "checksum",
            byteSize: 42,
            contentType: "image/jpeg"
        )
        let progress = AppState.FastRuntimeOriginalUploadProgress(
            organizationID: UUID(),
            ownerUserID: UUID(),
            propertyID: UUID(),
            sessionID: UUID(),
            totalCount: 1,
            confirmedShotIDs: [],
            phase: .uploading,
            preparedUploads: [prepared]
        )
        let restored = try JSONDecoder().decode(
            AppState.FastRuntimeOriginalUploadProgress.self,
            from: JSONEncoder().encode(progress)
        )
        XCTAssertEqual(restored.preparedUploads, [prepared])
    }

    func testBackgroundResultKeyChangesWithPhotoChecksum() {
        let sessionID = UUID()
        let shotID = UUID()
        let endpoint = URL(string: "https://example.supabase.co/storage/v1/object/bucket/photo.jpg")!
        let fileURL = URL(fileURLWithPath: "/photo.jpg")
        let oldPhoto = FastRuntimeBackgroundOriginalUploader.Upload(
            sessionID: sessionID,
            shotID: shotID,
            checksumSHA256: "old",
            endpoint: endpoint,
            fileURL: fileURL,
            contentType: "image/jpeg",
            accessToken: "token",
            anonKey: "anon"
        )
        let changedPhoto = FastRuntimeBackgroundOriginalUploader.Upload(
            sessionID: sessionID,
            shotID: shotID,
            checksumSHA256: "new",
            endpoint: endpoint,
            fileURL: fileURL,
            contentType: "image/jpeg",
            accessToken: "token",
            anonKey: "anon"
        )
        XCTAssertNotEqual(oldPhoto.key, changedPhoto.key)
    }
}
