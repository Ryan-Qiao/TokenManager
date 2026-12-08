import SwiftUI

struct HeatmapView: View {
    let cells: [HeatmapCell]
    let accentColor: Color
    var granularity: HeatmapGranularity = .daily

    @State private var hoveredCell: HeatmapCell?
    @State private var hoveredCol: Int?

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

    private var weeklyTotals: [Int64] {
        var totals = Array(repeating: Int64(0), count: cols)
        for cell in cells where cell.col >= 0 && cell.col < cols {
            totals[cell.col] += cell.tokens
        }
        return totals
    }

    private var cumulativeTotals: [Int64] {
        var running: Int64 = 0
        return weeklyTotals.map { w in
            running += w
            return running
        }
    }

    var body: some View {
        let weekSums = weeklyTotals
        let cumSums = cumulativeTotals
        let maxWeek = max(1, weekSums.max() ?? 1)
        let maxCum = max(1, cumSums.last ?? 1)

        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let rawSize = (geo.size.width - CGFloat(cols - 1) * spacing) / CGFloat(cols)
                let cellSize = min(maxCellSize, max(10, rawSize))
                let colStep = (geo.size.width - cellSize) / CGFloat(max(1, cols - 1))
                let gridHeight = CGFloat(rows) * cellSize + CGFloat(rows - 1) * spacing

                Canvas { context, _ in
                    switch granularity {
                    case .daily:
                        for cell in cells {
                            let x = CGFloat(cell.col) * colStep
                            let y = CGFloat(cell.row) * (cellSize + spacing)
                            let rect = CGRect(x: x, y: y, width: cellSize, height: cellSize)
                            let path = Path(roundedRect: rect, cornerRadius: 3)
                            context.fill(path, with: .color(color(for: cell.level)))
                            if hoveredCell?.id == cell.id {
                                context.stroke(path, with: .color(.white.opacity(0.88)), lineWidth: 1)
                            }
                        }

                    case .weekly:
                        for col in 0..<cols {
                            let total = weekSums[col]
                            let litCount: Int = total <= 0
                                ? 0
                                : max(1, min(rows, Int(ceil(Double(total) / Double(maxWeek) * Double(rows)))))
                            let isHovered = hoveredCol == col

                            for row in 0..<rows {
                                let fromBottom = (rows - 1) - row
                                let isLit = fromBottom < litCount
                                let x = CGFloat(col) * colStep
                                let y = CGFloat(row) * (cellSize + spacing)
                                let rect = CGRect(x: x, y: y, width: cellSize, height: cellSize)
                                let path = Path(roundedRect: rect, cornerRadius: 3)
                                if isLit {
                                    let intensity = min(4, max(1, Int(ceil(Double(fromBottom + 1) / Double(rows) * 4.0))))
                                    context.fill(path, with: .color(color(for: intensity)))
                                } else {
                                    context.fill(path, with: .color(Color.white.opacity(0.045)))
                                }
                                if isHovered && isLit {
                                    context.stroke(path, with: .color(.white.opacity(0.8)), lineWidth: 0.9)
                                }
                            }
                        }

                    case .cumulative:
                        for col in 0..<cols {
                            let total = cumSums[col]
                            let litCount: Int = total <= 0
                                ? 0
                                : max(1, min(rows, Int(ceil(Double(total) / Double(maxCum) * Double(rows)))))
                            let isHovered = hoveredCol == col

                            for row in 0..<rows {
                                let fromBottom = (rows - 1) - row
                                let isLit = fromBottom < litCount
                                let x = CGFloat(col) * colStep
                                let y = CGFloat(row) * (cellSize + spacing)
                                let rect = CGRect(x: x, y: y, width: cellSize, height: cellSize)
                                let path = Path(roundedRect: rect, cornerRadius: 3)
                                if isLit {
                                    // Top edge of cumulative curve glows brightest
                                    let isCap = (fromBottom == litCount - 1)
                                    context.fill(path, with: .color(isCap ? accentColor.opacity(0.95) : accentColor.opacity(0.36)))
                                } else {
                                    context.fill(path, with: .color(Color.white.opacity(0.04)))
                                }
                                if isHovered && isLit {
                                    context.stroke(path, with: .color(.white.opacity(0.8)), lineWidth: 0.9)
                                }
                            }
                        }
                    }
                }
                .frame(width: geo.size.width, height: gridHeight)
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        let col = Int((location.x + (colStep - cellSize) / 2) / colStep)
                        let row = Int(location.y / (cellSize + spacing))
                        if col >= 0, col < cols {
                            hoveredCol = col
                            if row >= 0, row < rows {
                                hoveredCell = cells.first { $0.col == col && $0.row == row }
                            } else {
                                hoveredCell = nil
                            }
                        } else {
                            hoveredCol = nil
                            hoveredCell = nil
                        }
                    case .ended:
                        hoveredCol = nil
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

            if let tooltip = hoverSummary(weekSums: weekSums, cumSums: cumSums) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(accentColor.opacity(0.9))
                        .frame(width: 7, height: 7)
                    Text(tooltip)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.8))
                }
                .transition(.opacity)
            }
        }
    }

    private func hoverSummary(weekSums: [Int64], cumSums: [Int64]) -> String? {
        switch granularity {
        case .daily:
            guard let hoveredCell else { return nil }
            return "\(hoveredCell.dateLabel) · \(TokenFormatter.formatTokens(hoveredCell.tokens)) Tokens"
        case .weekly:
            guard let col = hoveredCol, col < weekSums.count else { return nil }
            let startLabel = cells.first { $0.col == col && $0.row == 0 }?.dateLabel ?? "第\(col + 1)周"
            return "\(startLabel)起当周 · 合计 \(TokenFormatter.formatTokens(weekSums[col])) Tokens"
        case .cumulative:
            guard let col = hoveredCol, col < cumSums.count else { return nil }
            let endLabel = cells.first { $0.col == col && $0.row == rows - 1 }?.dateLabel ?? "第\(col + 1)周"
            return "截至 \(endLabel) · 累计 \(TokenFormatter.formatTokens(cumSums[col])) Tokens"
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
