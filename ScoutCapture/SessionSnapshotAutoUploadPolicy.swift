import Foundation

struct SnapshotAutoUploadEligibility: Equatable {
    let allowed: Bool
    let reason: String
}

/// Pure gate for completed snapshot upload. AppState supplies runtime context.
struct SessionSnapshotAutoUploadPolicy {
    struct Context {
        let autoUploadEnabled: Bool
        let killSwitchActive: Bool
        let productionTargetAllowed: Bool
        let hasAllowlist: Bool
        let allowlistMatches: Bool
        let shadowWriteEnabled: Bool
        let backendConfigured: Bool
        let targetApproved: Bool
        let productionManualOnly: Bool
        let requiresAuthentication: Bool
        let authenticationReady: Bool
        let organizationContextMatches: Bool
    }

    static func evaluate(session: Session, orgID: UUID?, context: Context) -> SnapshotAutoUploadEligibility {
        guard context.autoUploadEnabled else {
            return .init(allowed: false, reason: "auto_upload_disabled")
        }
        guard !context.killSwitchActive else {
            return .init(allowed: false, reason: "kill_switch_active")
        }
        guard context.productionTargetAllowed || context.hasAllowlist else {
            return .init(allowed: false, reason: "allowlist_empty")
        }
        guard session.status == .completed, session.isSealed, session.deletedAt == nil else {
            return .init(allowed: false, reason: "session_not_completed_sealed")
        }
        guard context.shadowWriteEnabled else {
            return .init(allowed: false, reason: "snapshot_shadow_write_disabled")
        }
        guard context.backendConfigured else {
            return .init(allowed: false, reason: "supabase_config_invalid")
        }
        guard context.targetApproved else {
            return .init(allowed: false, reason: "snapshot_target_not_approved")
        }
        guard !context.productionManualOnly || context.productionTargetAllowed else {
            return .init(allowed: false, reason: "production_validation_manual_only")
        }
        guard orgID != nil else {
            return .init(allowed: false, reason: "missing_org_id")
        }
        guard !context.hasAllowlist || context.allowlistMatches else {
            return .init(allowed: false, reason: "allowlist_no_match")
        }
        if context.requiresAuthentication {
            guard context.authenticationReady else {
                return .init(allowed: false, reason: "authentication_not_ready")
            }
            guard context.organizationContextMatches else {
                return .init(allowed: false, reason: "active_org_required")
            }
        }
        return .init(allowed: true, reason: "eligible")
    }
}
