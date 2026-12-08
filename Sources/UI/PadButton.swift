import SwiftUI

/// A glass button that works with both touch and the hand cursor.
struct PadButton: View {
    private let title: String?
    private let symbol: String?
    private let tint: Color
    private let action: () -> Void

    init(_ title: String? = nil, symbol: String? = nil, tint: Color = .white.opacity(0.14),
         action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(action: press) {
            HStack(spacing: 4) {
                if let symbol { Image(systemName: symbol) }
                if let title { Text(title).lineLimit(1).minimumScaleFactor(0.5) }
            }
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 36, maxHeight: .infinity)
            .background(tint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(SpatialPressStyle())
        .handTap(press)
    }

    private func press() {
        Haptics.tap()
        action()
    }
}
