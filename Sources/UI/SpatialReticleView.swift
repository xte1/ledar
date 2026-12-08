import SwiftUI

struct SpatialReticleView: View {
    @Environment(MotionEngine.self) private var motion
    @Environment(HandInputController.self) private var hand
    let focusPoint: CGPoint?
    let pulseID: UUID

    init(focusPoint: CGPoint?, pulseID: UUID) {
        self.focusPoint = focusPoint
        self.pulseID = pulseID
    }

    var body: some View {
        GeometryReader { proxy in
            let resting = CGPoint(x: proxy.size.width / 2 + motion.rollOffset * proxy.size.width * 0.35,
                                  y: proxy.size.height / 2 + motion.pitchOffset * proxy.size.height * 0.25)
            let isFocused = focusPoint != nil || hand.isPinching

            if let hover = hand.hoverFrame {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.yellow, lineWidth: 3)
                    .frame(width: hover.width + 6, height: hover.height + 6)
                    .position(x: hover.midX, y: hover.midY)
            }

            if let cursorPos = hand.cursor {
                ZStack {
                    Circle()
                        .trim(from: 0, to: hand.dwellProgress)
                        .stroke(Color.yellow, lineWidth: 5)
                        .rotationEffect(.degrees(-90))
                        .frame(width: 48, height: 48)
                    Circle()
                        .stroke(hand.isLiDARActive ? Color.cyan : Color.white.opacity(isFocused ? 0.95 : 0.6), lineWidth: 1.8)
                        .frame(width: isFocused ? 40 : 26, height: isFocused ? 40 : 26)
                    Circle()
                        .fill(hand.isPinching ? Color.green : Color.white.opacity(0.9))
                        .frame(width: hand.isPinching ? 18 : 7, height: hand.isPinching ? 18 : 7)

                    VStack(spacing: 2) {
                        if let meters = hand.handDistanceMeters {
                            Text(String(format: "%@ %.2fm", hand.isLiDARActive ? "LiDAR" : "Cam", meters))
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                        }
                        if hand.activeGesture != .none {
                            Text(gestureLabel(hand.activeGesture))
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundStyle(.yellow)
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.65), in: Capsule())
                    .offset(y: 34)
                }
                .shadow(color: .cyan.opacity(0.8), radius: isFocused ? 10 : 4)
                .position(cursorPos)
            } else {
                ZStack {
                    Circle()
                        .stroke(.white.opacity(isFocused ? 0.95 : 0.5), lineWidth: 1.5)
                        .frame(width: isFocused ? 38 : 24, height: isFocused ? 38 : 24)
                    Circle()
                        .fill(.white.opacity(0.85))
                        .frame(width: 6, height: 6)
                }
                .shadow(color: .cyan.opacity(0.8), radius: isFocused ? 10 : 4)
                .position(focusPoint ?? resting)
                .animation(.spring(duration: 0.3), value: pulseID)
                .animation(hand.cursor == nil ? .spring(duration: 0.3) : nil, value: isFocused)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func gestureLabel(_ gesture: HandGestureType) -> String {
        switch gesture {
        case .none: return ""
        case .openPalm: return "Open Palm"
        case .point: return "Point"
        case .pinch: return "Pinch"
        case .fist: return "Fist"
        case .swipeLeft: return "Swipe ←"
        case .swipeRight: return "Swipe →"
        }
    }
}
