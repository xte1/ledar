import SwiftUI

private struct Stroke {
    var points: [CGPoint]
    let color: Color
}

struct DrawAppView: View {
    @State private var strokes: [Stroke] = []
    @State private var isDrawing = false
    @State private var color = Color.white
    @State private var size: CGSize = .zero

    private let colors: [Color] = [.white, .red, .orange, .green, .cyan, .purple]

    var body: some View {
        VStack(spacing: 6) {
            Canvas { context, _ in
                for stroke in strokes {
                    var path = Path()
                    path.addLines(stroke.points)
                    context.stroke(path, with: .color(stroke.color),
                                   style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                }
            }
            .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 18))
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .onGeometryChange(for: CGSize.self) { proxy in
                proxy.size
            } action: { newSize in
                size = newSize
            }
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { add($0.location) }
                .onEnded { _ in isDrawing = false })
            .handTarget(onDrag: { point, translation, frame in
                // The window may be scaled, so convert screen points to canvas points.
                let scale = max(0.1, frame.width / max(1, size.width))
                if !isDrawing {
                    add(CGPoint(x: (point.x - translation.width - frame.minX) / scale,
                                y: (point.y - translation.height - frame.minY) / scale))
                }
                add(CGPoint(x: (point.x - frame.minX) / scale, y: (point.y - frame.minY) / scale))
            }, onDragEnd: {
                isDrawing = false
            })
            .environment(\.layoutDirection, .leftToRight)

            HStack(spacing: 6) {
                ForEach(colors, id: \.self) { option in
                    PadButton(symbol: color == option ? "checkmark" : nil, tint: option.opacity(0.7)) {
                        color = option
                    }
                }
                PadButton(symbol: "arrow.uturn.backward") { _ = strokes.popLast() }
                PadButton(symbol: "trash") { strokes.removeAll() }
            }
            .frame(height: 38)
        }
        .padding(8)
    }

    private func add(_ point: CGPoint) {
        if isDrawing, !strokes.isEmpty {
            strokes[strokes.count - 1].points.append(point)
        } else {
            strokes.append(Stroke(points: [point], color: color))
            isDrawing = true
        }
    }
}
