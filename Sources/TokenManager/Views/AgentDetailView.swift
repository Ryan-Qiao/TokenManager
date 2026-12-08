import Charts
import SwiftUI

struct AgentDetailView: View {
    @Bindable var appState: AppState
    let snapshot: AgentUsageSnapshot

    var body: some View {
        let isExpired = !snapshot.health.isHealthy
        let barColor = AppState.statusColor(for: snapshot.remainingPercent)

        VStack(spacing: 10) {
            if let warning = snapshot.health.warningMessage {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(warning)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.orange.opacity(0.95))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("重新验证") {
                        appState.toggleSimulatedGrokExpiry()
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
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.orange.opacity(0.35), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            // 额度与账户双卡
            HStack(alignment: .top, spacing: 10) {
                // 左卡：周期额度 / 余额
                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(snapshot.quotaTitle)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.82))
                            Spacer()
                            Text(snapshot.resetText)
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.48))
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(isExpired ? "--" : snapshot.heroValueText)
                                    .font(.system(size: 26, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white)
                                Text(isExpired ? "暂不可用" : snapshot.heroSubLabel)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.5))
                                Spacer()
                                Text("已用 \(snapshot.usedPercent)%")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.5))
                            }

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color.white.opacity(0.10))
                                    Capsule()
                                        .fill(barColor.gradient)
                                        .frame(width: isExpired ? 0 : geo.size.width * CGFloat(snapshot.remainingPercent) / 100.0)
                                }
                            }
                            .frame(height: 7)
                        }

                        Divider()
                            .overlay(Color.white.opacity(0.08))

                        HStack {
                            tokenStatColumn(title: "最近一天", value: TokenFormatter.formatTokens(snapshot.dayTokens))
                            Spacer()
                            tokenStatColumn(title: "30 天 Tokens", value: TokenFormatter.formatTokens(snapshot.monthTokens))
                            Spacer()
                            tokenStatColumn(title: "累计 Tokens", value: TokenFormatter.formatTokens(snapshot.totalTokens))
                        }
                    }
                }
                .frame(maxWidth: .infinity)

                // 右卡：账户与订阅方案
                GlassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("账户")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.48))
                            Text(snapshot.planName)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }

                        HStack {
                            Text(snapshot.creditsLabel)
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.48))
                            Spacer()
                            Text(isExpired ? "过期" : snapshot.creditsValue)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(isExpired ? .orange : .white)
                        }

                        Spacer(minLength: 4)

                        Divider()
                            .overlay(Color.white.opacity(0.08))

                        HStack {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.white.opacity(0.92))
                                .frame(width: 38, height: 24)
                                .overlay {
                                    Text(snapshot.kind.shortCode)
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.black)
                                }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                Text("额度重置")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.white.opacity(0.45))
                                Text(snapshot.resetCountText)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                    .frame(minHeight: 138)
                }
                .frame(width: 158)
            }

            // 成本估算卡（含 Swift Charts 柱状图）
            GlassCard {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("成本估算")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.48))
                        Text(TokenFormatter.formatUSD(snapshot.cost30dUSD))
                            .font(.system(size: 17, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                        Text("最近 30 天")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    .frame(width: 118, alignment: .leading)

                    Chart(snapshot.dailyCostSeries) { point in
                        BarMark(
                            x: .value("Day", point.id),
                            y: .value("Cost", point.costUSD)
                        )
                        .foregroundStyle(
                            point.id >= snapshot.dailyCostSeries.count - 4
                                ? Color.white.opacity(0.88)
                                : Color.white.opacity(0.36)
                        )
                        .cornerRadius(2.5)
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .frame(height: 50)

                    VStack(alignment: .trailing, spacing: 3) {
                        Text("最近一天")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.48))
                        Text(TokenFormatter.formatUSD(snapshot.cost1dUSD))
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                        Text("估算值 · 非账单")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    .frame(width: 94, alignment: .trailing)
                }
            }

            // Token 活动热力图卡
            GlassCard {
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
                                        ? Color.white.opacity(0.20)
                                        : Color.clear
                                )
                                .foregroundStyle(
                                    appState.heatmapGranularity == mode
                                        ? .white
                                        : .white.opacity(0.5)
                                )
                                .clipShape(Capsule())
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(2)
                        .background(Color.white.opacity(0.06))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                        .clipShape(Capsule())
                    }

                    HeatmapView(
                        cells: snapshot.heatmapCells,
                        accentColor: snapshot.kind.accentColor,
                        granularity: appState.heatmapGranularity
                    )
                }
            }
        }
    }

    private func tokenStatColumn(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.45))
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
        }
    }
}
