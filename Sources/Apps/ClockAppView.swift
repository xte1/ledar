import SwiftUI

struct ClockAppView: View {
    @State private var stopwatchStart: Date?
    @State private var stopwatchTotal: TimeInterval = 0
    @State private var timerEnd: Date?
    @State private var timerMinutes = 1

    var body: some View {
        ScrollView {
            TimelineView(.periodic(from: .now, by: 0.1)) { timeline in
                let now = timeline.date
                let elapsed = stopwatchTotal + (stopwatchStart.map { max(0, now.timeIntervalSince($0)) } ?? 0)
                let remaining = timerEnd.map { max(0, $0.timeIntervalSince(now)) } ?? Double(timerMinutes * 60)

                VStack(spacing: 12) {
                    Text(now, format: .dateTime.hour().minute().second())
                        .font(.system(size: 36, weight: .thin, design: .rounded))

                    Divider()
                    Text("Stopwatch").font(.headline)
                    Text(format(elapsed)).font(.title.monospacedDigit())
                    HStack(spacing: 8) {
                        PadButton(stopwatchStart == nil ? "Start" : "Stop") { toggleStopwatch() }
                        PadButton("Reset") {
                            stopwatchStart = nil
                            stopwatchTotal = 0
                        }
                    }
                    .frame(height: 40)

                    Divider()
                    Text("Timer").font(.headline)
                    Text(remaining == 0 ? "Done!" : format(remaining))
                        .font(.title.monospacedDigit())
                        .foregroundStyle(remaining == 0 ? Color.green : Color.white)
                    HStack(spacing: 8) {
                        PadButton("−1") { setTimer(timerMinutes - 1) }
                        PadButton(timerEnd == nil ? "Start" : "Cancel") {
                            timerEnd = timerEnd == nil ? Date().addingTimeInterval(Double(timerMinutes * 60)) : nil
                        }
                        PadButton("+1") { setTimer(timerMinutes + 1) }
                    }
                    .frame(height: 40)
                }
                .padding(16)
            }
        }
        .handClipping()
        .task(id: timerEnd) {
            guard let timerEnd else { return }
            try? await Task.sleep(for: .seconds(max(0, timerEnd.timeIntervalSinceNow)))
            if !Task.isCancelled { Haptics.heavy() }
        }
    }

    private func toggleStopwatch() {
        if let start = stopwatchStart {
            stopwatchTotal += Date().timeIntervalSince(start)
            stopwatchStart = nil
        } else {
            stopwatchStart = Date()
        }
    }

    private func setTimer(_ minutes: Int) {
        timerMinutes = max(1, min(180, minutes))
        timerEnd = nil
    }

    private func format(_ interval: TimeInterval) -> String {
        let tenths = Int(interval * 10)
        return String(format: "%02d:%02d.%d", tenths / 600, (tenths / 10) % 60, tenths % 10)
    }
}
