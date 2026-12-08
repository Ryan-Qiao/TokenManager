import SwiftUI

struct GlassCard<Content: View>: View {
    var padding: CGFloat = 13
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(Color.white.opacity(0.048))
            .overlay(
                RoundedRectangle(cornerRadius: 15)
                    .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 15))
    }
}

struct MainPanelView: View {
    @Bindable var appState: AppState

    var body: some View {
        ZStack {
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow, cornerRadius: 22)
            RoundedRectangle(cornerRadius: 22)
                .fill(Color(red: 0.06, green: 0.07, blue: 0.11).opacity(0.62))

            VStack(spacing: 12) {
                headerBar
                tabStrip

                Group {
                    switch appState.activeTab {
                    case .overview:
                        OverviewView(appState: appState)
                    case .agent(let kind):
                        if let snap = appState.snapshots[kind] {
                            AgentDetailView(appState: appState, snapshot: snap)
                        } else {
                            ProgressView("正在加载 \(kind.displayName)…")
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                footerBar
            }
            .padding(16)

            if appState.isSettingsPresented {
                SettingsView(appState: appState)
                    .transition(.opacity)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .preferredColorScheme(.dark)
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 7)
                    .fill(
                        LinearGradient(
                            colors: [Color.green.opacity(0.28), Color.cyan.opacity(0.25)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 24, height: 24)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7)
                            .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
                    )
                Image(systemName: "gauge.with.dots.needle.67percent")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.mint)
            }

            Text("用量统计")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.white)

            if appState.isPinned {
                Text("已置顶")
                    .font(.system(size: 10, weight: .medium))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.cyan.opacity(0.20))
                    .overlay(Capsule().strokeBorder(Color.cyan.opacity(0.35), lineWidth: 1))
                    .foregroundStyle(.cyan)
                    .clipShape(Capsule())
            }

            Spacer()

            Button {
                appState.isPinned.toggle()
            } label: {
                Image(systemName: appState.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(appState.isPinned ? .cyan : .white.opacity(0.75))
                    .frame(width: 26, height: 26)
                    .background(appState.isPinned ? Color.cyan.opacity(0.22) : Color.white.opacity(0.08))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .help("置顶面板（跨全屏 Space 悬浮）")

            Button {
                appState.onCollapsePanelRequested?()
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.08))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .help("收起至桌面悬浮胶囊")
        }
    }

    private var tabStrip: some View {
        HStack(spacing: 6) {
            tabPill(
                title: "总览",
                dotColor: nil,
                systemIcon: "square.grid.2x2",
                isSelected: appState.activeTab == .overview
            ) {
                appState.activeTab = .overview
                appState.onCapsuleSummaryChanged?()
            }

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                ForEach(appState.orderedEnabledAgents) { kind in
                    let isExpired = appState.snapshots[kind].map { !$0.health.isHealthy } ?? false
                    tabPill(
                        title: kind.displayName,
                        dotColor: isExpired ? .orange : kind.accentColor,
                        systemIcon: nil,
                        isSelected: appState.activeTab == .agent(kind)
                    ) {
                        appState.activeTab = .agent(kind)
                        appState.onCapsuleSummaryChanged?()
                    }
                }
            }
        }
    }

    private func tabPill(
        title: String,
        dotColor: Color?,
        systemIcon: String?,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemIcon {
                    Image(systemName: systemIcon)
                        .font(.system(size: 10.5))
                }
                if let dotColor {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 6.5, height: 6.5)
                }
                Text(title)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(isSelected ? .white : .white.opacity(0.56))
            .background(isSelected ? Color.white.opacity(0.18) : Color.white.opacity(0.045))
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? Color.white.opacity(0.25) : Color.white.opacity(0.09), lineWidth: 1)
            )
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var footerBar: some View {
        HStack {
            HStack(spacing: 6) {
                Text(appState.formattedLastUpdated)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))

                if appState.degradedCount > 0 {
                    Text("· \(appState.degradedCount) 项需重新验证")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                }
            }

            Spacer()

            HStack(spacing: 6) {
                Button {
                    Task { await appState.refreshAll() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.78))
                        .rotationEffect(.degrees(appState.isRefreshing ? 360 : 0))
                        .animation(appState.isRefreshing ? .linear(duration: 0.6).repeatForever(autoreverses: false) : .default, value: appState.isRefreshing)
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.07))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help("立即刷新全部数据")

                Button {
                    appState.isSettingsPresented = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.78))
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.07))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help("偏好设置")
            }
        }
        .padding(.top, 4)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)
        }
    }
}
