import Foundation

/// The first empty result must stay unchanged briefly before the hub presents
/// an empty organization. A later fetch or organization switch starts a new
/// candidate instead of inheriting the previous empty result.
struct InitialEmptyPropertyListPresentation {
    struct Candidate: Equatable {
        let organizationID: UUID
        let resultID: UUID
    }

    private(set) var observed: Candidate?
    private(set) var confirmed: Candidate?

    mutating func observe(_ candidate: Candidate?) {
        guard observed != candidate else { return }
        observed = candidate
        confirmed = nil
    }

    mutating func confirm(_ candidate: Candidate) {
        guard observed == candidate else { return }
        confirmed = candidate
    }

    func allowsEmpty(_ candidate: Candidate?) -> Bool {
        guard let candidate else { return false }
        return observed == candidate && confirmed == candidate
    }
}
