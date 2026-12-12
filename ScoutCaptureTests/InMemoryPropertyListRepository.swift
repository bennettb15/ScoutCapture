import Foundation
@testable import ScoutCapture

struct InMemoryPropertyListRepository: PropertyListRepository {
    let records: [PropertyListRecord]

    func fetchProperties(organizationID: UUID) async throws -> [PropertyListRecord] {
        records.filter { $0.orgID == organizationID }
    }

    func countVisibleProperties(organizationID: UUID) async throws -> Int {
        records.filter { $0.orgID == organizationID && $0.deletedAt == nil }.count
    }
}
