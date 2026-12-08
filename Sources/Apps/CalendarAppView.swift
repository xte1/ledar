import SwiftUI

struct CalendarAppView: View {
    @State private var monthOffset = 0

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    var body: some View {
        let month = calendar.date(byAdding: .month, value: monthOffset, to: Date()) ?? Date()
        let first = calendar.dateInterval(of: .month, for: month)?.start ?? month
        let dayCount = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        let blanks = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let today = calendar.component(.day, from: Date())

        ScrollView {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    PadButton(symbol: "chevron.backward") { monthOffset -= 1 }
                    PadButton("Today") { monthOffset = 0 }
                    PadButton(symbol: "chevron.forward") { monthOffset += 1 }
                }
                .frame(height: 38)

                Text(month, format: .dateTime.month(.wide).year()).font(.title2.bold())

                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(0..<7, id: \.self) { index in
                        Text(symbols[(index + calendar.firstWeekday - 1) % 7])
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                    ForEach(0..<(blanks + dayCount), id: \.self) { cell in
                        let day = cell - blanks + 1
                        Text(day > 0 ? "\(day)" : "")
                            .frame(width: 30, height: 30)
                            .background(monthOffset == 0 && day == today ? Color.red : Color.clear, in: Circle())
                    }
                }
            }
            .padding(12)
        }
        .handClipping()
    }
}
