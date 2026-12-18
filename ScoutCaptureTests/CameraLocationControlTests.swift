import SwiftUI
import XCTest
@testable import ScoutCapture

@MainActor
final class CameraLocationControlTests: XCTestCase {
    func testBothLabelsHaveVisibleTextOnFirstRender() throws {
        for mode in CameraChromeLocationMode.allCases {
            for enabled in [true, false] {
                let control = CameraChromeLocationModeControl(selection: mode, isEnabled: enabled) { _ in
                    XCTFail("Rendering must not change location")
                }
                let renderer = ImageRenderer(content: control.background(.black))
                renderer.scale = 3
                let image = try XCTUnwrap(renderer.uiImage)
                XCTAssertEqual(image.size, CGSize(width: 190, height: 44))
                let attachment = XCTAttachment(image: image)
                attachment.name = "\(mode.rawValue)-\(enabled ? "enabled" : "locked")"
                attachment.lifetime = .keepAlways
                add(attachment)

                // Sample the red channel: the blue selection and dark track are
                // both low red, while each white label is bright even when dimmed.
                let frame = try XCTUnwrap(image.cgImage)
                let w = frame.width, h = frame.height
                var rgba = [UInt8](repeating: 0, count: w * h * 4)
                try rgba.withUnsafeMutableBytes { bytes in
                    let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: w, height: h,
                        bitsPerComponent: 8, bytesPerRow: 4 * w, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
                    context.draw(frame, in: CGRect(origin: .zero, size: CGSize(width: w, height: h)))
                }
                for start in [0, w / 2] {
                    var ink = 0
                    for y in 0..<h {
                        for x in start..<(start + w / 2) where rgba[(y * w + x) * 4] > 70 { ink += 1 }
                    }
                    XCTAssertGreaterThan(ink, 250, "Missing label at x=\(start), selected=\(mode), enabled=\(enabled)")
                }
            }
        }
    }

    func testSelectionIgnoresRepeatedAndLockedChanges() {
        var changes: [CameraChromeLocationMode] = []
        let control = CameraChromeLocationModeControl(selection: .exterior, isEnabled: true) { changes.append($0) }
        control.select(.exterior)
        control.select(.interior)
        let locked = CameraChromeLocationModeControl(selection: .interior, isEnabled: false) { changes.append($0) }
        locked.select(.exterior)
        XCTAssertEqual(changes, [.interior])
    }
}
