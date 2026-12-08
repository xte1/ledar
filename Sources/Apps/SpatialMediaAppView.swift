import SwiftUI

private struct SpatialTrack: Identifiable {
    let id: Int
    let title: String
    let artist: String
    let duration: Double
    let symbol: String
    let colors: [Color]
}

/// A visual media showcase: playback is simulated and no audio is bundled.
struct SpatialMediaAppView: View {
    let isActive: Bool

    @State private var index = 0
    @State private var isPlaying = false
    @State private var progress = 0.0

    init(isActive: Bool) {
        self.isActive = isActive
    }

    private let tracks = [
        SpatialTrack(id: 0, title: "Aurora Drift", artist: "Northern Echoes", duration: 214,
                     symbol: "sparkles", colors: [.teal, .indigo]),
        SpatialTrack(id: 1, title: "Orbit Lounge", artist: "Cosmic Tapes", duration: 187,
                     symbol: "globe.europe.africa.fill", colors: [.purple, .black]),
        SpatialTrack(id: 2, title: "Glass Horizon", artist: "Studio Light", duration: 241,
                     symbol: "sun.horizon.fill", colors: [.orange, .pink])
    ]

    private var track: SpatialTrack { tracks[index] }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                artwork

                VStack(spacing: 2) {
                    Text(track.title).font(.title3.bold())
                    Text(track.artist).font(.subheadline).foregroundStyle(.secondary)
                }

                equalizer

                VStack(spacing: 2) {
                    Slider(value: $progress, in: 0...track.duration)
                        .accessibilityLabel("Playback position")
                        .handSlider($progress, in: 0...track.duration)
                    HStack {
                        Text(timeString(progress))
                        Spacer()
                        Text(timeString(track.duration))
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }

                controls
            }
            .padding(20)
        }
        .handClipping()
        .task(id: isPlaying) {
            guard isPlaying else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                if Task.isCancelled { break }
                progress += 0.25
                if progress >= track.duration {
                    change(by: 1)
                }
            }
        }
    }

    private var artwork: some View {
        RoundedRectangle(cornerRadius: 28, style: .continuous)
            .fill(LinearGradient(colors: track.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(height: 170)
            .overlay {
                Image(systemName: track.symbol)
                    .font(.system(size: 64))
                    .foregroundStyle(.white.opacity(0.9))
            }
            .shadow(color: track.colors[0].opacity(0.5), radius: 18, y: 10)
            .modifier(ParallaxEffect(strength: 0.6))
            .id(track.id)
            .transition(.scale(scale: 0.85).combined(with: .opacity))
    }

    private var equalizer: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPlaying || !isActive)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<18, id: \.self) { bar in
                    let wave = abs(sin(time * (2.0 + Double(bar % 5) * 0.7) + Double(bar)))
                    Capsule()
                        .fill(track.colors[0])
                        .frame(width: 6, height: isPlaying ? 6 + wave * 34 : 6)
                }
            }
            .frame(height: 42, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }

    private var controls: some View {
        HStack(spacing: 34) {
            control("backward.fill", label: "Previous track") { change(by: -1) }
            control(isPlaying ? "pause.fill" : "play.fill", label: isPlaying ? "Pause" : "Play", size: 34) {
                isPlaying.toggle()
            }
            control("forward.fill", label: "Next track") { change(by: 1) }
        }
    }

    private func control(_ symbol: String, label: String, size: CGFloat = 22,
                         action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: size))
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(.white.opacity(0.12), in: Circle())
        }
        .buttonStyle(SpatialPressStyle())
        .accessibilityLabel(label)
        .handTap(action)
    }

    private func change(by step: Int) {
        withAnimation(.spring) {
            index = (index + step + tracks.count) % tracks.count
            progress = 0
        }
    }

    private func timeString(_ seconds: Double) -> String {
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
