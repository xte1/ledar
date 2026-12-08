import SwiftUI

struct SpatialControlCenterView: View {
    @Environment(SpatialState.self) private var spatial
    private let onClose: () -> Void

    private let columns = [GridItem(.flexible()), GridItem(.flexible())]

    init(onClose: @escaping () -> Void) {
        self.onClose = onClose
    }

    var body: some View {
        @Bindable var spatial = spatial

        VStack(spacing: 0) {
            HStack {
                Text("Control Center").font(.title3.bold())
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill").font(.title2)
                }
                .accessibilityLabel("Close Control Center")
                .handTap(onClose)
            }
            .padding([.horizontal, .top], 20)
            .padding(.bottom, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(SpatialEnvironment.allCases) { environment in
                            environmentButton(environment)
                        }
                    }

                    VStack(spacing: 10) {
                        toggle("Hand tracking", isOn: $spatial.handTrackingEnabled)
                        toggle("Hold still to click", isOn: $spatial.dwellClickEnabled)
                        toggle("Camera passthrough", isOn: $spatial.isPassthroughOn)
                        toggle("3D World Anchoring (360°)", isOn: $spatial.worldAnchoringEnabled)
                        toggle("Parallax", isOn: $spatial.parallaxEnabled)
                        toggle("Spatial reticle", isOn: $spatial.showReticle)
                        toggle("Haptics", isOn: $spatial.hapticsEnabled)
                    }

                    slider("Pointer reach", value: $spatial.handReach, range: 1.0...2.0)
                    slider("Pinch sensitivity", value: $spatial.pinchSensitivity, range: 0.25...0.6)
                    slider("Parallax sensitivity", value: $spatial.parallaxSensitivity, range: 0.2...2.0)
                        .disabled(!spatial.parallaxEnabled)
                    slider("Window depth", value: $spatial.windowDepthScale, range: 0.5...1.5)
                    slider("Window opacity", value: $spatial.windowOpacity, range: 0.35...1.0)

                    Button {
                        Haptics.heavy()
                        withAnimation(.spring) { spatial.recenter() }
                    } label: {
                        Label("Recenter Spatial View", systemImage: "scope")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .handTap { spatial.recenter() }

                    Button(role: .destructive) {
                        Haptics.heavy()
                        withAnimation(.spring) { spatial.resetAllSettings() }
                    } label: {
                        Label("Reset Defaults", systemImage: "arrow.counterclockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .handTap { spatial.resetAllSettings() }
                }
                .padding([.horizontal, .bottom], 20)
            }
            .handClipping()
        }
        .frame(maxWidth: 420, maxHeight: 620)
        .modifier(GlassSurface())
        // Swallows pinches on empty space so they do not close the panel.
        .handTap {}
    }

    private func environmentButton(_ environment: SpatialEnvironment) -> some View {
        let isSelected = spatial.environmentMode == environment
        return Button {
            Haptics.tap()
            spatial.select(environment)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: environment.symbol).font(.title3)
                Text(environment.title).font(.caption).lineLimit(1)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(isSelected ? Color.blue.opacity(0.65) : Color.white.opacity(0.1),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(SpatialPressStyle())
        .handTap { spatial.select(environment) }
    }

    private func toggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .handTap { isOn.wrappedValue.toggle() }
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(value.wrappedValue, format: .number.precision(.fractionLength(2)))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
                .accessibilityLabel(title)
                .handSlider(value, in: range)
        }
    }
}
