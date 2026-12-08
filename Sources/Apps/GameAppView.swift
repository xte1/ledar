import SwiftUI

struct GameAppView: View {
    @State private var board = Array(repeating: "", count: 9)

    private static let lines = [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6],
                                [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6]]

    private var winner: String? {
        for line in Self.lines {
            let mark = board[line[0]]
            if !mark.isEmpty && line.allSatisfy({ board[$0] == mark }) { return mark }
        }
        return nil
    }

    private var status: String {
        if let winner { return winner == "X" ? "You win!" : "Computer wins" }
        return board.contains("") ? "Your turn (X)" : "Draw"
    }

    var body: some View {
        VStack(spacing: 8) {
            Text(status).font(.title3.bold())
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { column in
                        let index = row * 3 + column
                        PadButton(board[index]) { play(index) }
                    }
                }
            }
            PadButton("New game") { board = Array(repeating: "", count: 9) }
                .frame(height: 40)
        }
        .padding(14)
    }

    private func play(_ index: Int) {
        guard board[index].isEmpty, winner == nil else { return }
        board[index] = "X"
        guard winner == nil else { return }
        // Win if possible, otherwise block, otherwise take the best free cell.
        let free = [4, 0, 2, 6, 8, 1, 3, 5, 7].filter { board[$0].isEmpty }
        if let move = completing("O", in: free) ?? completing("X", in: free) ?? free.first {
            board[move] = "O"
        }
    }

    private func completing(_ mark: String, in free: [Int]) -> Int? {
        free.first { cell in
            Self.lines.contains { line in
                line.contains(cell) && line.filter { board[$0] == mark }.count == 2
            }
        }
    }
}
