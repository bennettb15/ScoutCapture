import Foundation

/// Reads the backend actor identity through the authentication interface.
protocol AuthenticationDiagnosticReading {
    func identity(
        repository: (any AuthenticationRepository)?
    ) async -> (userID: String, email: String, error: String)
}

struct RepositoryAuthenticationDiagnosticReader: AuthenticationDiagnosticReading {
    func identity(
        repository: (any AuthenticationRepository)?
    ) async -> (userID: String, email: String, error: String) {
        guard let repository else {
            return ("nil", "nil", "missing_authentication_repository")
        }
        do {
            let user = try await repository.currentUser()
            return (user.id.uuidString, user.email ?? "nil", "none")
        } catch {
            return ("nil", "nil", error.localizedDescription)
        }
    }
}
