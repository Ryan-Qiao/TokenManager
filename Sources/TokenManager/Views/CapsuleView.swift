import SwiftUI

struct CapsuleView: View {
    @Bindable var appState: AppState

    var body: some View {
        let snap = appState.capsuleTargetSnapshot
        let isExpired = snap.map { !$0.health.isHealthy } ?? false
        let ringColor: Color = {
            if isExpired { return Color(red: 0.98, green: 0.74, blue: 0.22) }
            guard let snap else { return Color.green }
            return AppState.statusColor(for: snap.remainingPercent)
        }()

        Button {
            appState.onTogglePanelRequested?()
        } label: {
            HStack(spacing: 9) {
                Circle()
                    .strokeBorder(ringColor, lineWidth: 2.2)
                    .frame(width: 13, height: 13)
                    .shadow(color: ringColor.opacity(0.75), radius: 5)

                Text(capsuleTitle(for: snap))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background {
                ZStack {
                    VisualEffectView(material: .hudWindow, blendingMode: .behindWindow, cornerRadius: 18)
                    Capsule()
                        .fill(Color.black.opacity(0.45))
                    Capsule()
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                }
            }
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func capsuleTitle(for snap: AgentUsageSnapshot?) -> String {
        guard let snap else { return "TokenManager · 点击展开" }
        if !snap.health.isHealthy {
            return "\(snap.kind.displayName) · 登录态已过期"
        }
        let shortQuota = snap.quotaTitle
            .replacingOccurrences(of: "SuperGrok ", with: "")
            .replacingOccurrences(of: "API ", with: "")
        return "\(snap.kind.displayName) · \(shortQuota) \(snap.heroValueText) · \(snap.capsuleResetText)"
    }
}
