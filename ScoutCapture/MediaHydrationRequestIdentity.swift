import Foundation

struct MediaHydrationRequestIdentity {
    func key(sessionID: UUID, shotID: UUID) -> String {
        "\(sessionID.uuidString.lowercased())|\(shotID.uuidString.lowercased())"
    }

    func key(for request: FastLaneMediaRestoreRequest) -> String {
        key(sessionID: request.sessionID, shotID: request.shotID)
    }

    func signature(for requests: [FastLaneMediaRestoreRequest]) -> String {
        requests
            .sorted {
                if $0.sessionID != $1.sessionID {
                    return $0.sessionID.uuidString < $1.sessionID.uuidString
                }
                return $0.shotID.uuidString < $1.shotID.uuidString
            }
            .map(key(for:))
            .joined(separator: ",")
    }
}
