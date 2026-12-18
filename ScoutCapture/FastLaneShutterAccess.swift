import Foundation
import Combine

/// Keep the shutter responsive during maintenance without letting a shot
/// race a transfer check. All transitions run on the camera's main actor.
@MainActor
final class FastLaneShutterAccess: ObservableObject {
    enum Check { case required, heartbeat }

    private var refresh: Task<Void, Never>?
    @Published private var requiresCheck = false
    @Published private var shot: Task<Void, Never>?

    func canTap(generation: Int64?) -> Bool {
        generation != nil && !requiresCheck && shot == nil
    }

    func check(_ kind: Check, perform: @escaping @MainActor () async -> Void) async {
        if kind == .heartbeat {
            guard refresh == nil, shot == nil else { return }
        } else {
            guard !requiresCheck else { return }
            requiresCheck = true
            shot?.cancel()
        }
        defer { if kind == .required { requiresCheck = false } }
        let previous = refresh
        let task = Task { @MainActor in
            await previous?.value
            guard !Task.isCancelled else { return }
            await perform()
        }
        refresh = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        if refresh == task { refresh = nil }
    }

    /// Reserve exactly one tap. A heartbeat is never authorization for a shot.
    @discardableResult
    func tap(generation: Int64?,
             stillReady: @escaping @MainActor (Int64) -> Bool,
             authorize: @escaping @MainActor (Int64) async -> Bool,
             capture: @escaping @MainActor () -> Void) -> Task<Void, Never>? {
        guard let generation, canTap(generation: generation) else { return nil }
        let pending = refresh
        let task = Task { @MainActor in
            defer { shot = nil }
            await pending?.value
            guard !Task.isCancelled, stillReady(generation),
                  await authorize(generation),
                  !Task.isCancelled, stillReady(generation) else { return }
            capture()
        }
        shot = task
        return task
    }

    func cancelTap() {
        shot?.cancel()
    }
}
