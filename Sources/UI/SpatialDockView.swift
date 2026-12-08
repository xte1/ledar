import SwiftUI

struct SpatialDockView: View {
    @Environment(SpatialState.self) private var spatial
    @Environment(MotionEngine.self) private var motion

    private let isVertical: Bool

    init(isVertical: Bool) {
        self.isVertical = isVertical
    }

    var body: some View {
        let layout = isVertical
            ? AnyLayout(VStackLayout(spacing: 4))
            : AnyLayout(HStackLayout(spacing: 5))
        layout {
            ForEach([.launcher] + Array(spatial.openWindows.filter { $0 != .launcher }.suffix(4))) { app in
                dockButton(app)
            }

            Button {
                Haptics.heavy()
                withAnimation(.spring(duration: 0.35)) {
                    spatial.showControlCenter.toggle()
                }
            } label: {
                icon("slider.horizontal.3", highlighted: spatial.showControlCenter, tint: .white, isAnchored: false)
            }
            .buttonStyle(SpatialPressStyle())
            .accessibilityLabel("Control Center")
            .handTap {
                spatial.showControlCenter.toggle()
            }
        }
        .padding(.horizontal, isVertical ? 6 : 10)
        .padding(.vertical, 8)
        .modifier(GlassSurface(cornerRadius: 36))
        .modifier(ParallaxEffect(strength: 0.4))
    }

    private func dockButton(_ app: SpatialAppID) -> some View {
        let anchored = spatial.isAnchored(app)
        return Button {
            Haptics.tap()
            withAnimation(.spring(duration: 0.4)) {
                spatial.open(app, currentYaw: motion.worldYaw, currentPitch: motion.worldPitch)
            }
        } label: {
            VStack(spacing: 2) {
                icon(app.symbol, highlighted: spatial.activeApp == app, tint: app.tint, isAnchored: anchored)
                Circle()
                    .fill(anchored ? Color.cyan : Color.white)
                    .frame(width: 5, height: 5)
                    .opacity(spatial.openWindows.contains(app) ? (spatial.activeApp == app ? 1 : 0.55) : 0)
            }
        }
        .buttonStyle(SpatialPressStyle())
        .accessibilityLabel(app.title)
        .handTap {
            spatial.open(app, currentYaw: motion.worldYaw, currentPitch: motion.worldPitch)
        }
    }

    private func icon(_ symbol: String, highlighted: Bool, tint: Color, isAnchored: Bool) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: isVertical ? 36 : 40, height: isVertical ? 36 : 40)
            .background(tint.opacity(highlighted ? 0.7 : 0.2), in: Circle())
            .overlay(alignment: .topTrailing) {
                if isAnchored {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(3)
                        .background(.cyan, in: Circle())
                        .offset(x: 2, y: -2)
                }
            }
    }
}
