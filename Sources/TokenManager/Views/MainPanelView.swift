import SwiftUI

struct GlassCard<Content: View>: View {
    var padding: CGFloat = 13
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: 16)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.08, green: 0.09, blue: 0.13).opacity(0.54),
                                Color(red: 0.04, green: 0.05, blue: 0.08).opacity(0.44)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.22),
                                Color.white.opacity(0.07),
                                Color.white.opacity(0.12)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: Color.black.opacity(0.30), radius: 10, x: 0, y: 5)
    }
}

struct MainPanelView: View {
    @Bindable var appState: AppState

    var body: some View {
        ZStack {
            VisualEffectView(material: .fullScreenUI, blendingMode: .behindWindow, cornerRadius: 24)
            RoundedRectangle(cornerRadius: 24)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.09),
                            Color(red: 0.04, green: 0.05, blue: 0.09).opacity(0.18),
                            Color(red: 0.03, green: 0.04, blue: 0.08).opacity(0.28)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            VStack(spacing: 12) {
                headerBar
                tabStrip

                ScrollView(.vertical, showsIndicators: false) {
                    Group {
                        switch appState.activeTab {
                        case .overview:
                            OverviewView(appState: appState)
                        case .agent(let kind):
                            if let snap = appState.snapshots[kind] {
                                AgentDetailView(appState: appState, snapshot: snap)
                            } else {
                                ProgressView("正在加载 \(kind.displayName)…")
                                    .frame(maxWidth: .infinity, minHeight: 360)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                footerBar
            }
            .padding(16)

            if appState.isSettingsPresented {
                SettingsView(appState: appState)
                    .transition(.opacity)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.36),
                            Color.white.opacity(0.10),
                            Color.white.opacity(0.20)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.1
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 24))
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
                agentKind: nil,
                systemIcon: "square.grid.2x2",
                isSelected: appState.activeTab == .overview
            ) {
                appState.activeTab = .overview
                appState.onCapsuleSummaryChanged?()
            }

            Spacer(minLength: 4)

            HStack(spacing: 5) {
                ForEach(appState.orderedEnabledAgents) { kind in
                    tabPill(
                        title: kind.displayName,
                        agentKind: kind,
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
        agentKind: AgentKind?,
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
                if let agentKind {
                    AgentIconView(kind: agentKind, size: 15)
                }
                Text(title)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .foregroundStyle(isSelected ? .white : .white.opacity(0.68))
            .background(isSelected ? Color.white.opacity(0.20) : Color.black.opacity(0.22))
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? Color.white.opacity(0.32) : Color.white.opacity(0.12), lineWidth: 1)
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
