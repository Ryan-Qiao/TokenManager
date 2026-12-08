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

    @MainActor
    func testAppStateCapsuleUrgentSelection() async {
        let state = AppState(registry: .makeDefaultMock())
        await state.refreshAll()

        state.activeTab = .agent(.codex)
        state.capsuleMode = .selected
        XCTAssertEqual(state.capsuleTargetSnapshot?.kind, .codex)

        state.capsuleMode = .mostUrgent
        // Antigravity mock has 64% remaining (lowest among Codex 86%, Antigravity 64%, DeepSeek 82%)
        XCTAssertEqual(state.capsuleTargetSnapshot?.kind, .antigravity)
    }
}
