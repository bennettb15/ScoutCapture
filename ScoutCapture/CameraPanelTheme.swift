import SwiftUI

/// Colors shared by the current camera panels and the local draft fallback.
struct CameraPanelTheme {
    let fill: Color
    let stroke: Color
    let label: Color

    static func forScheme(_ scheme: ColorScheme) -> CameraPanelTheme {
        if scheme == .light {
            return CameraPanelTheme(
                fill: Color.white.opacity(0.90),
                stroke: Color.black.opacity(0.14),
                label: Color.black.opacity(0.88)
            )
        }
        return CameraPanelTheme(
            fill: Color.black.opacity(0.55),
            stroke: Color.white.opacity(0.28),
            label: Color.white
        )
    }
}
