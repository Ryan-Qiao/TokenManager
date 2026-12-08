import SwiftUI

struct OverviewView: View {
    @Bindable var appState: AppState

    var body: some View {
        VStack(spacing: 10) {
            // 汇总指标三栏
            HStack(spacing: 8) {
                summaryMetricCard(
                    title: "近 1 天总 Tokens",
                    value: TokenFormatter.formatTokens(appState.totalDayTokens),
                    accent: .white
                )
                summaryMetricCard(
                    title: "30 天总 Tokens",
                    value: TokenFormatter.formatTokens(appState.totalMonthTokens),
                    accent: .white
                )
                summaryMetricCard(
                    title: "30 天估算成本",
                    value: TokenFormatter.formatUSD(appState.totalCost30dUSD, compact: true),
                    accent: Color(red: 0.34, green: 0.90, blue: 0.64)
                )
            }

            // 各 Agent 额度一览
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("各 Agent 额度一览（点击查看详情）")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.48))
                    Spacer()
                    Text("\(appState.orderedEnabledAgents.count) 个已启用")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .padding(.horizontal, 2)

                ForEach(appState.orderedEnabledAgents) { kind in
                    if let snap = appState.snapshots[kind] {
                        agentOverviewRow(snap)
                    }
                }
            }

            // 全局合并热力图
            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("全局 Token 活动")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.9))
                        Spacer()
                        Text("已合并 \(appState.orderedEnabledAgents.count) 个 Agent")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    HeatmapView(
                        cells: appState.mergedOverviewHeatmap,
                        accentColor: Color(red: 0.22, green: 0.74, blue: 0.97),
                        granularity: .daily
                    )
                }
            }
        }
    }

    private func summaryMetricCard(title: String, value: String, accent: Color) -> some View {
        GlassCard(padding: 11) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
                Text(value)
                    .font(.system(size: 17, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func agentOverviewRow(_ snap: AgentUsageSnapshot) -> some View {
        let isExpired = !snap.health.isHealthy
        let barColor = isExpired ? Color.orange : AppState.statusColor(for: snap.remainingPercent)

        return Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                appState.activeTab = .agent(snap.kind)
                appState.onCapsuleSummaryChanged?()
            }
        } label: {
            GlassCard(padding: 10) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(barColor)
                                .frame(width: 7, height: 7)
                            Text(snap.kind.displayName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                            Text(snap.planName)
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.48))
                            Spacer()
                            Text(isExpired ? "登录态已过期" : snap.resetText)
                                .font(.system(size: 11))
                                .foregroundStyle(isExpired ? Color.orange : .white.opacity(0.48))
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.white.opacity(0.10))
                                Capsule()
                                    .fill(barColor.gradient)
                                    .frame(width: geo.size.width * CGFloat(isExpired ? 100 : snap.remainingPercent) / 100.0)
                                    .opacity(isExpired ? 0.45 : 1.0)
                            }
                        }
                        .frame(height: 5)
                    }

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(isExpired ? "需验证" : snap.heroValueText)
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(isExpired ? Color.orange : .white)
                        Text("\(TokenFormatter.formatUSD(snap.cost1dUSD, compact: false))/日")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    .frame(width: 78, alignment: .trailing)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
