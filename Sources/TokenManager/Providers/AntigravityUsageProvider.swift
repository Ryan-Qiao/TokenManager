import Foundation

/// Real Antigravity provider: incrementally scans ~/.gemini/antigravity/brain/*/.system_generated/logs/transcript.jsonl
/// into SQLiteStore for exact token counts, cost estimates, daily bar chart, and activity heatmap.
public struct AntigravityUsageProvider: UsageProvider {
    public let kind: AgentKind = .antigravity
    public let capabilities: ProviderCapabilities = [.localLogs]

    private let store: SQLiteStore
    private let brainRootURL: URL

    /// Reference token budgets used to visualize rolling 5h & 7d utilization until official quota API is available.
    private let referenceFiveHourTokens: Double = 25_000_000
    private let referenceWeeklyTokens: Double = 250_000_000

    public init(
        store: SQLiteStore,
        brainRootURL: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/antigravity/brain", isDirectory: true)
    ) {
        self.store = store
        self.brainRootURL = brainRootURL
    }

    public func fetchSnapshot() async -> AgentUsageSnapshot {
        let transcriptFiles = discoverTranscriptFiles()
        await ingestIncrementally(files: transcriptFiles)

        let rollups = (try? await store.fetchDailyRollups(provider: AgentKind.antigravity.rawValue)) ?? []
        let metrics = UsageAggregator.aggregate(rollups: rollups)
        let now = Date()

        // Compute exact rolling 5-hour tokens from recently modified transcripts
        let rolling5hTokens = computeRecentTokens(in: transcriptFiles, since: now.addingTimeInterval(-5 * 3600))
        let rolling7dTokens = computeWeeklyTokens(from: rollups, now: now)

        let used5hPct = min(100, Int((Double(rolling5hTokens) / referenceFiveHourTokens * 100.0).rounded()))
        let rem5hPct = max(0, 100 - used5hPct)

        let used7dPct = min(100, Int((Double(rolling7dTokens) / referenceWeeklyTokens * 100.0).rounded()))
        let rem7dPct = max(0, 100 - used7dPct)

        let windows = [
            QuotaWindow(
                id: "5h",
                label: "5小时限额（本地估算）",
                resetText: "近5小时已用 \(TokenFormatter.formatTokens(rolling5hTokens))",
                remainingPercent: rem5hPct,
                valueText: "\(rem5hPct)%"
            ),
            QuotaWindow(
                id: "weekly",
                label: "周限额（本地估算）",
                resetText: "近7天已用 \(TokenFormatter.formatTokens(rolling7dTokens))",
                remainingPercent: rem7dPct,
                valueText: "\(rem7dPct)%"
            )
        ]

        let health: ProviderHealth = transcriptFiles.isEmpty
            ? .degraded(message: "未在 ~/.gemini/antigravity/brain 发现本地对话日志。")
            : .healthy

        let minRemaining = min(rem5hPct, rem7dPct)
        let mostUsedModel = detectMostRecentModel(from: rollups) ?? "Gemini / Antigravity"

        return AgentUsageSnapshot(
            kind: .antigravity,
            quotaTitle: "周限额",
            resetText: "近7天已用 \(TokenFormatter.formatTokens(rolling7dTokens))",
            capsuleResetText: "本地统计",
            remainingPercent: minRemaining,
            heroValueText: "\(rem7dPct)%",
            heroSubLabel: "剩余",
            quotaWindows: windows,
            dayTokens: metrics.dayTokens,
            monthTokens: metrics.monthTokens,
            totalTokens: metrics.totalTokens,
            planName: "Antigravity",
            creditsLabel: "主力模型",
            creditsValue: mostUsedModel,
            resetCountText: "\(transcriptFiles.count) 对话",
            cost30dUSD: metrics.cost30dUSD,
            cost1dUSD: metrics.cost1dUSD,
            dailyCostSeries: metrics.dailyCostSeries,
            heatmapCells: metrics.heatmapCells,
            health: health,
            updatedAt: now
        )
    }

    private func discoverTranscriptFiles() -> [URL] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: brainRootURL.path),
              let convDirs = try? fm.contentsOfDirectory(at: brainRootURL, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
            return []
        }
        var found: [URL] = []
        for dir in convDirs {
            let logURL = dir
                .appendingPathComponent(".system_generated", isDirectory: true)
                .appendingPathComponent("logs", isDirectory: true)
                .appendingPathComponent("transcript.jsonl")
            if fm.fileExists(atPath: logURL.path) {
                found.append(logURL)
            }
        }
        return found.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da > db
        }
    }

    private func ingestIncrementally(files: [URL]) async {
        for url in files {
            guard let info = UsageAggregator.fileInodeAndSize(at: url) else { continue }
            let existing = try? await store.fetchCheckpoint(path: url.path)
            var startOffset: Int64 = 0
            if let existing, existing.inode == info.inode, existing.byteOffset <= info.size {
                startOffset = existing.byteOffset
            }
            if startOffset >= info.size { continue }

            let (lines, newOffset) = UsageAggregator.readNewLines(at: url, fromOffset: startOffset)
            guard !lines.isEmpty else { continue }

            var pendingRollups: [String: DailyUsageRollup] = [:]

            for line in lines {
                guard line.contains("\"input_tokens\""),
                      let data = line.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    continue
                }
                let inputTokens = (obj["input_tokens"] as? NSNumber)?.int64Value ?? 0
                let cacheRead = (obj["cache_read_tokens"] as? NSNumber)?.int64Value ?? 0
                let outputTokens = (obj["output_tokens"] as? NSNumber)?.int64Value ?? 0
                if inputTokens == 0 && outputTokens == 0 { continue }

                let model = (obj["model"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "gemini-pro"
                let date = (obj["created_at"] as? String).flatMap(UsageAggregator.parseISODate) ?? Date()
                let dateKey = UsageAggregator.dateKey(from: date)
                let cost = PricingEngine.estimateCostUSD(
                    model: model,
                    provider: .antigravity,
                    inputTokens: inputTokens,
                    outputTokens: outputTokens,
                    cacheReadTokens: cacheRead
                )

                let key = "\(model)|\(dateKey)"
                if let prev = pendingRollups[key] {
                    pendingRollups[key] = DailyUsageRollup(
                        provider: AgentKind.antigravity.rawValue,
                        model: model,
                        dateKey: dateKey,
                        inputTokens: prev.inputTokens + inputTokens,
                        outputTokens: prev.outputTokens + outputTokens,
                        cacheReadTokens: prev.cacheReadTokens + cacheRead,
                        cacheWriteTokens: 0,
                        estimatedCostUSD: prev.estimatedCostUSD + cost
                    )
                } else {
                    pendingRollups[key] = DailyUsageRollup(
                        provider: AgentKind.antigravity.rawValue,
                        model: model,
                        dateKey: dateKey,
                        inputTokens: inputTokens,
                        outputTokens: outputTokens,
                        cacheReadTokens: cacheRead,
                        cacheWriteTokens: 0,
                        estimatedCostUSD: cost
                    )
                }
            }

            for rollup in pendingRollups.values {
                try? await store.addDailyUsage(rollup)
            }
            try? await store.upsertCheckpoint(FileCheckpoint(path: url.path, inode: info.inode, byteOffset: newOffset))
        }
    }

    private func computeRecentTokens(in sortedFiles: [URL], since cutoff: Date) -> Int64 {
        var total: Int64 = 0
        for url in sortedFiles.prefix(8) {
            let modDate = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if modDate < cutoff { break }

            guard let data = try? Data(contentsOf: url), !data.isEmpty else { continue }
            let text = String(decoding: data, as: UTF8.self)
            for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
                guard line.contains("\"input_tokens\""),
                      let lineData = line.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                      let createdAt = (obj["created_at"] as? String).flatMap(UsageAggregator.parseISODate),
                      createdAt >= cutoff else {
                    continue
                }
                let input = (obj["input_tokens"] as? NSNumber)?.int64Value ?? 0
                let output = (obj["output_tokens"] as? NSNumber)?.int64Value ?? 0
                total += (input + output)
            }
        }
        return total
    }

    private func computeWeeklyTokens(from rollups: [DailyUsageRollup], now: Date) -> Int64 {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: now)
        var validKeys = Set<String>()
        for offset in 0..<7 {
            if let d = cal.date(byAdding: .day, value: -offset, to: todayStart) {
                validKeys.insert(UsageAggregator.dateKey(from: d))
            }
        }
        return rollups
            .filter { validKeys.contains($0.dateKey) }
            .reduce(Int64(0)) { $0 + $1.totalTokens }
    }

    private func detectMostRecentModel(from rollups: [DailyUsageRollup]) -> String? {
        guard let raw = rollups.last?.model else { return nil }
        let cleaned = raw
            .replacingOccurrences(of: "-medium", with: "")
            .replacingOccurrences(of: "-high", with: "")
            .replacingOccurrences(of: "-low", with: "")
        if cleaned.count > 12 {
            return String(cleaned.prefix(12)) + "…"
        }
        return cleaned
    }
}
