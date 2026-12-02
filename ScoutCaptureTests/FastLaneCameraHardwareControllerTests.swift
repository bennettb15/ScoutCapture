import XCTest
@testable import ScoutCapture

@MainActor
final class FastLaneCameraHardwareControllerTests: XCTestCase {
    private final class FakeBackend: FastLaneCameraHardwareBackend {
        var hdSupported = true
        var isCapturing = false
        var manualHDEnabled = false
        var zoomSteps: [ZoomStep] = []
        var flashCycles = 0
        var cameraToggles = 0

        func setZoomStep(_ step: ZoomStep) { zoomSteps.append(step) }
        func cycleFlash() { flashCycles += 1 }
        func toggleCamera() { cameraToggles += 1 }
    }

    func testRoutesHardwareCommandsToInjectedBackend() {
        let backend = FakeBackend()
        let controller = LiveFastLaneCameraHardwareController(backend: backend)
        let step = ZoomStep(id: "2", factor: 2, label: "2x")

        controller.setZoomStep(step)
        controller.cycleFlash()
        controller.toggleCamera()

        XCTAssertEqual(backend.zoomSteps, [step])
        XCTAssertEqual(backend.flashCycles, 1)
        XCTAssertEqual(backend.cameraToggles, 1)
    }

    func testHDRequiresSupportAndIdleCaptureAndSave() {
        let backend = FakeBackend()
        let controller = LiveFastLaneCameraHardwareController(backend: backend)

        backend.hdSupported = false
        XCTAssertFalse(controller.toggleHDIfAvailable(isSaving: false))
        backend.hdSupported = true
        backend.isCapturing = true
        XCTAssertFalse(controller.toggleHDIfAvailable(isSaving: false))
        backend.isCapturing = false
        XCTAssertFalse(controller.toggleHDIfAvailable(isSaving: true))
        XCTAssertFalse(backend.manualHDEnabled)

        XCTAssertTrue(controller.toggleHDIfAvailable(isSaving: false))
        XCTAssertTrue(backend.manualHDEnabled)
        XCTAssertTrue(controller.toggleHDIfAvailable(isSaving: false))
        XCTAssertFalse(backend.manualHDEnabled)
    }
}
