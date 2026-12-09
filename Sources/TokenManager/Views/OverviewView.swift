import SwiftUI

struct OverviewView: View {
    @Bindable var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 汇总指标三栏（无边框，直接浮在液态玻璃上）
            HStack(spacing: 12) {
                summaryMetric(
                    title: "近 1 天总 Tokens",
                    value: TokenFormatter.formatTokens(appState.totalDayTokens),
                    accent: .white
                )
                Spacer()
                summaryMetric(
                    title: "30 天总 Tokens",
                    value: TokenFormatter.formatTokens(appState.totalMonthTokens),
                    accent: .white
                )
                Spacer()
                summaryMetric(
                    title: "30 天估算成本",
                    value: TokenFormatter.formatUSD(appState.totalCost30dUSD, compact: true),
                    accent: Color(red: 0.34, green: 0.92, blue: 0.64)
                )
            }
            .padding(.horizontal, 2)

            // 各 Agent 额度一览（无边框轻柔底色）
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("各 Agent 额度一览（点击查看详情）")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.white.opacity(0.58))
                    Spacer()
                    Text("\(appState.orderedEnabledAgents.count) 个已启用")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.white.opacity(0.54))
                }
                .padding(.horizontal, 2)

                ForEach(appState.orderedEnabledAgents) { kind in
                    if let snap = appState.snapshots[kind] {
                        agentOverviewRow(snap)
                    }
                }
            }

            // 全局合并热力图（无边框）
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("全局 Token 活动")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                    Spacer()
                    Text("已合并 \(appState.orderedEnabledAgents.count) 个 Agent")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.white.opacity(0.54))
                }
                HeatmapView(
                    cells: appState.mergedOverviewHeatmap,
                    accentColor: Color(red: 0.28, green: 0.78, blue: 0.98),
                    granularity: .daily
                )
            }
        }
    }

    private func summaryMetric(title: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 12.5))
                .foregroundStyle(.white.opacity(0.58))
                .lineLimit(1)
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .monospaced))
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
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
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 7) {
                        AgentIconView(kind: snap.kind, size: 21)
                        Text(snap.kind.displayName)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(snap.planName)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.white.opacity(0.55))
                        Spacer()
                        if isExpired {
                            Text("登录态已过期")
                                .font(.system(size: 12.5))
                                .foregroundStyle(Color.orange)
                        } else if snap.quotaWindows.count > 1 {
                            Text(snap.quotaWindows.map { "\($0.label.replacingOccurrences(of: "限额", with: "")) \($0.valueText)" }.joined(separator: " · "))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.72))
                        } else {
                            Text(snap.resetText)
                                .font(.system(size: 12.5))
                                .foregroundStyle(.white.opacity(0.58))
                        }
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.12))
                            Capsule()
                                .fill(barColor.gradient)
                                .frame(width: geo.size.width * CGFloat(isExpired ? 100 : snap.remainingPercent) / 100.0)
                                .opacity(isExpired ? 0.45 : 1.0)
                        }
                    }
                    .frame(height: 5.5)
                }

                VStack(alignment: .trailing, spacing: 2) {
                    Text(isExpired ? "需验证" : snap.heroValueText)
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(isExpired ? Color.orange : .white)
                    Text("\(TokenFormatter.formatUSD(snap.cost1dUSD, compact: false).replacingOccurrences(of: "US", with: ""))/日")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.54))
                }
                .frame(width: 78, alignment: .trailing)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}
