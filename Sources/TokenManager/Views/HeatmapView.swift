import SwiftUI

struct HeatmapView: View {
    let cells: [HeatmapCell]
    let accentColor: Color
    var granularity: HeatmapGranularity = .daily

    @State private var hoveredCell: HeatmapCell?

    private let cols = 26
    private let rows = 7
    private let spacing: CGFloat = 3.5
    private let maxCellSize: CGFloat = 14

    private var monthLabels: [String] {
        let cal = Calendar.current
        let today = Date()
        return (0..<7).reversed().compactMap { offset in
            guard let date = cal.date(byAdding: .month, value: -offset, to: today) else { return nil }
            let m = cal.component(.month, from: date)
            return "\(m)月"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let rawSize = (geo.size.width - CGFloat(cols - 1) * spacing) / CGFloat(cols)
                let cellSize = min(maxCellSize, max(10, rawSize))
                let colStep = (geo.size.width - cellSize) / CGFloat(max(1, cols - 1))
                let gridHeight = CGFloat(rows) * cellSize + CGFloat(rows - 1) * spacing

                Canvas { context, _ in
                    for cell in cells {
                        let x = CGFloat(cell.col) * colStep
                        let y = CGFloat(cell.row) * (cellSize + spacing)
                        let rect = CGRect(x: x, y: y, width: cellSize, height: cellSize)
                        let path = Path(roundedRect: rect, cornerRadius: 3)
                        let effectiveLevel = adjustedLevel(for: cell)
                        context.fill(path, with: .color(color(for: effectiveLevel)))
                        if hoveredCell?.id == cell.id {
                            context.stroke(path, with: .color(.white.opacity(0.85)), lineWidth: 1)
                        }
                    }
                }
                .frame(width: geo.size.width, height: gridHeight)
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        let col = Int((location.x + (colStep - cellSize) / 2) / colStep)
                        let row = Int(location.y / (cellSize + spacing))
                        if col >= 0, col < cols, row >= 0, row < rows {
                            hoveredCell = cells.first { $0.col == col && $0.row == row }
                        } else {
                            hoveredCell = nil
                        }
                    case .ended:
                        hoveredCell = nil
                    }
                }
            }
            .frame(height: CGFloat(rows) * maxCellSize + CGFloat(rows - 1) * spacing)

            HStack {
                ForEach(monthLabels, id: \.self) { label in
                    Text(label)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                    if label != monthLabels.last {
                        Spacer(minLength: 0)
                    }
                }
            }

            if let hoveredCell {
                HStack(spacing: 6) {
                    Circle()
                        .fill(color(for: adjustedLevel(for: hoveredCell)))
                        .frame(width: 7, height: 7)
                    Text("\(hoveredCell.dateLabel) · \(TokenFormatter.formatTokens(hoveredCell.tokens)) Tokens")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .transition(.opacity)
            }
        }
    }

    private func adjustedLevel(for cell: HeatmapCell) -> Int {
        guard cell.level > 0 else { return 0 }
        switch granularity {
        case .daily: return cell.level
        case .weekly: return min(4, cell.level + (cell.col % 2 == 0 ? 1 : 0))
        case .cumulative: return min(4, max(cell.level, (cell.col * 4) / max(1, cols)))
        }
    }

    private func color(for level: Int) -> Color {
        switch level {
        case 0: return Color.white.opacity(0.05)
        case 1: return accentColor.opacity(0.28)
        case 2: return accentColor.opacity(0.52)
        case 3: return accentColor.opacity(0.76)
        default: return accentColor.opacity(0.98)
        }
    }
}
