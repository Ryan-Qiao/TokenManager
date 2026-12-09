import Foundation
import SQLite3

public struct CodexRateLimitState: Sendable {
    public var primaryUsedPercent: Double?
    public var primaryWindowMinutes: Int?
    public var primaryResetsAt: TimeInterval?

    public var secondaryUsedPercent: Double?
    public var secondaryWindowMinutes: Int?
    public var secondaryResetsAt: TimeInterval?

    public var creditsBalance: String?
    public var planType: String?
    public var timestamp: Date
}

/// Real Codex provider: incrementally scans ~/.codex/sessions & archived_sessions JSONL logs
/// into SQLiteStore and reads live 5-hour & weekly rate_limits directly from Codex token_count events.
public struct CodexUsageProvider: UsageProvider {
    public let kind: AgentKind = .codex
    public let capabilities: ProviderCapabilities = [.localLogs, .subscriptionQuota]

    private let store: SQLiteStore
    private let codexRootURL: URL

    public init(
        store: SQLiteStore,
        codexRootURL: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex", isDirectory: true)
    ) {
        self.store = store
        self.codexRootURL = codexRootURL
    }

    public func fetchSnapshot() async -> AgentUsageSnapshot {
        let sessionFiles = discoverSessionFiles()
        await ingestIncrementally(files: sessionFiles)

        let jsonlRollups = (try? await store.fetchDailyRollups(provider: AgentKind.codex.rawValue)) ?? []
        let sqliteHistory = readHistoricalThreadsFromCodexStateDB(excludingJSONLFiles: sessionFiles)
        let combinedRollups = jsonlRollups + sqliteHistory.rollups
        let metrics = UsageAggregator.aggregate(rollups: combinedRollups)

        // Network-first: try live ChatGPT/Codex usage endpoint via ~/.codex/auth.json, fallback to local session JSONL rate_limits
        let networkLimits = await fetchRemoteRateLimits()
        let latestLimits = networkLimits ?? readLatestRateLimits(from: sessionFiles)

        let now = Date()
        var windows: [QuotaWindow] = []

        if let limits = latestLimits {
            if let pUsed = limits.primaryUsedPercent {
                let isExpiredWindow = (limits.primaryResetsAt ?? 0) > 0 && (limits.primaryResetsAt ?? 0) <= now.timeIntervalSince1970
                let remaining = isExpiredWindow ? 100 : max(0, min(100, Int((100.0 - pUsed).rounded())))
                let resetInfo = limits.primaryResetsAt.map { UsageAggregator.formatResetCountdown(resetTimestamp: $0, now: now) }
                let label = (limits.primaryWindowMinutes ?? 300) == 300 ? "5小时限额" : "\((limits.primaryWindowMinutes ?? 300) / 60)小时限额"
                windows.append(QuotaWindow(
                    id: "5h",
                    label: label,
                    resetText: isExpiredWindow ? "新周期已重置" : (resetInfo?.longText ?? "周期内"),
                    remainingPercent: remaining,
                    valueText: "\(remaining)%"
                ))
            }

            if let sUsed = limits.secondaryUsedPercent {
                let isExpiredWindow = (limits.secondaryResetsAt ?? 0) > 0 && (limits.secondaryResetsAt ?? 0) <= now.timeIntervalSince1970
                let remaining = isExpiredWindow ? 100 : max(0, min(100, Int((100.0 - sUsed).rounded())))
                let resetInfo = limits.secondaryResetsAt.map { UsageAggregator.formatResetCountdown(resetTimestamp: $0, now: now) }
                let label = (limits.secondaryWindowMinutes ?? 10080) >= 10080 ? "周限额" : "周期限额"
                windows.append(QuotaWindow(
                    id: "weekly",
                    label: label,
                    resetText: isExpiredWindow ? "新周期已重置" : (resetInfo?.longText ?? "周期内"),
                    remainingPercent: remaining,
                    valueText: "\(remaining)%"
                ))
            }
        }

        let health: ProviderHealth
        if windows.isEmpty {
            if sessionFiles.isEmpty {
                health = .degraded(message: "未在 ~/.codex/sessions 发现本地会话日志，运行 Codex CLI 后将自动统计。")
            } else {
                health = .healthy
            }
            windows = [
                QuotaWindow(id: "5h", label: "5小时限额", resetText: "等待会话上报", remainingPercent: 100, valueText: "--", subLabel: "暂无"),
                QuotaWindow(id: "weekly", label: "周限额", resetText: "等待会话上报", remainingPercent: 100, valueText: "--", subLabel: "暂无")
            ]
        } else {
            health = .healthy
        }

        let minRemaining = windows.map(\.remainingPercent).min() ?? 100
        let primaryWindow = windows.last ?? windows.first!
        let planLabel = latestLimits?.planType?.capitalized ?? (sessionFiles.isEmpty ? "未检测" : "ChatGPT / Codex")
        let creditsValue = latestLimits?.creditsBalance ?? "0"

        let totalThreadCount = max(sessionFiles.count, sqliteHistory.threadCount)

        return AgentUsageSnapshot(
            kind: .codex,
            quotaTitle: primaryWindow.label,
            resetText: primaryWindow.resetText,
            capsuleResetText: primaryWindow.resetText,
            remainingPercent: minRemaining,
            heroValueText: primaryWindow.valueText,
            heroSubLabel: primaryWindow.subLabel,
            quotaWindows: windows,
            dayTokens: metrics.dayTokens,
            monthTokens: metrics.monthTokens,
            totalTokens: metrics.totalTokens,
            planName: planLabel,
            creditsLabel: "积分余额",
            creditsValue: creditsValue,
            secondaryStatLabel: "本地会话",
            resetCountText: "\(totalThreadCount) 个",
            cost30dUSD: metrics.cost30dUSD,
            cost1dUSD: metrics.cost1dUSD,
            dailyCostSeries: metrics.dailyCostSeries,
            heatmapCells: metrics.heatmapCells,
            health: health,
            updatedAt: now
        )
    }

    private func discoverSessionFiles() -> [URL] {
        let fm = FileManager.default
        let roots = [
            codexRootURL.appendingPathComponent("sessions", isDirectory: true),
            codexRootURL.appendingPathComponent("archived_sessions", isDirectory: true)
        ]
        var found: [URL] = []
        for root in roots where fm.fileExists(atPath: root.path) {
            if let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) {
                for case let url as URL in enumerator {
                    if url.pathExtension == "jsonl" {
                        found.append(url)
                    }
                }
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

            var currentModel = "gpt-5-codex"
            var pendingRollups: [String: DailyUsageRollup] = [:]

            for line in lines {
                guard let data = line.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    continue
                }
                let type = obj["type"] as? String
                if type == "turn_context",
                   let payload = obj["payload"] as? [String: Any],
                   let model = payload["model"] as? String, !model.isEmpty {
                    currentModel = model
                    continue
                }
                guard type == "event_msg",
                      let payload = obj["payload"] as? [String: Any],
                      payload["type"] as? String == "token_count",
                      let infoDict = payload["info"] as? [String: Any],
                      let lastUsage = infoDict["last_token_usage"] as? [String: Any] else {
                    continue
                }

                let inputTokens = (lastUsage["input_tokens"] as? NSNumber)?.int64Value ?? 0
                let cachedInput = (lastUsage["cached_input_tokens"] as? NSNumber)?.int64Value ?? 0
                let cacheWrite = (lastUsage["cache_write_input_tokens"] as? NSNumber)?.int64Value ?? 0
                let outputTokens = (lastUsage["output_tokens"] as? NSNumber)?.int64Value ?? 0
                if inputTokens == 0 && outputTokens == 0 { continue }

                let date: Date = {
                    if let ts = obj["timestamp"] as? String, let parsed = UsageAggregator.parseISODate(ts) {
                        return parsed
                    }
                    return Date()
                }()
                let dateKey = UsageAggregator.dateKey(from: date)
                let cost = PricingEngine.estimateCostUSD(
                    model: currentModel,
                    provider: .codex,
                    inputTokens: inputTokens,
                    outputTokens: outputTokens,
                    cacheReadTokens: cachedInput,
                    cacheWriteTokens: cacheWrite
                )

                let key = "\(currentModel)|\(dateKey)"
                if let prev = pendingRollups[key] {
                    pendingRollups[key] = DailyUsageRollup(
                        provider: AgentKind.codex.rawValue,
                        model: currentModel,
                        dateKey: dateKey,
                        inputTokens: prev.inputTokens + inputTokens,
                        outputTokens: prev.outputTokens + outputTokens,
                        cacheReadTokens: prev.cacheReadTokens + cachedInput,
                        cacheWriteTokens: prev.cacheWriteTokens + cacheWrite,
                        estimatedCostUSD: prev.estimatedCostUSD + cost
                    )
                } else {
                    pendingRollups[key] = DailyUsageRollup(
                        provider: AgentKind.codex.rawValue,
                        model: currentModel,
                        dateKey: dateKey,
                        inputTokens: inputTokens,
                        outputTokens: outputTokens,
                        cacheReadTokens: cachedInput,
                        cacheWriteTokens: cacheWrite,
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

    /// Network-first probe: reads access_token from ~/.codex/auth.json and calls ChatGPT Codex usage endpoint.
    private func fetchRemoteRateLimits() async -> CodexRateLimitState? {
        let authURL = codexRootURL.appendingPathComponent("auth.json")
        guard let authData = try? Data(contentsOf: authURL),
              let authObj = try? JSONSerialization.jsonObject(with: authData) as? [String: Any] else {
            return nil
        }
        let tokens = authObj["tokens"] as? [String: Any]
        guard let accessToken = (tokens?["access_token"] as? String) ?? (authObj["access_token"] as? String),
              !accessToken.isEmpty else {
            return nil
        }
        let accountId = (tokens?["account_id"] as? String) ?? (authObj["account_id"] as? String)

        guard let url = URL(string: "https://chatgpt.com/backend-api/wham/usage") else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 8
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let accountId, !accountId.isEmpty {
            request.setValue(accountId, forHTTPHeaderField: "ChatGPT-Account-Id")
        }

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let rateLimit = json["rate_limit"] as? [String: Any]
        let primary = rateLimit?["primary_window"] as? [String: Any]
        let secondary = rateLimit?["secondary_window"] as? [String: Any]
        let credits = json["credits"] as? [String: Any]

        let pSeconds = (primary?["limit_window_seconds"] as? NSNumber)?.intValue
        let sSeconds = (secondary?["limit_window_seconds"] as? NSNumber)?.intValue

        var balanceStr: String?
        if let bal = credits?["balance"] as? String {
            balanceStr = bal
        } else if let balNum = credits?["balance"] as? NSNumber {
            balanceStr = String(format: "%.0f", balNum.doubleValue)
        }

        return CodexRateLimitState(
            primaryUsedPercent: (primary?["used_percent"] as? NSNumber)?.doubleValue,
            primaryWindowMinutes: pSeconds.map { $0 / 60 },
            primaryResetsAt: (primary?["reset_at"] as? NSNumber)?.doubleValue,
            secondaryUsedPercent: (secondary?["used_percent"] as? NSNumber)?.doubleValue,
            secondaryWindowMinutes: sSeconds.map { $0 / 60 },
            secondaryResetsAt: (secondary?["reset_at"] as? NSNumber)?.doubleValue,
            creditsBalance: balanceStr,
            planType: json["plan_type"] as? String,
            timestamp: Date()
        )
    }

    /// Reads historical threads from ~/.codex/state_*.sqlite (read-only) for sessions whose .jsonl files
    /// were migrated/cleaned up, preventing double-counting with active .jsonl files on disk.
    private func readHistoricalThreadsFromCodexStateDB(excludingJSONLFiles jsonlFiles: [URL]) -> (rollups: [DailyUsageRollup], threadCount: Int) {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: codexRootURL, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else {
            return ([], 0)
        }
        let stateDBs = entries
            .filter { $0.lastPathComponent.hasPrefix("state_") && $0.pathExtension == "sqlite" }
            .sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return da > db
            }
        guard let dbURL = stateDBs.first else { return ([], 0) }

        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
            sqlite3_close(db)
            return ([], 0)
        }
        defer { sqlite3_close(db) }

        let activePaths = Set(jsonlFiles.map { $0.standardizedFileURL.path })
        let turnDateWeights = readTurnDateWeightsFromHistoryDB()

        let sql = "SELECT id, rollout_path, created_at, tokens_used, COALESCE(model, 'gpt-5-codex') FROM threads WHERE tokens_used > 0;"
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            return ([], 0)
        }

        var rollups: [DailyUsageRollup] = []
        var totalThreads = 0

        while sqlite3_step(stmt) == SQLITE_ROW {
            totalThreads += 1
            let threadId = sqlite3_column_text(stmt, 0).map { String(cString: $0) } ?? ""
            let rolloutPath = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
            if !rolloutPath.isEmpty, activePaths.contains(URL(fileURLWithPath: rolloutPath).standardizedFileURL.path) {
                continue
            }
            let createdAt = sqlite3_column_int64(stmt, 2)
            let tokensUsed = sqlite3_column_int64(stmt, 3)
            let model = sqlite3_column_text(stmt, 4).map { String(cString: $0) } ?? "gpt-5-codex"
            guard tokensUsed > 0 else { continue }

            // Distribute tokens across actual turn dates when available; otherwise fall back to created_at (never updated_at).
            let dateDistribution: [(dateKey: String, fraction: Double)]
            if let countsByDate = turnDateWeights[threadId], !countsByDate.isEmpty {
                let totalTurns = Double(countsByDate.values.reduce(0, +))
                dateDistribution = countsByDate.map { ($0.key, Double($0.value) / max(1.0, totalTurns)) }
            } else {
                let fallbackKey = UsageAggregator.dateKey(from: Date(timeIntervalSince1970: TimeInterval(createdAt)))
                dateDistribution = [(fallbackKey, 1.0)]
            }

            for (dateKey, fraction) in dateDistribution {
                let dayTokens = Int64((Double(tokensUsed) * fraction).rounded())
                guard dayTokens > 0 else { continue }

                // Codex threads table stores combined tokens; approximate typical coding-agent split (92% input w/ 65% cache, 8% output)
                let approxOutput = Int64(Double(dayTokens) * 0.08)
                let approxInput = max(0, dayTokens - approxOutput)
                let approxCacheRead = Int64(Double(approxInput) * 0.65)
                let cost = PricingEngine.estimateCostUSD(
                    model: model,
                    provider: .codex,
                    inputTokens: approxInput,
                    outputTokens: approxOutput,
                    cacheReadTokens: approxCacheRead
                )

                rollups.append(DailyUsageRollup(
                    provider: AgentKind.codex.rawValue,
                    model: model,
                    dateKey: dateKey,
                    inputTokens: approxInput,
                    outputTokens: approxOutput,
                    cacheReadTokens: 0,
                    cacheWriteTokens: 0,
                    estimatedCostUSD: cost
                ))
            }
        }

        return (rollups, totalThreads)
    }

    /// Reads per-turn timestamps from ~/.codex/thread_history_*.sqlite (read-only) to build
    /// thread_id -> [YYYY-MM-DD: turn_count] weights for accurate daily token attribution.
    private func readTurnDateWeightsFromHistoryDB() -> [String: [String: Int]] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: codexRootURL, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else {
            return [:]
        }
        let historyDBs = entries
            .filter { $0.lastPathComponent.hasPrefix("thread_history_") && $0.pathExtension == "sqlite" }
            .sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return da > db
            }
        guard let dbURL = historyDBs.first else { return [:] }

        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
            sqlite3_close(db)
            return [:]
        }
        defer { sqlite3_close(db) }

        let sql = "SELECT thread_id, started_at FROM thread_turns WHERE started_at IS NOT NULL;"
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            return [:]
        }

        var weights: [String: [String: Int]] = [:]
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let idPtr = sqlite3_column_text(stmt, 0) else { continue }
            let threadId = String(cString: idPtr)
            let startedAt = sqlite3_column_int64(stmt, 1)
            guard startedAt > 0 else { continue }
            let key = UsageAggregator.dateKey(from: Date(timeIntervalSince1970: TimeInterval(startedAt)))
            weights[threadId, default: [:]][key, default: 0] += 1
        }
        return weights
    }

    /// Reads the tail of the most recent session files to extract the freshest rate_limits snapshot.
    private func readLatestRateLimits(from sortedFiles: [URL]) -> CodexRateLimitState? {
        for url in sortedFiles.prefix(5) {
            guard let handle = try? FileHandle(forReadingFrom: url) else { continue }
            defer { try? handle.close() }
            let fileSize = (try? handle.seekToEnd()) ?? 0
            let tailSize: UInt64 = min(fileSize, 262_144) // Last 256 KB
            try? handle.seek(toOffset: fileSize - tailSize)
            guard let data = try? handle.readToEnd(), !data.isEmpty else { continue }
            let text = String(decoding: data, as: UTF8.self)
            let lines = text.split(separator: "\n", omittingEmptySubsequences: true)

            for line in lines.reversed() {
                guard line.contains("\"token_count\""),
                      let lineData = line.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                      let payload = obj["payload"] as? [String: Any],
                      let rateLimits = payload["rate_limits"] as? [String: Any] else {
                    continue
                }
                let primary = rateLimits["primary"] as? [String: Any]
                let secondary = rateLimits["secondary"] as? [String: Any]
                let credits = rateLimits["credits"] as? [String: Any]
                let ts = (obj["timestamp"] as? String).flatMap(UsageAggregator.parseISODate) ?? Date()

                return CodexRateLimitState(
                    primaryUsedPercent: (primary?["used_percent"] as? NSNumber)?.doubleValue,
                    primaryWindowMinutes: (primary?["window_minutes"] as? NSNumber)?.intValue,
                    primaryResetsAt: (primary?["resets_at"] as? NSNumber)?.doubleValue,
                    secondaryUsedPercent: (secondary?["used_percent"] as? NSNumber)?.doubleValue,
                    secondaryWindowMinutes: (secondary?["window_minutes"] as? NSNumber)?.intValue,
                    secondaryResetsAt: (secondary?["resets_at"] as? NSNumber)?.doubleValue,
                    creditsBalance: credits?["balance"] as? String,
                    planType: rateLimits["plan_type"] as? String,
                    timestamp: ts
                )
            }
        }
        return nil
    }
}
