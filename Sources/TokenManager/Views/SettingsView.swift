import SwiftUI

struct SettingsView: View {
    @Bindable var appState: AppState
    @State private var deepSeekKeyInput: String = ""
    @State private var savedToast: String?

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("偏好设置")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Button("完成") {
                    appState.isSettingsPresented = false
                }
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.14))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .buttonStyle(.plain)
            }

            Divider().overlay(Color.white.opacity(0.10))

            ScrollView {
                VStack(spacing: 10) {
                    GlassCard(padding: 12) {
                        VStack(spacing: 10) {
                            Toggle(isOn: Binding(
                                get: { appState.launchAtLogin },
                                set: { appState.setLaunchAtLogin($0) }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("开机自动启动")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.white)
                                    Text("登录 macOS 后自动常驻顶部菜单栏")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.white.opacity(0.48))
                                }
                            }
                            .toggleStyle(.switch)

                            Divider().overlay(Color.white.opacity(0.08))

                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("菜单栏展示策略")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.white)
                                    Text("决定顶部菜单栏默认展示哪个 Agent 额度")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.white.opacity(0.48))
                                }
                                Spacer()
                                Picker("", selection: $appState.capsuleMode) {
                                    ForEach(CapsuleDisplayMode.allCases) { mode in
                                        Text(mode.title).tag(mode)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 155)
                            }

                            Divider().overlay(Color.white.opacity(0.08))

                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("自动刷新频率")
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(.white)
                                    Text("本地日志已开启实时监听，此处控制网络接口轮询间隔")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.white.opacity(0.48))
                                }
                                Spacer()
                                Picker("", selection: $appState.refreshIntervalMinutes) {
                                    Text("每 5 分钟").tag(5)
                                    Text("每 10 分钟").tag(10)
                                    Text("每 30 分钟").tag(30)
                                    Text("仅手动").tag(0)
                                }
                                .labelsHidden()
                                .frame(width: 112)
                            }

                            Divider().overlay(Color.white.opacity(0.08))

                            Toggle(isOn: $appState.lowQuotaAlertEnabled) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("低额度系统通知预警")
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(.white)
                                    Text("剩余额度降至 ≤ \(appState.warningThresholdPercent)% / ≤ \(appState.criticalThresholdPercent)% 时推送 macOS 通知")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.white.opacity(0.48))
                                }
                            }
                            .toggleStyle(.switch)

                            Divider().overlay(Color.white.opacity(0.08))

                            HStack {
                                Text("全局唤起快捷键")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text("⌘ ⇧ U")
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.white.opacity(0.12))
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                                    .foregroundStyle(.white)
                            }
                        }
                    }

                    GlassCard(padding: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("启用的 Coding Agent")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white)
                            ForEach(AgentKind.allCases) { kind in
                                Toggle(isOn: Binding(
                                    get: { appState.enabledAgents.contains(kind) },
                                    set: { isOn in
                                        if isOn {
                                            appState.enabledAgents.insert(kind)
                                        } else if appState.enabledAgents.count > 1 {
                                            appState.enabledAgents.remove(kind)
                                        }
                                        appState.onCapsuleSummaryChanged?()
                                    }
                                )) {
                                    Text(kind.displayName)
                                        .font(.system(size: 12))
                                        .foregroundStyle(.white.opacity(0.9))
                                }
                                .toggleStyle(.switch)
                            }
                        }
                    }

                    GlassCard(padding: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("API 凭证管理（应用私有配置）")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white)

                            HStack(spacing: 8) {
                                SecureField("DeepSeek API Key (sk-...)", text: $deepSeekKeyInput)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 11))
                                Button("保存") {
                                    guard !deepSeekKeyInput.isEmpty else { return }
                                    appState.saveCredential(deepSeekKeyInput, for: .deepseek)
                                    deepSeekKeyInput = ""
                                    savedToast = "已保存到应用本地配置"
                                }
                                .font(.system(size: 11, weight: .medium))
                                .buttonStyle(.borderedProminent)
                            }

                            if let savedToast {
                                Text(savedToast)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                }
            }

            HStack {
                Text("TokenManager v1.0.0 · Swift Native")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
                Button("退出应用") {
                    NSApp.terminate(nil)
                }
                .font(.system(size: 11.5))
                .foregroundStyle(.red.opacity(0.85))
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.06, green: 0.07, blue: 0.10).opacity(0.96))
    }
}
