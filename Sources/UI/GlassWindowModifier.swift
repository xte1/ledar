import SwiftUI

struct GlassSurface: ViewModifier {
    var cornerRadius: CGFloat = 32
    var opacity: Double = 1
    var isAnchored: Bool = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background { shape.fill(.ultraThinMaterial).opacity(opacity) }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: isAnchored
                            ? [.cyan.opacity(0.75), .white.opacity(0.15), .blue.opacity(0.55)]
                            : [.white.opacity(0.45), .white.opacity(0.06), .white.opacity(0.2)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: isAnchored ? 1.5 : 1
                )
                .allowsHitTesting(false)
            }
            .shadow(color: isAnchored ? .cyan.opacity(0.22) : .black.opacity(0.35), radius: 24, y: 14)
    }
}

struct ParallaxEffect: ViewModifier {
    @Environment(SpatialState.self) private var spatial
    @Environment(MotionEngine.self) private var motion
    private let strength: CGFloat
    init(strength: CGFloat = 1) { self.strength = strength }

    func body(content: Content) -> some View {
        let amount = spatial.parallaxEnabled ? CGFloat(spatial.parallaxSensitivity) * strength : 0
        let roll = motion.rollOffset * amount
        let pitch = motion.pitchOffset * amount
        content
            .rotation3DEffect(.degrees(Double(roll) * 6), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .rotation3DEffect(.degrees(Double(-pitch) * 6), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
            .offset(x: roll * 12, y: pitch * 12)
    }
}

struct GlassWindowModifier: ViewModifier {
    @Environment(SpatialState.self) private var spatial
    @Environment(MotionEngine.self) private var motion
    let app: SpatialAppID
    let bounds: CGSize

    @GestureState private var bottomBarDragTranslation: CGSize = .zero
    @GestureState private var resizeTranslation: CGSize = .zero
    @GestureState private var pinchScaleRatio: CGFloat = 1.0
    @State private var handDragBase: CGSize?

    func body(content: Content) -> some View {
        let stored = spatial.geometry(for: app, in: bounds)
        let anchor = spatial.anchor(for: app)
        let isAnchored = spatial.isAnchored(app)

        let effectiveScale = min(max(0.5, stored.scale * CGFloat(spatial.windowDepthScale) * pinchScaleRatio), 1.8)
        let baseWidth = max(240, stored.width + resizeTranslation.width)
        let baseHeight = max(210, stored.height + resizeTranslation.height)

        let projection = computeWorldProjection(
            anchor: anchor,
            isAnchored: isAnchored,
            stored: stored,
            extraDrag: bottomBarDragTranslation
        )

        VStack(spacing: 6) {
            VStack(spacing: 0) {
                titleBar(isAnchored: isAnchored, anchor: anchor)
                Divider().overlay(.white.opacity(0.15))
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                footerControls(currentScale: stored.scale, isAnchored: isAnchored)
            }
            .frame(width: baseWidth, height: baseHeight)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .modifier(GlassSurface(opacity: spatial.windowOpacity, isAnchored: isAnchored))

            bottomSpatialBar(isAnchored: isAnchored, anchor: anchor, stored: stored)
        }
        .scaleEffect(effectiveScale)
        .rotation3DEffect(
            .degrees(projection.perspectiveYawDeg),
            axis: (x: 0, y: 1, z: 0),
            perspective: 0.45
        )
        .rotation3DEffect(
            .degrees(projection.perspectivePitchDeg),
            axis: (x: 1, y: 0, z: 0),
            perspective: 0.45
        )
        .modifier(ParallaxEffect(strength: isAnchored ? 0.15 : 0.8))
        .offset(x: projection.offsetX, y: projection.offsetY)
        .opacity(projection.visibilityAlpha)
        .allowsHitTesting(projection.visibilityAlpha > 0.15)
        .gesture(
            MagnificationGesture()
                .updating($pinchScaleRatio) { value, state, _ in
                    state = value
                }
                .onEnded { value in
                    spatial.setScale(stored.scale * value, for: app, in: bounds)
                    Haptics.tap()
                }
        )
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .onTapGesture {
            spatial.activate(app)
        }
    }

    private struct WorldProjectionResult {
        var offsetX: CGFloat
        var offsetY: CGFloat
        var perspectiveYawDeg: Double
        var perspectivePitchDeg: Double
        var visibilityAlpha: Double
    }

    private func computeWorldProjection(
        anchor: SpatialWorldAnchor?,
        isAnchored: Bool,
        stored: SpatialWindowGeometry,
        extraDrag: CGSize
    ) -> WorldProjectionResult {
        guard isAnchored, let anchor else {
            return WorldProjectionResult(
                offsetX: stored.x + extraDrag.width,
                offsetY: stored.y + extraDrag.height,
                perspectiveYawDeg: 0,
                perspectivePitchDeg: 0,
                visibilityAlpha: 1.0
            )
        }

        let deltaYaw = MotionEngine.normalizeAngle(motion.worldYaw - anchor.yaw)
        let deltaPitch = motion.worldPitch - anchor.pitch

        let pixelsPerRadianX = bounds.width / CGFloat(SpatialState.horizontalFOV)
        let pixelsPerRadianY = bounds.height / CGFloat(SpatialState.verticalFOV)

        let clampedYaw = max(-0.95, min(0.95, deltaYaw))
        let overflowYaw = deltaYaw - clampedYaw
        let projectedX = (CGFloat(tan(clampedYaw)) + CGFloat(overflowYaw) * 1.8) * pixelsPerRadianX

        let clampedPitch = max(-0.9, min(0.9, deltaPitch))
        let overflowPitch = deltaPitch - clampedPitch
        let projectedY = (CGFloat(tan(clampedPitch)) + CGFloat(overflowPitch) * 1.6) * pixelsPerRadianY

        let absAngle = hypot(deltaYaw, deltaPitch)
        let fadeStart = 1.05
        let fadeEnd = 1.42
        let alpha: Double
        if absAngle <= fadeStart {
            alpha = 1.0
        } else if absAngle >= fadeEnd {
            alpha = 0.0
        } else {
            alpha = 1.0 - (absAngle - fadeStart) / (fadeEnd - fadeStart)
        }

        let yawDeg = max(-28, min(28, deltaYaw * 180.0 / .pi * 0.35))
        let pitchDeg = max(-22, min(22, -deltaPitch * 180.0 / .pi * 0.35))

        return WorldProjectionResult(
            offsetX: projectedX + extraDrag.width,
            offsetY: projectedY + extraDrag.height,
            perspectiveYawDeg: yawDeg,
            perspectivePitchDeg: pitchDeg,
            visibilityAlpha: alpha
        )
    }

    private func titleBar(isAnchored: Bool, anchor: SpatialWorldAnchor?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: app.symbol)
                .foregroundStyle(app.tint)
            Text(app.title)
                .font(.headline)
                .lineLimit(1)

            if isAnchored, let anchor {
                let dir = motion.cardinalDirection(forWorldYaw: anchor.yaw)
                HStack(spacing: 3) {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9, weight: .bold))
                    Text(dir)
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                }
                .foregroundStyle(.cyan)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(.cyan.opacity(0.18), in: Capsule())
            }

            Spacer(minLength: 4)

            barButton(
                isAnchored ? "pin.fill" : "pin",
                label: isAnchored ? "Unanchor Window" : "Anchor in Space",
                tint: isAnchored ? .cyan : .white,
                activeBackground: isAnchored
            ) {
                spatial.togglePin(for: app, currentYaw: motion.worldYaw, currentPitch: motion.worldPitch, in: bounds)
            }

            barButton("minus.magnifyingglass", label: "Zoom Out") {
                spatial.adjustScale(by: -0.12, for: app, in: bounds)
            }

            barButton("plus.magnifyingglass", label: "Zoom In") {
                spatial.adjustScale(by: 0.12, for: app, in: bounds)
            }

            barButton("arrow.up.left.and.arrow.down.right", label: "Maximize") {
                maximize()
            }

            barButton("minus", label: "Minimize") {
                spatial.minimize(app)
            }

            if app != .launcher {
                barButton("xmark", label: "Close", tint: .white) {
                    spatial.close(app)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private func footerControls(currentScale: CGFloat, isAnchored: Bool) -> some View {
        HStack(spacing: 8) {
            Button {
                Haptics.tap()
                withAnimation(.spring(duration: 0.3)) {
                    spatial.setScale(1.0, for: app, in: bounds)
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "viewfinder")
                        .font(.system(size: 10, weight: .semibold))
                    Text("\(Int(round(currentScale * 100)))%")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                .foregroundStyle(.white.opacity(0.75))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.white.opacity(0.08), in: Capsule())
            }
            .buttonStyle(SpatialPressStyle())
            .handTap {
                withAnimation(.spring(duration: 0.3)) {
                    spatial.setScale(1.0, for: app, in: bounds)
                }
            }

            if isAnchored {
                Text("مثبّت بالمكان • اسحب الشريط السفلي للتحريك")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.cyan.opacity(0.85))
                    .lineLimit(1)
            }

            Spacer()

            Image(systemName: "arrow.down.right.and.arrow.up.left")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 34, height: 26)
                .background(.white.opacity(0.08), in: Capsule())
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .updating($resizeTranslation) { value, state, _ in state = value.translation }
                        .onEnded { value in
                            var frame = spatial.geometry(for: app, in: bounds)
                            frame.width += value.translation.width
                            frame.height += value.translation.height
                            spatial.setGeometry(frame, for: app, in: bounds)
                            Haptics.tap()
                        }
                )
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
        .padding(.top, 2)
    }

    private func bottomSpatialBar(isAnchored: Bool, anchor: SpatialWorldAnchor?, stored: SpatialWindowGeometry) -> some View {
        HStack(spacing: 10) {
            if app != .launcher {
                Button {
                    Haptics.heavy()
                    withAnimation(.spring(duration: 0.3)) {
                        spatial.close(app)
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 24, height: 24)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 0.8))
                }
                .buttonStyle(SpatialPressStyle())
                .handTap { spatial.close(app) }
            }

            Capsule()
                .fill(isAnchored ? Color.cyan.opacity(0.88) : Color.white.opacity(0.75))
                .frame(width: 112, height: 7)
                .padding(.vertical, 9)
                .padding(.horizontal, 14)
                .background(.ultraThinMaterial.opacity(0.65), in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(isAnchored ? Color.cyan.opacity(0.5) : Color.white.opacity(0.25), lineWidth: 0.8)
                )
                .shadow(color: isAnchored ? .cyan.opacity(0.4) : .black.opacity(0.3), radius: 8, y: 3)
                .contentShape(Rectangle())
                .gesture(bottomBarDragGesture(isAnchored: isAnchored, anchor: anchor, stored: stored))
                .handTarget(onDrag: { _, translation, _ in
                    applyHandDrag(translation: translation, isAnchored: isAnchored, anchor: anchor, stored: stored)
                }, onDragEnd: {
                    handDragBase = nil
                    Haptics.tap()
                })
        }
    }

    private func bottomBarDragGesture(isAnchored: Bool, anchor: SpatialWorldAnchor?, stored: SpatialWindowGeometry) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .updating($bottomBarDragTranslation) { value, state, _ in
                state = value.translation
            }
            .onEnded { value in
                if isAnchored, let anchor {
                    let deltaYaw = -Double(value.translation.width / max(1, bounds.width)) * SpatialState.horizontalFOV
                    let deltaPitch = -Double(value.translation.height / max(1, bounds.height)) * SpatialState.verticalFOV
                    spatial.updateAnchorPosition(
                        for: app,
                        newYaw: anchor.yaw + deltaYaw,
                        newPitch: anchor.pitch + deltaPitch
                    )
                } else {
                    var frame = stored
                    frame.x += value.translation.width
                    frame.y += value.translation.height
                    spatial.setGeometry(frame, for: app, in: bounds)
                }
                Haptics.tap()
            }
    }

    private func applyHandDrag(translation: CGSize, isAnchored: Bool, anchor: SpatialWorldAnchor?, stored: SpatialWindowGeometry) {
        if isAnchored, let anchor {
            let base = handDragBase ?? CGSize(width: CGFloat(anchor.yaw), height: CGFloat(anchor.pitch))
            handDragBase = base
            let deltaYaw = -Double(translation.width / max(1, bounds.width)) * SpatialState.horizontalFOV
            let deltaPitch = -Double(translation.height / max(1, bounds.height)) * SpatialState.verticalFOV
            spatial.updateAnchorPosition(
                for: app,
                newYaw: Double(base.width) + deltaYaw,
                newPitch: Double(base.height) + deltaPitch
            )
        } else {
            let base = handDragBase ?? CGSize(width: stored.x, height: stored.y)
            handDragBase = base
            var frame = stored
            frame.x = base.width + translation.width
            frame.y = base.height + translation.height
            spatial.setGeometry(frame, for: app, in: bounds)
        }
    }

    private func maximize() {
        var frame = spatial.geometry(for: app, in: bounds)
        if frame.width < bounds.width * 0.90 || frame.height < bounds.height * 0.84 {
            frame = .init(x: 0, y: 0, width: max(260, bounds.width - 14), height: max(220, bounds.height - 46), scale: 1.0)
        } else {
            frame = .initial(in: bounds)
        }
        spatial.setGeometry(frame, for: app, in: bounds)
        spatial.activate(app)
    }

    private func barButton(
        _ symbol: String,
        label: String,
        tint: Color = .white,
        activeBackground: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.tap()
            withAnimation(.spring(duration: 0.3), action)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(
                    activeBackground ? Color.cyan.opacity(0.28) : Color.white.opacity(0.12),
                    in: Circle()
                )
        }
        .buttonStyle(SpatialPressStyle())
        .accessibilityLabel(label)
        .handTap(action)
    }
}

struct SpatialPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .brightness(configuration.isPressed ? 0.15 : 0)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

extension View {
    func spatialWindow(_ app: SpatialAppID, bounds: CGSize) -> some View {
        modifier(GlassWindowModifier(app: app, bounds: bounds))
    }
}
