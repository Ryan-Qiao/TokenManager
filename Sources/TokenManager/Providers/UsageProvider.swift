import Foundation

public struct ProviderCapabilities: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let localLogs = ProviderCapabilities(rawValue: 1 << 0)
    public static let officialAPI = ProviderCapabilities(rawValue: 1 << 1)
    public static let subscriptionQuota = ProviderCapabilities(rawValue: 1 << 2)
    public static let webSession = ProviderCapabilities(rawValue: 1 << 3)
}

public protocol UsageProvider: Sendable {
    var kind: AgentKind { get }
    var capabilities: ProviderCapabilities { get }
    func fetchSnapshot() async -> AgentUsageSnapshot
}

/// M1 mock provider supplying realistic deterministic data for UI development and verification.
/// M2/M3 will replace each adapter with real local log watchers, API clients, and session probes.
public struct MockUsageProvider: UsageProvider {
    public let kind: AgentKind
    public let capabilities: ProviderCapabilities

    public init(kind: AgentKind) {
        self.kind = kind
        switch kind {
        case .codex:
            self.capabilities = [.localLogs, .subscriptionQuota]
        case .antigravity:
            self.capabilities = [.localLogs, .subscriptionQuota]
        case .deepseek:
            self.capabilities = [.officialAPI]
        case .grok:
            self.capabilities = [.webSession, .subscriptionQuota]
        }
    }

    public func fetchSnapshot() async -> AgentUsageSnapshot {
        switch kind {
        case .codex:
            return AgentUsageSnapshot(
                kind: .codex,
                quotaTitle: "周限额",
                resetText: "6天23小时后重置",
                capsuleResetText: "6天重置",
                remainingPercent: 86,
                heroValueText: "97%",
                heroSubLabel: "剩余",
                quotaWindows: [
                    QuotaWindow(id: "5h", label: "5小时限额", resetText: "3小时42分后重置", remainingPercent: 86, valueText: "86%"),
                    QuotaWindow(id: "weekly", label: "周限额", resetText: "6天23小时后重置", remainingPercent: 97, valueText: "97%")
                ],
                dayTokens: 16_900_000,
                monthTokens: 2_600_000_000,
                totalTokens: 14_300_000_000,
                planName: "Pro 5x",
                creditsLabel: "积分余额",
                creditsValue: "0",
                resetCountText: "2次",
                cost30dUSD: 1300.68,
                cost1dUSD: 8.45,
                dailyCostSeries: Self.makeCostSeries(heights: [18, 12, 26, 15, 38, 22, 46, 20, 62, 48, 54, 72, 92, 86, 35, 24], scale: 1.15),
                heatmapCells: Self.makeHeatmap(seed: 11)
            )
        case .antigravity:
            return AgentUsageSnapshot(
                kind: .antigravity,
                quotaTitle: "周限额",
                resetText: "2天11小时后重置",
                capsuleResetText: "2天重置",
                remainingPercent: 64,
                heroValueText: "64%",
                heroSubLabel: "剩余",
                quotaWindows: [
                    QuotaWindow(id: "5h", label: "5小时限额", resetText: "2小时15分后重置", remainingPercent: 78, valueText: "78%"),
                    QuotaWindow(id: "weekly", label: "周限额", resetText: "2天11小时后重置", remainingPercent: 64, valueText: "64%")
                ],
                dayTokens: 11_200_000,
                monthTokens: 1_700_000_000,
                totalTokens: 6_800_000_000,
                planName: "Ultra",
                creditsLabel: "可用积分",
                creditsValue: "1,250",
                resetCountText: "4次",
                cost30dUSD: 428.90,
                cost1dUSD: 6.12,
                dailyCostSeries: Self.makeCostSeries(heights: [32, 40, 28, 55, 48, 60, 42, 38, 70, 65, 58, 45, 76, 82, 52, 44], scale: 0.55),
                heatmapCells: Self.makeHeatmap(seed: 29)
            )
        case .deepseek:
            return AgentUsageSnapshot(
                kind: .deepseek,
                quotaTitle: "API 账户余额",
                resetText: "按量付费 · 无周期重置",
                capsuleResetText: "按量计费",
                remainingPercent: 82,
                heroValueText: "$42.80",
                heroSubLabel: "剩余余额",
                quotaWindows: [
                    QuotaWindow(id: "balance", label: "API 账户余额", resetText: "按量付费 · 无周期重置", remainingPercent: 82, valueText: "$42.80", subLabel: "剩余余额")
                ],
                dayTokens: 2_400_000,
                monthTokens: 410_000_000,
                totalTokens: 1_900_000_000,
                planName: "API Pay-as-you-go",
                creditsLabel: "赠金余额",
                creditsValue: "$4.20",
                resetCountText: "充值 3次",
                cost30dUSD: 68.42,
                cost1dUSD: 1.24,
                dailyCostSeries: Self.makeCostSeries(heights: [14, 22, 18, 25, 30, 16, 28, 34, 20, 26, 38, 42, 30, 24, 19, 15], scale: 0.16),
                heatmapCells: Self.makeHeatmap(seed: 47)
            )
        case .grok:
            return AgentUsageSnapshot(
                kind: .grok,
                quotaTitle: "2小时限额",
                resetText: "1小时24分后重置",
                capsuleResetText: "1时重置",
                remainingPercent: 18,
                heroValueText: "18%",
                heroSubLabel: "剩余",
                quotaWindows: [
                    QuotaWindow(id: "2h", label: "2小时限额", resetText: "1小时24分后重置", remainingPercent: 18, valueText: "18%"),
                    QuotaWindow(id: "daily", label: "每日限额", resetText: "11小时后重置", remainingPercent: 52, valueText: "52%")
                ],
                dayTokens: 920_000,
                monthTokens: 95_000_000,
                totalTokens: 320_000_000,
                planName: "SuperGrok",
                creditsLabel: "网页会话",
                creditsValue: "正常",
                resetCountText: "19次",
                cost30dUSD: 44.50,
                cost1dUSD: 1.80,
                dailyCostSeries: Self.makeCostSeries(heights: [12, 18, 24, 10, 15, 28, 34, 22, 18, 40, 32, 26, 48, 56, 62, 74], scale: 0.12),
                heatmapCells: Self.makeHeatmap(seed: 73)
            )
        }
    }

    private static func makeCostSeries(heights: [Double], scale: Double) -> [CostPoint] {
        heights.enumerated().map { idx, h in
            let daysAgo = heights.count - idx
            let cost = (h * scale * 100).rounded() / 100
            let tokens = Int64(h * scale * 220_000)
            return CostPoint(id: idx, dateLabel: "\(daysAgo)天前", costUSD: cost, tokens: tokens)
        }
    }

    public static func makeHeatmap(seed: Int, cols: Int = 26, rows: Int = 7) -> [HeatmapCell] {
        var result: [HeatmapCell] = []
        result.reserveCapacity(cols * rows)
        var idx = 0
        for col in 0..<cols {
            for row in 0..<rows {
                let raw = abs(sin(Double(col * 7 + row + seed) * 12.9898) * 43758.5453)
                let v = raw - floor(raw)
                var level: Int
                if v < 0.34 { level = 0 }
                else if v < 0.58 { level = 1 }
                else if v < 0.78 { level = 2 }
                else if v < 0.92 { level = 3 }
                else { level = 4 }
                if col < 4 { level = max(0, level - 2) }
                let month = min(11, 4 + Int(Double(col) / 3.3))
                let day = ((col * 7 + row) % 28) + 1
                let tokens: Int64 = level == 0 ? 0 : Int64((Double(level) * 4.2 + v * 3.0) * 1_000_000)
                result.append(HeatmapCell(
                    id: idx,
                    row: row,
                    col: col,
                    dateLabel: "\(month)月\(day)日",
                    tokens: tokens,
                    level: level
                ))
                idx += 1
            }
        }
        return result
    }
}

public struct ProviderRegistry: Sendable {
    public let providers: [AgentKind: any UsageProvider]

    public init(providers: [any UsageProvider]) {
        var map: [AgentKind: any UsageProvider] = [:]
        for p in providers {
            map[p.kind] = p
        }
        self.providers = map
    }

    public static func makeDefaultMock() -> ProviderRegistry {
        ProviderRegistry(providers: AgentKind.allCases.map { MockUsageProvider(kind: $0) })
    }

    public func fetchAll() async -> [AgentKind: AgentUsageSnapshot] {
        await withTaskGroup(of: (AgentKind, AgentUsageSnapshot).self) { group in
            for (kind, provider) in providers {
                group.addTask {
                    (kind, await provider.fetchSnapshot())
                }
            }
            var snapshots: [AgentKind: AgentUsageSnapshot] = [:]
            for await (kind, snapshot) in group {
                snapshots[kind] = snapshot
            }
            return snapshots
        }
    }
}
