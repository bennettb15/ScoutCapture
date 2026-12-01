import XCTest
@testable import ScoutCapture

private final class RecordingPropertyDeltaLocalRepository: PropertyDeltaLocalRepository {
    private(set) var created: [Property] = []
    private(set) var updated: [Property] = []
    private(set) var replacements: [[Property]] = []

    func create(_ property: Property) throws -> Property {
        created.append(property)
        return property
    }

    func update(_ property: Property) throws -> Property {
        updated.append(property)
        return property
    }

    func organizations() throws -> [Organization] { [] }

    func replaceCache(properties: [Property], organizations: [Organization]) throws {
        replacements.append(properties)
    }
}

@MainActor
final class PropertyDeltaLocalRepositoryTests: XCTestCase {
    func testInjectedLocalRepositoryAppliesDeltaWithoutBackendStoreWrites() throws {
        let orgID = UUID(), propertyID = UUID()
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let fake = RecordingPropertyDeltaLocalRepository()
        let suite = "PropertyDeltaLocalRepositoryTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let app = AppState(
            localStore: LocalStore(testStorageRootURL: root), userDefaults: defaults,
            environment: [:], propertyDeltaLocalRepository: fake,
            disableCloudBackupForTests: true
        )
        defer { app.shutdown() }
        let record = AppState.DebugRemotePropertyDeltaInput(
            id: propertyID, orgID: orgID, folderID: "00001",
            clientName: "Test", clientEmail: nil, clientPhone: nil,
            name: "Remote Property", addressLine1: "123 Main St",
            city: "Columbus", state: "OH", postalCode: "43215",
            baselineSessionID: nil, isArchived: false,
            createdAt: date, updatedAt: date, deletedAt: nil
        )

        let result = app._debugApplySyncDeltaPropertiesForTests(records: [record], orgID: orgID)

        XCTAssertEqual(result.applied, 1)
        XCTAssertEqual(result.skipped, 0)
        XCTAssertEqual(fake.created.map(\.id), [propertyID])
        XCTAssertTrue(fake.updated.isEmpty)
        XCTAssertEqual(fake.replacements.last?.map(\.id), [propertyID])
    }
}
