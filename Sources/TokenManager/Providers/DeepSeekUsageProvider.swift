import Foundation

private struct DeepSeekBalanceResponse: Decodable {
    struct BalanceInfo: Decodable {
        let currency: String
        let total_balance: String
        let granted_balance: String
        let topped_up_balance: String
    }
    let is_available: Bool
    let balance_infos: [BalanceInfo]
}

/// Real DeepSeek provider: queries official GET https://api.deepseek.com/user/balance using the API key in macOS Keychain.
public struct DeepSeekUsageProvider: UsageProvider {
    public let kind: AgentKind = .deepseek
    public let capabilities: ProviderCapabilities = [.officialAPI]

    private let store: SQLiteStore
    private let keychain: KeychainStore
    private let endpoint: URL

    public init(
        store: SQLiteStore,
        keychain: KeychainStore = KeychainStore(),
        endpoint: URL = URL(string: "https://api.deepseek.com/user/balance")!
    ) {
        self.store = store
        self.keychain = keychain
        self.endpoint = endpoint
    }

    public func fetchSnapshot() async -> AgentUsageSnapshot {
        let rollups = (try? await store.fetchDailyRollups(provider: AgentKind.deepseek.rawValue)) ?? []
        let metrics = UsageAggregator.aggregate(rollups: rollups)
        let now = Date()

        let apiKey = (try? keychain.readSecret(account: "\(AgentKind.deepseek.rawValue).credential"))?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let apiKey, !apiKey.isEmpty else {
            return makeSnapshot(
                metrics: metrics,
                now: now,
                balanceText: "--",
                grantedText: "--",
                remainingPercent: 100,
                planName: "未配置 Key",
                statusNote: "按量付费 · 待配置",
                health: .degraded(message: "未配置 DeepSeek API Key，请点击右下角设置图标填入（安全存入 Keychain）。")
            )
        }

        do {
            var request = URLRequest(url: endpoint)
            request.httpMethod = "GET"
            request.timeoutInterval = 10
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Accept")

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw URLError(.badServerResponse)
            }
            guard http.statusCode == 200 else {
                let msg = http.statusCode == 401
                    ? "DeepSeek API Key 无效或已过期（HTTP 401），请在设置中重新填写。"
                    : "DeepSeek 余额接口返回 HTTP \(http.statusCode)。"
                return makeSnapshot(
                    metrics: metrics,
                    now: now,
                    balanceText: "--",
                    grantedText: "--",
                    remainingPercent: 0,
                    planName: "API Pay-as-you-go",
                    statusNote: "查询失败",
                    health: .sessionExpired(message: msg)
                )
            }

            let decoded = try JSONDecoder().decode(DeepSeekBalanceResponse.self, from: data)
            let preferred = decoded.balance_infos.first(where: { $0.currency.uppercased() == "CNY" })
                ?? decoded.balance_infos.first

            let currencySymbol = preferred?.currency.uppercased() == "CNY" ? "¥" : "$"
            let totalNum = Double(preferred?.total_balance ?? "0") ?? 0
            let grantedNum = Double(preferred?.granted_balance ?? "0") ?? 0
            let balanceText = String(format: "%@%.2f", currencySymbol, totalNum)
            let grantedText = String(format: "%@%.2f", currencySymbol, grantedNum)

            // Map remaining balance to a visual health bar (full at >= 50 CNY or >= 10 USD)
            let referenceFull: Double = preferred?.currency.uppercased() == "CNY" ? 50.0 : 10.0
            let pct = decoded.is_available ? max(5, min(100, Int((totalNum / referenceFull * 100.0).rounded()))) : 0

            return makeSnapshot(
                metrics: metrics,
                now: now,
                balanceText: balanceText,
                grantedText: grantedText,
                remainingPercent: pct,
                planName: "API Pay-as-you-go",
                statusNote: decoded.is_available ? "账户可用 · 按量计费" : "余额不足",
                health: .healthy
            )
        } catch {
            return makeSnapshot(
                metrics: metrics,
                now: now,
                balanceText: "--",
                grantedText: "--",
                remainingPercent: 0,
                planName: "API Pay-as-you-go",
                statusNote: "网络异常",
                health: .degraded(message: "无法连接 DeepSeek 余额接口：\(error.localizedDescription)")
            )
        }
    }

    private func makeSnapshot(
        metrics: AggregatedMetrics,
        now: Date,
        balanceText: String,
        grantedText: String,
        remainingPercent: Int,
        planName: String,
        statusNote: String,
        health: ProviderHealth
    ) -> AgentUsageSnapshot {
        let window = QuotaWindow(
            id: "balance",
            label: "API 账户余额",
            resetText: statusNote,
            remainingPercent: remainingPercent,
            valueText: balanceText,
            subLabel: "可用余额"
        )
        return AgentUsageSnapshot(
            kind: .deepseek,
            quotaTitle: "API 账户余额",
            resetText: statusNote,
            capsuleResetText: statusNote,
            remainingPercent: remainingPercent,
            heroValueText: balanceText,
            heroSubLabel: "可用余额",
            quotaWindows: [window],
            dayTokens: metrics.dayTokens,
            monthTokens: metrics.monthTokens,
            totalTokens: metrics.totalTokens,
            planName: planName,
            creditsLabel: "赠金余额",
            creditsValue: grantedText,
            secondaryStatLabel: "接入方式",
            resetCountText: "官方 API",
            cost30dUSD: metrics.cost30dUSD,
            cost1dUSD: metrics.cost1dUSD,
            dailyCostSeries: metrics.dailyCostSeries,
            heatmapCells: metrics.heatmapCells,
            health: health,
            updatedAt: now
        )
    }
}
