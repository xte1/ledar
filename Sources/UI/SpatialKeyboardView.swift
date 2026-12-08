import Observation
import SwiftUI

/// The text field currently being edited with the in-app keyboard.
@MainActor
@Observable
final class KeyboardController {
    private(set) var isVisible = false
    private(set) var text = ""
    private(set) var title = ""

    @ObservationIgnored private var onChange: (String) -> Void = { _ in }
    @ObservationIgnored private var onSubmit: () -> Void = {}

    func show(title: String, text: String,
              onChange: @escaping (String) -> Void,
              onSubmit: @escaping () -> Void) {
        self.title = title
        self.text = text
        self.onChange = onChange
        self.onSubmit = onSubmit
        isVisible = true
    }

    func insert(_ value: String) {
        text += value
        onChange(text)
    }

    func deleteBackward() {
        guard !text.isEmpty else { return }
        text.removeLast()
        onChange(text)
    }

    func submit() {
        isVisible = false
        onSubmit()
    }

    func hide() {
        isVisible = false
    }
}

/// A text field that opens the in-app keyboard when tapped or pinched.
struct SpatialField: View {
    @Environment(KeyboardController.self) private var keyboard
    private let placeholder: String
    @Binding private var text: String
    private let onSubmit: () -> Void

    init(_ placeholder: String, text: Binding<String>, onSubmit: @escaping () -> Void) {
        self.placeholder = placeholder
        _text = text
        self.onSubmit = onSubmit
    }

    var body: some View {
        Button(action: edit) {
            Text(text.isEmpty ? placeholder : text)
                .foregroundStyle(text.isEmpty ? Color.white.opacity(0.5) : Color.white)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(.white.opacity(0.12), in: Capsule())
        }
        .handTap(edit)
    }

    private func edit() {
        let binding = $text
        keyboard.show(title: placeholder, text: text,
                      onChange: { binding.wrappedValue = $0 },
                      onSubmit: onSubmit)
    }
}

private enum KeyboardLayout {
    case arabic, english, symbols

    var rows: [[String]] {
        switch self {
        case .arabic:
            return [["ض", "ص", "ث", "ق", "ف", "غ", "ع", "ه", "خ", "ح", "ج"],
                    ["ش", "س", "ي", "ب", "ل", "ا", "ت", "ن", "م", "ك", "ط"],
                    ["ذ", "ء", "ؤ", "ر", "ى", "ة", "و", "ز", "ظ", "د"],
                    ["أ", "إ", "آ", "ئ", "،", "؟"]]
        case .english:
            return [["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
                    ["a", "s", "d", "f", "g", "h", "j", "k", "l"],
                    ["z", "x", "c", "v", "b", "n", "m"]]
        case .symbols:
            return [["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
                    ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""],
                    [".", ",", "?", "!", "'", "#", "%", "+", "=", "_"]]
        }
    }
}

struct SpatialKeyboardView: View {
    @Environment(KeyboardController.self) private var keyboard
    @State private var layout = KeyboardLayout.arabic

    var body: some View {
        VStack(spacing: 6) {
            Text(keyboard.text.isEmpty ? keyboard.title : keyboard.text)
                .font(.title3)
                .lineLimit(2)
                .truncationMode(.head)
                .opacity(keyboard.text.isEmpty ? 0.5 : 1)
                .frame(maxWidth: .infinity, minHeight: 34)

            ForEach(layout.rows, id: \.self) { row in
                HStack(spacing: 3) {
                    ForEach(row, id: \.self) { key in
                        KeyCap(label: key) { keyboard.insert(key) }
                    }
                }
                // Arabic rows run right to left, as on the system keyboard.
                .environment(\.layoutDirection, layout == .arabic ? .rightToLeft : .leftToRight)
            }

            HStack(spacing: 4) {
                KeyCap(label: "عربي") { layout = .arabic }
                KeyCap(label: "EN") { layout = .english }
                KeyCap(label: "123") { layout = .symbols }
                KeyCap(label: "␣") { keyboard.insert(" ") }
                KeyCap(label: "⌫") { keyboard.deleteBackward() }
                KeyCap(label: "⏎") { keyboard.submit() }
                KeyCap(label: "✕") { keyboard.hide() }
            }
        }
        .padding(8)
        .frame(maxWidth: 700)
        .modifier(GlassSurface(cornerRadius: 24))
        .handTap {}
    }
}

private struct KeyCap: View {
    @Environment(HandInputController.self) private var hand
    @State private var frame: CGRect = .zero
    let label: String
    let action: () -> Void

    var body: some View {
        let isHovered = hand.hoverFrame == frame

        Button(action: press) {
            Text(label)
                .font(.system(size: 18, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 40, maxHeight: 54)
                .background(isHovered ? Color.blue.opacity(0.8) : Color.white.opacity(0.14),
                            in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(SpatialPressStyle())
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { newFrame in
            frame = newFrame
        }
        .handTap(press)
    }

    private func press() {
        Haptics.tap()
        action()
    }
}
