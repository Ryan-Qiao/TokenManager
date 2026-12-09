import SwiftUI

struct AgentDetailView: View {
    @Bindable var appState: AppState
    let snapshot: AgentUsageSnapshot
    @State private var hoveredCostPoint: CostPoint?

    var body: some View {
        let isExpired = !snapshot.health.isHealthy

        VStack(alignment: .leading, spacing: 14) {
            if let warning = snapshot.health.warningMessage {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(warning)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.orange.opacity(0.95))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(snapshot.kind == .deepseek ? "去设置" : "立即刷新") {
                        if snapshot.kind == .deepseek {
                            appState.isSettingsPresented = true
                        } else {
                            Task { await appState.refreshAll() }
                        }
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.orange)
                    .foregroundStyle(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(Color.orange.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            // Agent 标题行（无边框，对齐参考图）
            HStack(spacing: 9) {
                AgentIconView(kind: snapshot.kind, size: 24)
                Text(snapshot.kind.displayName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
            }

            // 左侧无边框多周期额度区（5小时限额 + 周限额等） + 右侧轻质账户卡
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 11) {
                    ForEach(Array(snapshot.quotaWindows.enumerated()), id: \.element.id) { idx, window in
                        let winColor = AppState.statusColor(for: window.remainingPercent)
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(window.label)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.85))
                                Spacer()
                                Text(window.resetText)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.52))
                            }

                            HStack(alignment: .firstTextBaseline) {
                                Text(isExpired ? "--" : window.valueText)
                                    .font(.system(size: idx == 0 && snapshot.quotaWindows.count == 1 ? 26 : 21, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white)
                                Text(isExpired ? "暂不可用" : window.subLabel)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.58))
                                Spacer()
                                if window.subLabel != "Tokens" {
                                    Text("已用 \(window.usedPercent)%")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.white.opacity(0.58))
                                }
                            }

                            if window.subLabel != "Tokens" {
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule()
                                            .fill(Color.white.opacity(0.14))
                                        Capsule()
                                            .fill(winColor.gradient)
                                            .frame(width: isExpired ? 0 : geo.size.width * CGFloat(window.remainingPercent) / 100.0)
                                    }
                                }
                                .frame(height: 6)
                            }
                        }
                    }

                    HStack {
                        tokenStatColumn(title: "近 1 天 Tokens", value: TokenFormatter.formatTokens(snapshot.dayTokens))
                        Spacer()
                        tokenStatColumn(title: "30 天 Tokens", value: TokenFormatter.formatTokens(snapshot.monthTokens))
                        Spacer()
                        tokenStatColumn(title: "累计 Tokens", value: TokenFormatter.formatTokens(snapshot.totalTokens))
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity)

                // 仅账户区保留轻微圆角半透卡片（对齐参考图）
                GlassCard(padding: 13) {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("账户")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.55))
                            Text(snapshot.planName)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }

                        HStack {
                            Text(snapshot.creditsLabel)
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.55))
                            Spacer()
                            Text(isExpired ? "过期" : snapshot.creditsValue)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(isExpired ? .orange : .white)
                        }

                        Spacer(minLength: 4)

                        HStack {
                            AgentIconView(kind: snapshot.kind, size: 30)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(snapshot.secondaryStatLabel)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.white.opacity(0.5))
                                Text(snapshot.resetCountText)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                    .frame(minHeight: 116)
                }
                .frame(width: 158)
            }

            // 成本估算区（无边框，带 16 天底座细条与悬浮详情）
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("成本估算")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.65))
                        Text(TokenFormatter.formatUSD(snapshot.cost30dUSD, compact: true))
                            .font(.system(size: 19, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                        Text("近 30 天")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    .frame(width: 96, alignment: .leading)

                    costBarChart
                        .frame(height: 54)

                    VStack(alignment: .trailing, spacing: 3) {
                        Text("近 1 天")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.65))
                        Text(TokenFormatter.formatUSD(snapshot.cost1dUSD, compact: false).replacingOccurrences(of: "US", with: ""))
                            .font(.system(size: 17, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                        Text("估算值")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    .frame(width: 78, alignment: .trailing)
                }

                if let point = hoveredCostPoint {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(snapshot.kind.accentColor)
                            .frame(width: 6, height: 6)
                        Text("\(point.dateLabel) · \(TokenFormatter.formatUSD(point.costUSD).replacingOccurrences(of: "US", with: "")) · \(TokenFormatter.formatTokens(point.tokens)) Tokens")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.82))
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .transition(.opacity)
                }
            }

            // Token 活动热力图区（无边框，直接浮在液态玻璃上）
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Token 活动")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.88))
                    Spacer()
                    HStack(spacing: 2) {
                        ForEach(HeatmapGranularity.allCases) { mode in
                            Button(mode.rawValue) {
                                appState.heatmapGranularity = mode
                            }
                            .font(.system(size: 11, weight: appState.heatmapGranularity == mode ? .semibold : .regular))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                appState.heatmapGranularity == mode
                                    ? Color.white.opacity(0.22)
                                    : Color.clear
                            )
                            .foregroundStyle(
                                appState.heatmapGranularity == mode
                                    ? .white
                                    : .white.opacity(0.55)
                            )
                            .clipShape(Capsule())
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Capsule())
                }

                HeatmapView(
                    cells: snapshot.heatmapCells,
                    accentColor: snapshot.kind == .codex ? .white : snapshot.kind.accentColor,
                    granularity: appState.heatmapGranularity
                )
            }
        }
    }

    private var costBarChart: some View {
        let points = snapshot.dailyCostSeries
        let maxCost = max(0.01, points.map(\.costUSD).max() ?? 0.01)

        return HStack(alignment: .bottom, spacing: 5) {
            ForEach(points) { point in
                let isZero = point.costUSD <= 0.0001
                let isRecent = point.id >= points.count - 4
                let isHovered = hoveredCostPoint?.id == point.id
                let barHeight: CGFloat = isZero
                    ? 3.5
                    : max(7, min(52, CGFloat(point.costUSD / maxCost) * 52))

                RoundedRectangle(cornerRadius: 3)
                    .fill(
                        isHovered
                            ? snapshot.kind.accentColor
                            : (isZero
                                ? Color.white.opacity(0.14)
                                : (isRecent ? Color.white.opacity(0.92) : Color.white.opacity(0.40)))
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: barHeight)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        if hovering {
                            hoveredCostPoint = point
                        } else if hoveredCostPoint?.id == point.id {
                            hoveredCostPoint = nil
                        }
                    }
            }
        }
    }

    private func tokenStatColumn(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.52))
            Text(value)
                .font(.system(size: 14.5, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
        }
    }
}
