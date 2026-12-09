import SwiftUI

struct GlassCard<Content: View>: View {
    var padding: CGFloat = 13
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(Color.white.opacity(0.055))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(Color.white.opacity(0.11), lineWidth: 0.8)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct MainPanelView: View {
    @Bindable var appState: AppState

    var body: some View {
        ZStack {
            VisualEffectView(material: .fullScreenUI, blendingMode: .behindWindow, cornerRadius: 24, tintAlpha: 0.26)

            VStack(spacing: 14) {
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
                                    .frame(maxWidth: .infinity, minHeight: 340)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                footerBar
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)

            if appState.isSettingsPresented {
                SettingsView(appState: appState)
                    .transition(.opacity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .preferredColorScheme(.dark)
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            if appState.isPinned {
                Text("已置顶")
                    .font(.system(size: 10.5, weight: .medium))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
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
            .help("隐藏面板")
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

            HStack(spacing: 6) {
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
            HStack(spacing: 6) {
                if let systemIcon {
                    Image(systemName: systemIcon)
                        .font(.system(size: 14))
                }
                if let agentKind {
                    AgentIconView(kind: agentKind, size: 21)
                }
                Text(title)
                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6.5)
            .foregroundStyle(isSelected ? .white : .white.opacity(0.74))
            .background(isSelected ? Color.white.opacity(0.22) : Color.black.opacity(0.20))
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
                    .font(.system(size: 12.5))
                    .foregroundStyle(.white.opacity(0.5))

                if appState.degradedCount > 0 {
                    Text("· \(appState.degradedCount) 项需重新验证")
                        .font(.system(size: 12.5))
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
