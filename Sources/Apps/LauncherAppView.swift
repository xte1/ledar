import SwiftUI

struct LauncherAppView: View {
    @Environment(SpatialState.self) private var spatial
    @Environment(MotionEngine.self) private var motion

    private let columns = [GridItem(.adaptive(minimum: 90), spacing: 16)]
    private let apps: [SpatialAppID] = SpatialAppID.allCases.filter { $0 != .launcher }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                TimelineView(.everyMinute) { timeline in
                    VStack(spacing: 2) {
                        Text(timeline.date, format: .dateTime.hour().minute())
                            .font(.system(size: 44, weight: .thin, design: .rounded))
                        Text(timeline.date, format: .dateTime.weekday(.wide).month().day())
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                LazyVGrid(columns: columns, spacing: 22) {
                    ForEach(apps) { app in
                        appIcon(app)
                    }
                    controlsIcon
                }
            }
            .padding(20)
        }
        .handClipping()
    }

    private func appIcon(_ app: SpatialAppID) -> some View {
        let isOpen = spatial.openWindows.contains(app)
        return Button {
            Haptics.tap()
            withAnimation(.spring(duration: 0.4)) { spatial.open(app, currentYaw: motion.worldYaw, currentPitch: motion.worldPitch) }
        } label: {
            iconLabel(app.title, symbol: app.symbol, tint: app.tint, badge: isOpen ? "Open" : nil)
        }
        .buttonStyle(SpatialPressStyle())
        .hoverEffect(.lift)
        .handTap { spatial.open(app, currentYaw: motion.worldYaw, currentPitch: motion.worldPitch) }
    }

    private var controlsIcon: some View {
        Button {
            Haptics.heavy()
            withAnimation(.spring(duration: 0.35)) { spatial.showControlCenter = true }
        } label: {
            iconLabel("Controls", symbol: "slider.horizontal.3", tint: .gray, badge: nil)
        }
        .buttonStyle(SpatialPressStyle())
        .hoverEffect(.lift)
        .handTap { spatial.showControlCenter = true }
    }

    private func iconLabel(_ title: String, symbol: String, tint: Color, badge: String?) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 76, height: 76)
                .background(
                    LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.45)],
                                   startPoint: .top, endPoint: .bottom),
                    in: Circle()
                )
                .overlay(Circle().strokeBorder(.white.opacity(0.3), lineWidth: 1))
                .shadow(color: tint.opacity(0.5), radius: 10, y: 6)
                .overlay(alignment: .topTrailing) {
                    if let badge {
                        Text(badge)
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.green, in: Capsule())
                    }
                }
            Text(title).font(.footnote).foregroundStyle(.white)
        }
    }
}
