import Foundation
import XCTest
@testable import TokenManager

final class TokenManagerTests: XCTestCase {
    func testTokenFormatter() {
        XCTAssertEqual(TokenFormatter.formatTokens(850), "850")
        XCTAssertEqual(TokenFormatter.formatTokens(920_000), "920K")
        XCTAssertEqual(TokenFormatter.formatTokens(16_900_000), "16.9M")
        XCTAssertEqual(TokenFormatter.formatTokens(2_600_000_000), "2.6B")
        XCTAssertEqual(TokenFormatter.formatUSD(1300.68), "US$1,300.68")
        XCTAssertEqual(TokenFormatter.formatUSD(1842.50, compact: true), "$1,842")
    }

    func testPricingEngine() {
        // 1M input (500k cached) + 100k output on gpt-5-codex:
        // billable input: 0.5M * 1.50 = 0.75
        // cache read:     0.5M * 0.15 = 0.075
        // output:         0.1M * 10.0 = 1.00
        // total = 1.825
        let cost = PricingEngine.estimateCostUSD(
            model: "gpt-5-codex",
            provider: .codex,
            inputTokens: 1_000_000,
            outputTokens: 100_000,
            cacheReadTokens: 500_000
        )
        XCTAssertEqual(cost, 1.825, accuracy: 0.0001)
    }

    func testSQLiteStoreCheckpointsAndRollups() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbPath = tempDir.appendingPathComponent("test.sqlite").path
        let store = try SQLiteStore(databasePath: dbPath)

        let cp = FileCheckpoint(path: "/tmp/session.jsonl", inode: 12345, byteOffset: 4096)
        try await store.upsertCheckpoint(cp)
        let fetched = try await store.fetchCheckpoint(path: "/tmp/session.jsonl")
        XCTAssertEqual(fetched?.inode, 12345)
        XCTAssertEqual(fetched?.byteOffset, 4096)

        let r1 = DailyUsageRollup(
            provider: "codex",
            model: "gpt-5-codex",
            dateKey: "2026-12-08",
            inputTokens: 1000,
            outputTokens: 500,
            cacheReadTokens: 200,
            estimatedCostUSD: 0.15
        )
        let r2 = DailyUsageRollup(
            provider: "codex",
            model: "gpt-5-codex",
            dateKey: "2026-12-08",
            inputTokens: 2000,
            outputTokens: 1000,
            cacheReadTokens: 300,
            estimatedCostUSD: 0.30
        )
        try await store.addDailyUsage(r1)
        try await store.addDailyUsage(r2)

        let rows = try await store.fetchDailyRollups(provider: "codex")
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].inputTokens, 3000)
        XCTAssertEqual(rows[0].outputTokens, 1500)
        XCTAssertEqual(rows[0].cacheReadTokens, 500)
        XCTAssertEqual(rows[0].estimatedCostUSD, 0.45, accuracy: 0.0001)
    }

    func testCodexUsageProviderParsesSessionJSONL() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let sessionsDir = tempDir.appendingPathComponent("sessions/2026/12/08", isDirectory: true)
        try FileManager.default.createDirectory(at: sessionsDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let futureReset = Int(Date().timeIntervalSince1970) + 7200
        let weeklyReset = Int(Date().timeIntervalSince1970) + 500_000
        let sampleJSONL = """
        {"timestamp":"2026-12-08T10:00:00Z","type":"turn_context","payload":{"model":"gpt-5-codex"}}
        {"timestamp":"2026-12-08T10:01:00Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":20000,"cached_input_tokens":10000,"cache_write_input_tokens":0,"output_tokens":500}},"rate_limits":{"primary":{"used_percent":14.0,"window_minutes":300,"resets_at":\(futureReset)},"secondary":{"used_percent":3.0,"window_minutes":10080,"resets_at":\(weeklyReset)},"credits":{"balance":"5"},"plan_type":"pro"}}}
        """
        let logFile = sessionsDir.appendingPathComponent("rollout-test.jsonl")
        try (sampleJSONL + "\n").write(to: logFile, atomically: true, encoding: .utf8)

        let store = try SQLiteStore(databasePath: tempDir.appendingPathComponent("codex.sqlite").path)
        let provider = CodexUsageProvider(store: store, codexRootURL: tempDir)

        let snap = await provider.fetchSnapshot()
        XCTAssertEqual(snap.kind, .codex)
        XCTAssertEqual(snap.totalTokens, 30_500) // input + output + cache_read stored in rollup
        XCTAssertEqual(snap.quotaWindows.count, 2)
        XCTAssertEqual(snap.quotaWindows[0].remainingPercent, 86) // 5h: 100 - 14
        XCTAssertEqual(snap.quotaWindows[1].remainingPercent, 97) // weekly: 100 - 3
        XCTAssertEqual(snap.creditsValue, "5")

        // Second fetch must not double-count already-checkpointed bytes
        let snap2 = await provider.fetchSnapshot()
        XCTAssertEqual(snap2.totalTokens, 30_500)
    }

    func testAntigravityUsageProviderParsesTranscriptJSONL() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let logDir = tempDir.appendingPathComponent("conv-1/.system_generated/logs", isDirectory: true)
        try FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let isoNow = ISO8601DateFormatter().string(from: Date())
        let sample = """
        {"step_index":0,"source":"USER_EXPLICIT","created_at":"\(isoNow)","content":"hello"}
        {"step_index":1,"source":"MODEL","created_at":"\(isoNow)","model":"gemini-4-neon-medium","input_tokens":15000,"cache_read_tokens":5000,"output_tokens":2000}
        """
        try (sample + "\n").write(to: logDir.appendingPathComponent("transcript.jsonl"), atomically: true, encoding: .utf8)

        let store = try SQLiteStore(databasePath: tempDir.appendingPathComponent("ag.sqlite").path)
        let provider = AntigravityUsageProvider(store: store, brainRootURL: tempDir)

        let snap = await provider.fetchSnapshot()
        XCTAssertEqual(snap.kind, .antigravity)
        XCTAssertEqual(snap.totalTokens, 22_000)
        XCTAssertEqual(snap.dayTokens, 22_000)
        XCTAssertEqual(snap.quotaWindows.count, 2)
        XCTAssertEqual(snap.creditsValue, "Gemini 4 Neon")
        XCTAssertTrue(snap.cost1dUSD > 0)
    }

    @MainActor
    func testAppStateCapsuleUrgentSelection() async {
        let suiteName = "TokenManagerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = AppState(registry: .makeDefaultMock(), defaults: defaults, enableBackgroundRefresh: false)
        await state.refreshAll()

        state.activeTab = .agent(.codex)
        state.capsuleMode = .selected
        XCTAssertEqual(state.capsuleTargetSnapshot?.kind, .codex)

        state.capsuleMode = .mostUrgent
        // Antigravity mock has 64% remaining (lowest among Codex 86%, Antigravity 64%, DeepSeek 82%)
        XCTAssertEqual(state.capsuleTargetSnapshot?.kind, .antigravity)
    }

    @MainActor
    func testAppStatePreferencePersistence() {
        let suiteName = "TokenManagerTests.Prefs.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let s1 = AppState(registry: .makeDefaultMock(), defaults: defaults, enableBackgroundRefresh: false)
        s1.enabledAgents = [.codex, .antigravity]
        s1.capsuleMode = .mostUrgent
        s1.refreshIntervalMinutes = 30
        s1.lowQuotaAlertEnabled = false

        let s2 = AppState(registry: .makeDefaultMock(), defaults: defaults, enableBackgroundRefresh: false)
        XCTAssertEqual(s2.enabledAgents, [.codex, .antigravity])
        XCTAssertEqual(s2.capsuleMode, .mostUrgent)
        XCTAssertEqual(s2.refreshIntervalMinutes, 30)
        XCTAssertFalse(s2.lowQuotaAlertEnabled)
    }

    @MainActor
    func testQuotaAlertManagerDeduplicationAndRecovery() {
        let manager = QuotaAlertManager()

        func makeSnap(rem: Int) -> AgentUsageSnapshot {
            AgentUsageSnapshot(
                kind: .codex,
                quotaTitle: "5小时限额",
                resetText: "2小时后重置",
                capsuleResetText: "2时重置",
                remainingPercent: rem,
                heroValueText: "\(rem)%",
                heroSubLabel: "剩余",
                quotaWindows: [QuotaWindow(id: "5h", label: "5小时限额", resetText: "2小时后重置", remainingPercent: rem, valueText: "\(rem)%")],
                dayTokens: 0, monthTokens: 0, totalTokens: 0,
                planName: "Plus", creditsLabel: "积分", creditsValue: "0", resetCountText: "1 个",
                cost30dUSD: 0, cost1dUSD: 0, dailyCostSeries: [], heatmapCells: []
            )
        }

        // First drop to 18% triggers warning once
        let e1 = manager.evaluate(snapshots: [.codex: makeSnap(rem: 18)], enabledAgents: [.codex], warningThreshold: 20, criticalThreshold: 10)
        XCTAssertEqual(e1.count, 1)
        XCTAssertEqual(e1.first?.severity, .warning)

        // Repeated poll at 17% does not spam
        let e2 = manager.evaluate(snapshots: [.codex: makeSnap(rem: 17)], enabledAgents: [.codex], warningThreshold: 20, criticalThreshold: 10)
        XCTAssertTrue(e2.isEmpty)

        // Drop to 8% escalates to critical once
        let e3 = manager.evaluate(snapshots: [.codex: makeSnap(rem: 8)], enabledAgents: [.codex], warningThreshold: 20, criticalThreshold: 10)
        XCTAssertEqual(e3.count, 1)
        XCTAssertEqual(e3.first?.severity, .critical)

        // Recovery to 100% resets deduplication, so a future drop to 19% alerts again
        _ = manager.evaluate(snapshots: [.codex: makeSnap(rem: 100)], enabledAgents: [.codex], warningThreshold: 20, criticalThreshold: 10)
        let e4 = manager.evaluate(snapshots: [.codex: makeSnap(rem: 19)], enabledAgents: [.codex], warningThreshold: 20, criticalThreshold: 10)
        XCTAssertEqual(e4.count, 1)
        XCTAssertEqual(e4.first?.severity, .warning)
    }
}
