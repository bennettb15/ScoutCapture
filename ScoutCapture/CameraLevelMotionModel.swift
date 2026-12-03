import Combine
import CoreMotion
import Foundation

/// Provides the camera's horizon angle and stable level indicator.
final class LevelMotionModel: ObservableObject {
    @Published var rollDegrees: Double = 0
    @Published var isLevel: Bool = false

    private let motion = CMMotionManager()
    private var filteredDegrees: Double = 0
    private let alpha: Double = 0.18
    private let levelOnThreshold: Double = 1.0
    private let levelOffThreshold: Double = 1.4
    private(set) var isRunning: Bool = false

    func start() {
        guard !isRunning else { return }
        guard motion.isDeviceMotionAvailable else { return }

        isRunning = true
        motion.deviceMotionUpdateInterval = 1.0 / 60.0
        motion.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] m, _ in
            guard let self, let m else { return }
            let gx = m.gravity.x
            let gy = m.gravity.y
            let usePortraitAxis = abs(gy) >= abs(gx)

            var angleRad: Double
            if usePortraitAxis {
                angleRad = m.attitude.roll
                if gy < 0 { angleRad = -angleRad }
            } else {
                angleRad = m.attitude.pitch
                if gx > 0 { angleRad = -angleRad }
            }

            var deg = angleRad * 180.0 / .pi
            if deg > 90 { deg = 90 }
            if deg < -90 { deg = -90 }

            self.filteredDegrees += self.alpha * (deg - self.filteredDegrees)
            self.rollDegrees = self.filteredDegrees
            let absDeg = abs(self.filteredDegrees)
            if self.isLevel {
                if absDeg > self.levelOffThreshold { self.isLevel = false }
            } else if absDeg < self.levelOnThreshold {
                self.isLevel = true
            }
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        motion.stopDeviceMotionUpdates()
        filteredDegrees = 0
        rollDegrees = 0
        isLevel = false
    }
}
