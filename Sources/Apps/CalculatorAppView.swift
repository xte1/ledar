import SwiftUI

private struct Calculator {
    var display = "0"
    private var stored: Double?
    private var operation: String?
    private var startsNewNumber = true

    private var value: Double { Double(display) ?? 0 }

    mutating func press(_ key: String) {
        switch key {
        case "0"..."9":
            if startsNewNumber || display == "0" {
                display = key
            } else if display.count < 15 {
                display += key
            }
            startsNewNumber = false
        case ".":
            if startsNewNumber {
                display = "0."
                startsNewNumber = false
            } else if !display.contains(".") {
                display += "."
            }
        case "C":
            self = Calculator()
        case "±":
            show(-value)
        case "%":
            show(value / 100)
        case "=":
            evaluate()
            operation = nil
            stored = nil
        default:
            if !startsNewNumber { evaluate() }
            stored = value
            operation = key
            startsNewNumber = true
        }
    }

    private mutating func evaluate() {
        guard let stored, let operation else { return }
        switch operation {
        case "+": show(stored + value)
        case "−": show(stored - value)
        case "×": show(stored * value)
        case "÷": show(stored / value)
        default: break
        }
        startsNewNumber = true
    }

    private mutating func show(_ number: Double) {
        guard number.isFinite else {
            display = "Error"
            return
        }
        if number == number.rounded() && abs(number) < 1e15 {
            display = String(Int(number))
        } else {
            display = String(number)
        }
    }
}

struct CalculatorAppView: View {
    @State private var calculator = Calculator()

    private let rows = [["C", "±", "%", "÷"],
                        ["7", "8", "9", "×"],
                        ["4", "5", "6", "−"],
                        ["1", "2", "3", "+"],
                        ["0", ".", "="]]

    var body: some View {
        VStack(spacing: 6) {
            Text(calculator.display)
                .font(.system(size: 40, weight: .light, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(maxWidth: .infinity, alignment: .trailing)

            ForEach(rows, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(row, id: \.self) { key in
                        PadButton(key, tint: "÷×−+=".contains(key) ? .orange.opacity(0.8) : .white.opacity(0.14)) {
                            calculator.press(key)
                        }
                    }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(12)
    }
}
