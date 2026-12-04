import Foundation

struct BackendBootstrapInputs: Equatable {
    let enabled: Bool
    let runtimeConfigured: Bool
    let targetApproved: Bool
    let hasAuthenticationOverride: Bool
}

enum BackendBootstrapDisposition: Equatable {
    case disabled
    case authenticationOnly
    case unavailable
    case configured
}

/// Chooses the startup path from backend-neutral readiness facts.
protocol BackendBootstrapPlanning {
    func disposition(for inputs: BackendBootstrapInputs) -> BackendBootstrapDisposition
}

struct BackendBootstrapPlanner: BackendBootstrapPlanning {
    func disposition(for inputs: BackendBootstrapInputs) -> BackendBootstrapDisposition {
        guard inputs.enabled else { return .disabled }
        guard inputs.runtimeConfigured, inputs.targetApproved else {
            return inputs.hasAuthenticationOverride ? .authenticationOnly : .unavailable
        }
        return .configured
    }
}
