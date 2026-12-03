import SwiftUI
import UIKit

private func recentAlbumGlyphSize(for diameter: CGFloat) -> CGFloat {
    min(30, max(18, (diameter * 0.5).rounded()))
}

/// Camera gallery entry point with a cached preview of the most recent asset.
struct RecentAlbumPreviewCircleButton: View {
    let lastAsset: ReportAsset?
    let size: CGFloat
    let action: () -> Void

    @ObservedObject var cache: AssetImageCache
    let refreshToken: UUID

    @State private var thumb: UIImage? = nil
    @State private var lastId: String = ""
    @State private var pop: Bool = false

    var body: some View {
        Button(action: {
            action()
        }) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.18))
                    .frame(width: size, height: size)

                if let thumb {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size, height: size)
                        .clipShape(Circle())
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: recentAlbumGlyphSize(for: size), weight: .medium))
                        .foregroundColor(.white.opacity(0.92))
                }
            }
            .scaleEffect(pop ? 1.08 : 1.0)
        }
        .buttonStyle(.plain)
        .onAppear { loadThumbIfNeeded() }
        .onChange(of: lastAsset?.localIdentifier ?? "") { _, _ in
            loadThumbIfNeeded()
        }
        .onChange(of: refreshToken) { _, _ in
            loadThumbIfNeeded(force: true)
        }
        .onChange(of: thumb != nil) { _, newValue in
            guard newValue else { return }
            popOnce()
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.70), value: pop)
    }

    private func popOnce() {
        pop = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            pop = false
        }
    }

    private func loadThumbIfNeeded(force: Bool = false) {
        guard let asset = lastAsset else {
            thumb = nil
            lastId = ""
            return
        }

        if force {
            thumb = nil
            lastId = ""
        }
        if asset.localIdentifier == lastId, thumb != nil { return }
        lastId = asset.localIdentifier

        let scale = UIScreen.currentScale
        let px = max(260, size * scale * 3.0)

        cache.requestThumbnail(for: asset, pixelSize: px) { img in
            DispatchQueue.main.async { self.thumb = img }
        }
    }
}
