import SwiftUI
import UIKit
import Vision
import XCTest
@testable import ScoutCapture

private final class SessionHubPresentationTestBundle: Bundle {
    override func object(forInfoDictionaryKey key: String) -> Any? { nil }
}

@MainActor
private final class EmptyThenPropertyScreenRepository: PropertyListRepository {
    let property: PropertyListRecord
    private(set) var fetchCount = 0
    private var confirmation: CheckedContinuation<Void, Never>?
    private(set) var confirmationRequested = false

    init(property: PropertyListRecord) {
        self.property = property
    }

    func fetchProperties(organizationID: UUID) async throws -> [PropertyListRecord] {
        fetchCount += 1
        if fetchCount == 1 { return [] }
        if fetchCount == 2 {
            confirmationRequested = true
            await withCheckedContinuation { confirmation = $0 }
        }
        return [property]
    }

    func countVisibleProperties(organizationID: UUID) async throws -> Int { 0 }

    func releaseConfirmation() {
        confirmation?.resume()
        confirmation = nil
    }
}

@MainActor
final class SessionHubInitialEmptyPresentationTests: XCTestCase {
    func testSessionViewShowsLoadingThenPropertyAfterTransientVerifiedEmpty() async throws {
        try await withRefreshingSessionView { _, _, window, finishRefresh in
            // Capture the pending frame before releasing the request. Vision OCR can
            // block the main actor longer than the remote fetch timeout on CI.
            let pendingFrame = snapshot(in: window)
            await finishRefresh()
            let settledTexts = try recognizedTexts(in: pendingFrame)
            XCTAssertFalse(
                settledTexts.contains { $0.localizedCaseInsensitiveContains("No Properties") },
                "An unconfirmed empty response must not become No Properties. OCR: \(settledTexts)"
            )
            let finalTexts = try await waitForText("Screen Test Property", in: window)
            XCTAssertFalse(finalTexts.contains { $0.localizedCaseInsensitiveContains("No Properties") })
        }
    }

    func testGalleryRecoveryDuringRefreshRemainsVisibleUntilDismissed() async throws {
        try await withRefreshingSessionView { appState, propertyID, window, finishRefresh in
            let sessionID = UUID()
            appState.showGalleryRecoveryNotice(sessionID: sessionID, propertyID: propertyID)
            let pending = try XCTUnwrap(appState.galleryRecoveryNotice)
            appState.showGalleryRecoveryNotice(sessionID: sessionID, propertyID: propertyID, photoCount: 2)
            appState.dismissGalleryRecoveryNotice(pending)
            await finishRefresh()
            _ = try await waitForText("Screen Test Property", in: window)
            try await Task.sleep(for: .milliseconds(2400))
            let text = try recognizedTexts(in: window).joined(separator: " ")
            let heading = try XCTUnwrap(text.range(of: "Session recovered", options: .caseInsensitive), text)
            XCTAssertTrue(text[..<heading.lowerBound].contains("Screen Test Property"), text)
            XCTAssertTrue(text.localizedCaseInsensitiveContains("2 photos saved"), text)
            XCTAssertTrue(text.localizedCaseInsensitiveContains("web portal Gallery"), text)
            let result = try XCTUnwrap(appState.galleryRecoveryNotice)
            appState.dismissGalleryRecoveryNotice(result)
            XCTAssertNil(appState.galleryRecoveryNotice)
        }
    }

    func testLongPropertyNameKeepsRecoveryStatusAndCountVisible() async throws {
        let name = "North Commons " + String(repeating: "Residential Apartment Building ", count: 6) + "Penthouse"
        try await withRefreshingSessionView(propertyName: name) { appState, propertyID, window, finishRefresh in
            await finishRefresh()
            appState.showGalleryRecoveryNotice(sessionID: UUID(), propertyID: propertyID, photoCount: 12)
            let text = try await waitForText("Session recovered", in: window).joined(separator: " ")
            let heading = try XCTUnwrap(text.range(of: "Session recovered", options: .caseInsensitive))
            let title = text[..<heading.lowerBound]
            XCTAssertTrue(title.contains("North Commons"), text)
            XCTAssertFalse(title.contains("Penthouse"), text)
            XCTAssertTrue(text.localizedCaseInsensitiveContains("12 photos saved"), text)
            XCTAssertTrue(text.localizedCaseInsensitiveContains("web portal Gallery"), text)
        }
    }

    private func withRefreshingSessionView(
        propertyName: String = "Screen Test Property",
        _ check: @MainActor (AppState, UUID, UIWindow, @MainActor () async -> Void) async throws -> Void
    ) async throws {
        let organizationID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let repository = EmptyThenPropertyScreenRepository(property: PropertyListRecord(
            id: UUID(), orgID: organizationID, folderID: nil, captureProfile: nil,
            clientName: nil, clientEmail: nil, clientPhone: nil,
            name: propertyName, addressLine1: "123 Main St", city: "Columbus",
            state: "OH", postalCode: "43215", baselineSessionID: nil,
            isArchived: false, deletedAt: nil, createdAt: timestamp,
            updatedAt: timestamp, updatedBy: nil, revision: 1
        ))
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SessionHubInitialEmptyPresentationTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "SessionHubInitialEmptyPresentationTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "supabase_enabled")
        defaults.set(true, forKey: "supabase_property_read_enabled")
        defaults.set(false, forKey: "scoutcapture.showArchivedProperties")
        let appState = AppState(
            localStore: LocalStore(testStorageRootURL: root),
            userDefaults: defaults,
            environment: [:],
            bundle: SessionHubPresentationTestBundle(),
            propertyListRepository: repository,
            authenticationRepository: FakeAuthenticationRepository(),
            disableCloudBackupForTests: true
        )
        defer { appState.shutdown() }
        appState._debugSetOrganizationContextForTests(
            memberships: [ActiveOrganizationMembership(
                id: organizationID, name: "Screen Test Org", role: "owner"
            )],
            activeOrganizationID: organizationID,
            ready: true
        )
        XCTAssertTrue(appState.requiresAuthentication)

        let refresh = Task { await appState.refreshPropertiesAwaitingForegroundRefresh() }
        for _ in 0..<100 where !repository.confirmationRequested {
            try await Task.sleep(for: .milliseconds(20))
        }
        defer { repository.releaseConfirmation() }
        XCTAssertTrue(repository.confirmationRequested)
        XCTAssertEqual(appState.initialPropertyListLoadState, .waiting)
        XCTAssertTrue(appState.properties.isEmpty)

        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.screen.bounds
        let host = UIHostingController(rootView: SessionHubView(
            initialPropertyListTimedOut: false,
            isLoadingInitialProperties: false,
            isRefreshingAfterReconnect: false,
            reconnectRefreshFailed: false,
            onRetryReconnect: {}
        ).environmentObject(appState))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        try await check(appState, repository.property.id, window) {
            repository.releaseConfirmation()
            await refresh.value
        }
    }

    private func waitForText(_ expected: String, in window: UIWindow) async throws -> [String] {
        var latest: [String] = []
        for _ in 0..<20 {
            await Task.yield()
            latest = try recognizedTexts(in: window)
            if latest.contains(where: { $0.localizedCaseInsensitiveContains(expected) }) {
                return latest
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTFail("Did not find \(expected) in Session View. OCR: \(latest)")
        return latest
    }

    private func recognizedTexts(in window: UIWindow) throws -> [String] {
        try recognizedTexts(in: snapshot(in: window))
    }

    private func snapshot(in window: UIWindow) -> UIImage {
        UIGraphicsImageRenderer(size: window.bounds.size).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    private func recognizedTexts(in image: UIImage) throws -> [String] {
        let cgImage = try XCTUnwrap(image.cgImage)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        try VNImageRequestHandler(cgImage: cgImage).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }
}
