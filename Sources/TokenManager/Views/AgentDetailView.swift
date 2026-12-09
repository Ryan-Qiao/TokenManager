import SwiftUI

struct AgentDetailView: View {
    @Bindable var appState: AppState
    let snapshot: AgentUsageSnapshot
    @State private var hoveredCostPoint: CostPoint?
    @State private var costHoverX: CGFloat = 0

    var body: some View {
        let isExpired = !snapshot.health.isHealthy

        VStack(alignment: .leading, spacing: 14) {
            if let warning = snapshot.health.warningMessage {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(warning)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.orange.opacity(0.95))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(snapshot.kind == .deepseek ? "去设置" : "立即刷新") {
                        if snapshot.kind == .deepseek {
                            appState.isSettingsPresented = true
                        } else {
                            Task { await appState.refreshAll() }
                        }
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.orange)
                    .foregroundStyle(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(Color.orange.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            // Agent 标题行
            HStack(spacing: 9) {
                AgentIconView(kind: snapshot.kind, size: 25)
                Text(snapshot.kind.displayName)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
            }

            // 左侧无边框多周期额度区 + 右侧轻质账户卡
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 11) {
                    ForEach(Array(snapshot.quotaWindows.enumerated()), id: \.element.id) { idx, window in
                        let winColor = AppState.statusColor(for: window.remainingPercent)
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(window.label)
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.88))
                                Spacer()
                                Text(window.resetText)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.white.opacity(0.56))
                            }

                            HStack(alignment: .firstTextBaseline) {
                                Text(isExpired ? "--" : window.valueText)
                                    .font(.system(size: idx == 0 && snapshot.quotaWindows.count == 1 ? 28 : 23, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white)
                                Text(isExpired ? "暂不可用" : window.subLabel)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.white.opacity(0.62))
                                Spacer()
                                if window.subLabel != "Tokens" {
                                    Text("已用 \(window.usedPercent)%")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.white.opacity(0.62))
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
                                .frame(height: 6.5)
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

                // 右侧账户轻质卡片
                GlassCard(padding: 14) {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("账户")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.white.opacity(0.58))
                            Text(snapshot.planName)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }

                        if snapshot.creditsValue.count > 6 {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(snapshot.creditsLabel)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.58))
                                Text(isExpired ? "过期" : snapshot.creditsValue)
                                    .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(isExpired ? .orange : .white)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                        } else {
                            HStack {
                                Text(snapshot.creditsLabel)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.white.opacity(0.58))
                                Spacer()
                                Text(isExpired ? "过期" : snapshot.creditsValue)
                                    .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(isExpired ? .orange : .white)
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: 4)

                        HStack {
                            AgentIconView(kind: snapshot.kind, size: 32)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(snapshot.secondaryStatLabel)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.white.opacity(0.55))
                                Text(snapshot.resetCountText)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                    .frame(minHeight: 124)
                }
                .frame(width: 184)
            }

            // 成本估算区（无边框，悬浮 Tooltip 跟随鼠标，绝不撑开布局）
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("成本估算")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.68))
                    Text(TokenFormatter.formatUSD(snapshot.cost30dUSD, compact: true))
                        .font(.system(size: 21, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                    Text("近 30 天")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.52))
                }
                .frame(width: 100, alignment: .leading)

                costBarChart
                    .frame(height: 58)

                VStack(alignment: .trailing, spacing: 3) {
                    Text("近 1 天")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.68))
                    Text(TokenFormatter.formatUSD(snapshot.cost1dUSD, compact: false).replacingOccurrences(of: "US", with: ""))
                        .font(.system(size: 19, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                    Text("估算值")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.52))
                }
                .frame(width: 86, alignment: .trailing)
            }
            .zIndex(5)

            // Token 活动热力图区
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Token 活动")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                    Spacer()
                    HStack(spacing: 2) {
                        ForEach(HeatmapGranularity.allCases) { mode in
                            Button(mode.rawValue) {
                                appState.heatmapGranularity = mode
                            }
                            .font(.system(size: 12.5, weight: appState.heatmapGranularity == mode ? .semibold : .regular))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(
                                appState.heatmapGranularity == mode
                                    ? Color.white.opacity(0.22)
                                    : Color.clear
                            )
                            .foregroundStyle(
                                appState.heatmapGranularity == mode
                                    ? .white
                                    : .white.opacity(0.58)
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

        return GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(points) { point in
                        let isZero = point.costUSD <= 0.0001
                        let isRecent = point.id >= points.count - 4
                        let isHovered = hoveredCostPoint?.id == point.id
                        let barHeight: CGFloat = isZero
                            ? 3.5
                            : max(7, min(54, CGFloat(point.costUSD / maxCost) * 54))

                        RoundedRectangle(cornerRadius: 3)
                            .fill(
                                isHovered
                                    ? snapshot.kind.accentColor
                                    : (isZero
                                        ? Color.white.opacity(0.15)
                                        : (isRecent ? Color.white.opacity(0.92) : Color.white.opacity(0.42)))
                            )
                            .frame(maxWidth: .infinity)
                            .frame(height: barHeight)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        guard !points.isEmpty, geo.size.width > 0 else { return }
                        let idx = min(points.count - 1, max(0, Int(location.x / geo.size.width * CGFloat(points.count))))
                        hoveredCostPoint = points[idx]
                        costHoverX = location.x
                    case .ended:
                        hoveredCostPoint = nil
                    }
                }

                // 跟随鼠标悬浮胶囊（浮在柱状图上方，绝不挤压热力图）
                if let point = hoveredCostPoint {
                    let clampedX = min(max(costHoverX, 110), geo.size.width - 110)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(snapshot.kind.accentColor)
                            .frame(width: 7, height: 7)
                        Text("\(point.dateLabel) · \(TokenFormatter.formatUSD(point.costUSD).replacingOccurrences(of: "US", with: "")) · \(TokenFormatter.formatTokens(point.tokens))")
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white)
                            .fixedSize()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color(red: 0.06, green: 0.07, blue: 0.11).opacity(0.94))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8))
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
                    .position(x: clampedX, y: -12)
                    .allowsHitTesting(false)
                }
            }
        }
    }

    private func tokenStatColumn(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.56))
            Text(value)
                .font(.system(size: 16.5, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
        }
    }
}
