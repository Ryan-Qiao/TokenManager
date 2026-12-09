import Foundation

public struct AggregatedMetrics: Sendable {
    public let dayTokens: Int64
    public let monthTokens: Int64
    public let totalTokens: Int64
    public let cost1dUSD: Double
    public let cost30dUSD: Double
    public let dailyCostSeries: [CostPoint]
    public let heatmapCells: [HeatmapCell]
}

public enum UsageAggregator {
    public static func dateKey(from date: Date) -> String {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    public static func parseISODate(_ raw: String) -> Date? {
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f1.date(from: raw) { return d }
        let f2 = ISO8601DateFormatter()
        f2.formatOptions = [.withInternetDateTime]
        return f2.date(from: raw)
    }

    public static func formatResetCountdown(resetTimestamp: TimeInterval, now: Date = Date()) -> (longText: String, shortText: String) {
        let remaining = Int(resetTimestamp - now.timeIntervalSince1970)
        if remaining <= 0 {
            return ("即将重置", "即将重置")
        }
        let days = remaining / 86400
        let hours = (remaining % 86400) / 3600
        let minutes = (remaining % 3600) / 60

        if days > 0 {
            return ("\(days)天\(hours)小时后重置", "\(days)天重置")
        } else if hours > 0 {
            return ("\(hours)小时\(minutes)分后重置", "\(hours)时重置")
        } else {
            return ("\(max(1, minutes))分钟后重置", "\(max(1, minutes))分重置")
        }
    }

    public static func aggregate(rollups: [DailyUsageRollup], now: Date = Date()) -> AggregatedMetrics {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: now)

        var byDateTokens: [String: Int64] = [:]
        var byDateCost: [String: Double] = [:]
        var totalTokens: Int64 = 0

        for r in rollups {
            let t = r.totalTokens
            totalTokens += t
            byDateTokens[r.dateKey, default: 0] += t
            byDateCost[r.dateKey, default: 0] += r.estimatedCostUSD
        }

        let todayKey = dateKey(from: todayStart)
        let dayTokens = byDateTokens[todayKey] ?? 0
        let cost1dUSD = byDateCost[todayKey] ?? 0

        var monthTokens: Int64 = 0
        var cost30dUSD: Double = 0
        for offset in 0..<30 {
            if let d = cal.date(byAdding: .day, value: -offset, to: todayStart) {
                let k = dateKey(from: d)
                monthTokens += byDateTokens[k] ?? 0
                cost30dUSD += byDateCost[k] ?? 0
            }
        }

        // Last 16 days bar chart
        let barCount = 16
        var series: [CostPoint] = []
        series.reserveCapacity(barCount)
        for i in 0..<barCount {
            let offset = (barCount - 1) - i
            let d = cal.date(byAdding: .day, value: -offset, to: todayStart) ?? todayStart
            let k = dateKey(from: d)
            let comps = cal.dateComponents([.month, .day], from: d)
            let md = "\(comps.month ?? 1)月\(comps.day ?? 1)日"
            let label = offset == 0 ? "\(md) (今天)" : md
            series.append(CostPoint(
                id: i,
                dateLabel: label,
                costUSD: byDateCost[k] ?? 0,
                tokens: byDateTokens[k] ?? 0
            ))
        }

        // 26 columns x 7 rows = 182 days heatmap ending today
        let cols = 26
        let rows = 7
        let totalDays = cols * rows
        var rawCells: [(col: Int, row: Int, label: String, tokens: Int64)] = []
        rawCells.reserveCapacity(totalDays)
        var maxDayTokens: Int64 = 0

        for idx in 0..<totalDays {
            let daysAgo = (totalDays - 1) - idx
            let d = cal.date(byAdding: .day, value: -daysAgo, to: todayStart) ?? todayStart
            let k = dateKey(from: d)
            let tokens = byDateTokens[k] ?? 0
            maxDayTokens = max(maxDayTokens, tokens)
            let comps = cal.dateComponents([.month, .day], from: d)
            let label = "\(comps.month ?? 1)月\(comps.day ?? 1)日"
            rawCells.append((col: idx / rows, row: idx % rows, label: label, tokens: tokens))
        }

        let heatmap: [HeatmapCell] = rawCells.enumerated().map { idx, item in
            let level: Int
            if item.tokens <= 0 || maxDayTokens <= 0 {
                level = 0
            } else {
                let ratio = Double(item.tokens) / Double(maxDayTokens)
                switch ratio {
                case ..<0.20: level = 1
                case ..<0.45: level = 2
                case ..<0.75: level = 3
                default: level = 4
                }
            }
            return HeatmapCell(
                id: idx,
                row: item.row,
                col: item.col,
                dateLabel: item.label,
                tokens: item.tokens,
                level: level
            )
        }

        return AggregatedMetrics(
            dayTokens: dayTokens,
            monthTokens: monthTokens,
            totalTokens: totalTokens,
            cost1dUSD: cost1dUSD,
            cost30dUSD: cost30dUSD,
            dailyCostSeries: series,
            heatmapCells: heatmap
        )
    }

    public static func fileInodeAndSize(at url: URL) -> (inode: Int64, size: Int64)? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber else {
            return nil
        }
        let inode = (attrs[.systemFileNumber] as? NSNumber)?.int64Value ?? 0
        return (inode, size.int64Value)
    }

    public static func readNewLines(at url: URL, fromOffset offset: Int64) -> (lines: [String], newOffset: Int64) {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            return ([], offset)
        }
        defer { try? handle.close() }
        do {
            try handle.seek(toOffset: UInt64(max(0, offset)))
            let data = try handle.readToEnd() ?? Data()
            guard !data.isEmpty else { return ([], offset) }

            // Only consume up to the last newline so partial lines aren't dropped mid-write.
            guard let lastNewlineIndex = data.lastIndex(of: 0x0A) else {
                return ([], offset)
            }
            let slice = data[data.startIndex...lastNewlineIndex]
            let consumed = Int64(slice.count)
            let text = String(decoding: slice, as: UTF8.self)
            let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
            return (lines, offset + consumed)
        } catch {
            return ([], offset)
        }
    }
}
