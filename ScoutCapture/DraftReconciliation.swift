import Foundation

struct DraftIdentity: Encodable, Hashable {
    let propertyID: UUID
    let sessionID: UUID
    enum CodingKeys: String, CodingKey {
        case propertyID = "property_id", sessionID = "session_id"
    }
}

struct TerminalDraft: Decodable {
    enum Outcome: String, Decodable { case discarded, exported }
    let propertyID: UUID
    let sessionID: UUID
    let outcome: Outcome
    enum CodingKeys: String, CodingKey {
        case propertyID = "property_id", sessionID = "session_id", outcome
    }

    func matches(_ summary: FastRuntimeSavedDraftSummary, orgID: UUID, userID: UUID) -> Bool {
        summary.propertyID == propertyID && summary.sessionID == sessionID &&
        summary.orgID == orgID && summary.ownerUserID == userID
    }
}

/// Only the exact stable draft folder is eligible. Keep unverified local originals
/// outside draft discovery instead of erasing a potentially device-only photo.
struct RetiredDraftFiles {
    static func retire(root: URL, identity: DraftIdentity, verified: Bool,
                       fileManager: FileManager = .default) throws {
        let folder = root.appendingPathComponent("Drafts")
            .appendingPathComponent(identity.propertyID.uuidString)
            .appendingPathComponent(identity.sessionID.uuidString)
        guard fileManager.fileExists(atPath: folder.path) else { return }
        let expected = root.resolvingSymlinksInPath().appendingPathComponent("Drafts")
            .appendingPathComponent(identity.propertyID.uuidString)
            .appendingPathComponent(identity.sessionID.uuidString)
        guard folder.resolvingSymlinksInPath().path == expected.path else { throw CocoaError(.fileReadInvalidFileName) }
        if verified {
            try fileManager.removeItem(at: folder)
        } else {
            let recovery = root.appendingPathComponent("UnverifiedOriginals")
                .appendingPathComponent(identity.propertyID.uuidString)
            try fileManager.createDirectory(at: recovery, withIntermediateDirectories: true)
            try fileManager.moveItem(at: folder, to: recovery.appendingPathComponent(identity.sessionID.uuidString))
        }
    }
}
