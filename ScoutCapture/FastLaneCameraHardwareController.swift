import Foundation

/// Camera hardware commands used by the fast camera chrome and controls panel.
/// The view chooses when to present controls; the backend owns device commands.
@MainActor
protocol FastLaneCameraHardwareControlling {
    func setZoomStep(_ step: ZoomStep)
    @discardableResult func toggleHDIfAvailable(isSaving: Bool) -> Bool
    func cycleFlash()
    func toggleCamera()
}

@MainActor
protocol FastLaneCameraHardwareBackend: AnyObject {
    var hdSupported: Bool { get }
    var isCapturing: Bool { get }
    var manualHDEnabled: Bool { get set }
    func setZoomStep(_ step: ZoomStep)
    func cycleFlash()
    func toggleCamera()
}

extension CameraManager: FastLaneCameraHardwareBackend {}

@MainActor
struct LiveFastLaneCameraHardwareController: FastLaneCameraHardwareControlling {
    let backend: any FastLaneCameraHardwareBackend

    func setZoomStep(_ step: ZoomStep) {
        backend.setZoomStep(step)
    }

    @discardableResult
    func toggleHDIfAvailable(isSaving: Bool) -> Bool {
        guard backend.hdSupported, !backend.isCapturing, !isSaving else { return false }
        backend.manualHDEnabled.toggle()
        return true
    }

    func cycleFlash() {
        backend.cycleFlash()
    }

    func toggleCamera() {
        backend.toggleCamera()
    }
}
