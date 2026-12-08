import SwiftUI
import UIKit

struct SpatialRootView: View {
    @Environment(SpatialState.self) private var spatial
    @Environment(MotionEngine.self) private var motion
    @Environment(CameraController.self) private var camera
    @Environment(HandInputController.self) private var hand
    @Environment(KeyboardController.self) private var keyboard
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var focusPoint: CGPoint?
    @State private var focusID = UUID()

    var body: some View {
        ZStack {
            EnvironmentBackground(mode: spatial.environmentMode)
                .ignoresSafeArea()

            let isLandscape = verticalSizeClass == .compact
            let layout = isLandscape
                ? AnyLayout(HStackLayout(spacing: 12))
                : AnyLayout(VStackLayout(spacing: 10))
            layout {
                windowStage
                SpatialDockView(isVertical: isLandscape)
                    .environment(\.handLayer, 1)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 4)

            VStack {
                SpatialCompassHUD()
                Spacer()
            }
            .padding(.top, 6)
            .padding(.horizontal, 16)
            .allowsHitTesting(true)

            if spatial.showControlCenter {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .onTapGesture { dismissControlCenter() }
                    .handTap { dismissControlCenter() }
                    .environment(\.handLayer, 2)
                    .transition(.opacity)
                SpatialControlCenterView(onClose: dismissControlCenter)
                    .environment(\.handLayer, 2)
                    .padding(16)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                    .zIndex(1)
            }

            if keyboard.isVisible {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .onTapGesture { keyboard.hide() }
                    .handTap { keyboard.hide() }
                    .environment(\.handLayer, 2)
                SpatialKeyboardView()
                    .environment(\.handLayer, 2)
                    .padding(6)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .zIndex(1.5)
            }

            if spatial.showReticle || spatial.handTrackingEnabled {
                SpatialReticleView(focusPoint: focusPoint, pulseID: focusID)
                    .ignoresSafeArea()
                    .zIndex(2)
            }
        }
        .background {
            Color.clear
                .ignoresSafeArea()
                .onGeometryChange(for: CGSize.self) { proxy in
                    proxy.size
                } action: { size in
                    hand.viewport = size
                    updateOrientation()
                }
        }
        .onAppear {
            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
            UIApplication.shared.isIdleTimerDisabled = true
            camera.onHand = { sample in
                guard spatial.handTrackingEnabled else { return }
                hand.reach = spatial.handReach
                hand.pinchThreshold = spatial.pinchSensitivity
                hand.dwellEnabled = spatial.dwellClickEnabled
                hand.process(sample)
            }
            hand.minimumLayer = { spatial.showControlCenter || keyboard.isVisible ? 2 : 0 }
            hand.onFistGesture = {
                if spatial.activeApp != .launcher {
                    spatial.minimize(spatial.activeApp)
                }
            }
            updateCamera()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            updateOrientation()
        }
        .onChange(of: spatial.handTrackingEnabled) {
            hand.reset()
            updateCamera()
        }
        .onChange(of: spatial.environmentMode) { updateCamera() }
        .onChange(of: spatial.activeApp) { keyboard.hide() }
        .onChange(of: scenePhase) { updateCamera() }
        .simultaneousGesture(
            SpatialTapGesture(coordinateSpace: .global).onEnded { value in
                focusPoint = value.location
                focusID = UUID()
            }
        )
        .task(id: focusID) {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { focusPoint = nil }
        }
        .onChange(of: spatial.recenterTrigger) {
            motion.recenter()
            focusPoint = nil
        }
    }

    private var windowStage: some View {
        GeometryReader { proxy in
            ZStack {
                ForEach(spatial.openWindows) { app in
                    if !spatial.minimizedWindows.contains(app) {
                        let isActive = app == spatial.activeApp
                        let order = Double(spatial.openWindows.firstIndex(of: app) ?? 0)
                        let frame = spatial.geometry(for: app, in: proxy.size)
                        appView(app, isActive: isActive)
                            .frame(width: frame.width, height: frame.height)
                            .spatialWindow(app, bounds: proxy.size)
                            .environment(\.handEnabled, isActive)
                            .zIndex(order + (isActive ? 100 : 0))
                            .transition(.scale(scale: 0.86).combined(with: .opacity))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.spring(duration: 0.35), value: spatial.activeApp)
            .animation(.spring(duration: 0.35), value: spatial.openWindows)
            .animation(.spring(duration: 0.25), value: spatial.minimizedWindows)
        }
    }

    @ViewBuilder
    private func appView(_ app: SpatialAppID, isActive: Bool) -> some View {
        switch app {
        case .launcher: LauncherAppView()
        case .calculator: CalculatorAppView()
        case .photos: PhotosAppView()
        case .maps: MapsAppView()
        case .draw: DrawAppView()
        case .clock: ClockAppView()
        case .calendar: CalendarAppView()
        case .game: GameAppView()
        case .browser:
            SpatialWebAppView(homeAddress: "https://www.google.com", showsAddressBar: true, isActive: isActive)
        case .youtube:
            SpatialWebAppView(homeAddress: "https://m.youtube.com", showsAddressBar: false, isActive: isActive)
        case .notes: SpatialNotesAppView()
        case .stage3d: Spatial3DStageView(isActive: isActive)
        case .media: SpatialMediaAppView(isActive: isActive)
        }
    }

    private func updateCamera() {
        let isNeeded = spatial.handTrackingEnabled || spatial.environmentMode == .cameraPassthrough
        if isNeeded && scenePhase != .background {
            camera.start()
        } else {
            camera.stop()
            hand.reset()
        }
    }

    private func updateOrientation() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            guard let orientation = scene?.interfaceOrientation, orientation != motion.orientation
                    || camera.rotationAngle != angle(for: orientation) else { return }
            motion.orientation = orientation
            camera.setRotation(angle(for: orientation))
            hand.reset()
        }
    }

    private func angle(for orientation: UIInterfaceOrientation) -> CGFloat {
        switch orientation {
        case .landscapeRight: return 0
        case .landscapeLeft: return 180
        default: return 90
        }
    }

    private func dismissControlCenter() {
        withAnimation(.spring(duration: 0.35)) {
            spatial.showControlCenter = false
        }
    }
}

private struct SpatialCompassHUD: View {
    @Environment(SpatialState.self) private var spatial
    @Environment(MotionEngine.self) private var motion
    @Environment(CameraController.self) private var camera

    var body: some View {
        let currentDir = motion.cardinalDirection(forWorldYaw: motion.worldYaw)
        let lidarBadge = camera.isLiDARAvailable ? "LiDAR" : "Cam"
        let anchoredApps = spatial.openWindows.filter { spatial.isAnchored($0) && !spatial.minimizedWindows.contains($0) }

        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Image(systemName: "safari.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.cyan)
                Text(currentDir)
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(lidarBadge)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(camera.isLiDARAvailable ? .green : .white.opacity(0.65))
            }

            if !anchoredApps.isEmpty {
                Divider().frame(height: 12).overlay(.white.opacity(0.25))

                ForEach(anchoredApps) { app in
                    if let anchor = spatial.anchor(for: app) {
                        let delta = MotionEngine.normalizeAngle(motion.worldYaw - anchor.yaw)
                        let arrowSymbol = delta > 0.35 ? "arrow.right" : (delta < -0.35 ? "arrow.left" : "pin.fill")
                        let dir = motion.cardinalDirection(forWorldYaw: anchor.yaw)

                        HStack(spacing: 3) {
                            Image(systemName: app.symbol)
                                .font(.system(size: 10))
                                .foregroundStyle(app.tint)
                            Text(dir)
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                            Image(systemName: arrowSymbol)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.cyan)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.white.opacity(0.1), in: Capsule())
                    }
                }
            }

            Button {
                Haptics.heavy()
                withAnimation(.spring) { spatial.recenter() }
            } label: {
                Image(systemName: "scope")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .buttonStyle(SpatialPressStyle())
            .accessibilityLabel("Recenter")
            .handTap { spatial.recenter() }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 0.8))
    }
}

private struct EnvironmentBackground: View {
    let mode: SpatialEnvironment

    var body: some View {
        switch mode {
        case .auroraDark:
            ZStack {
                Color(red: 0.03, green: 0.04, blue: 0.10)
                glow(.teal, x: -120, y: -260)
                glow(.indigo, x: 140, y: -40)
                glow(.purple, x: -80, y: 300)
            }
        case .deepCosmos:
            ZStack {
                RadialGradient(colors: [Color(red: 0.10, green: 0.07, blue: 0.24), .black],
                               center: .center, startRadius: 20, endRadius: 600)
                StarField()
            }
        case .minimalStudio:
            LinearGradient(colors: [Color(white: 0.42), Color(white: 0.20), Color(white: 0.10)],
                           startPoint: .top, endPoint: .bottom)
        case .cameraPassthrough:
            CameraPassthroughView()
        }
    }

    private func glow(_ color: Color, x: CGFloat, y: CGFloat) -> some View {
        Circle()
            .fill(color.opacity(0.55))
            .frame(width: 340, height: 340)
            .blur(radius: 100)
            .offset(x: x, y: y)
    }
}

private struct StarField: View {
    var body: some View {
        Canvas { context, size in
            for index in 0..<160 {
                let x = CGFloat((index * 7919) % 997) / 997 * size.width
                let y = CGFloat((index * 6007) % 991) / 991 * size.height
                let radius = CGFloat(index % 3 + 1) * 0.6
                let rect = CGRect(x: x, y: y, width: radius, height: radius)
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.3 + Double(index % 5) * 0.14)))
            }
        }
        .modifier(ParallaxEffect(strength: -0.8))
    }
}
