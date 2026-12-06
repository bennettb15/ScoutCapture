import SwiftUI

struct LoadingView: View {
    @Environment(\.colorScheme) private var colorScheme
    var progress: Double = 0.0
    var showsProgressBar: Bool = true
    var showsLogo: Bool = true
    var message: String? = nil
    var detailMessage: String? = nil
    var showsSpinner: Bool = false

    private var backgroundColor: Color {
        Color("StartupBackground")
    }

    private var logoName: String {
        "StartupLogo"
    }

    private var trackColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.20) : Color.black.opacity(0.12)
    }

    private var fillColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.96) : Color.black.opacity(0.82)
    }

    var body: some View {
        GeometryReader { proxy in
            // Match the launch storyboard’s 16-point side margins and 360-point cap.
            let logoWidth = min(max(proxy.size.width - 32, 0), 360)
            let logoHeight = logoWidth * (238.0 / 772.0)
            let progressOffsetY = showsLogo ? (logoHeight / 2.0) + 18.0 : 0
            ZStack {
                backgroundColor
                    .ignoresSafeArea()

                if showsLogo {
                    Image(logoName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: logoWidth)
                }

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(trackColor)
                        .frame(height: 6)

                    GeometryReader { barProxy in
                        Capsule()
                            .fill(fillColor)
                            .frame(width: max(0, min(1, progress)) * barProxy.size.width, height: 6)
                    }
                }
                .frame(width: min(proxy.size.width * 0.56, 260), height: 6)
                .offset(y: progressOffsetY)
                .opacity(showsProgressBar ? 1 : 0)
                .accessibilityLabel("Loading progress")
                .accessibilityValue("In progress")

                if message != nil || detailMessage != nil || showsSpinner {
                    VStack(spacing: 14) {
                        if let message {
                            Text(message)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(fillColor.opacity(0.90))
                        }

                        if let detailMessage {
                            Text(detailMessage)
                                .font(.system(size: 13, weight: .medium))
                                .multilineTextAlignment(.center)
                                .foregroundColor(fillColor.opacity(0.66))
                                .lineLimit(3)
                                .frame(maxWidth: min(proxy.size.width * 0.72, 360))
                        }

                        if showsSpinner {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(fillColor)
                                .scaleEffect(1.12)
                                .padding(.top, 2)
                        }
                    }
                    .offset(y: progressOffsetY + 100)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(message ?? "Loading")
                }
            }
        }
        .ignoresSafeArea()
    }
}
