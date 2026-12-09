import Foundation
import UserNotifications

public enum AlertSeverity: String, Sendable {
    case warning
    case critical
}

public struct QuotaAlertEvent: Equatable, Sendable {
    public let agent: AgentKind
    public let windowId: String
    public let windowLabel: String
    public let remainingPercent: Int
    public let resetText: String
    public let severity: AlertSeverity
}

/// Evaluates low-quota thresholds with per-cycle deduplication and dispatches native macOS notifications.
@MainActor
public final class QuotaAlertManager {
    private var notifiedKeys: Set<String> = []
    private var authorizationRequested = false

    public init() {}

    public func requestAuthorizationIfBundled() {
        guard !authorizationRequested, Self.isRunningInAppBundle else { return }
        authorizationRequested = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Evaluates current snapshots against thresholds, returning newly triggered alerts (deduplicated per reset cycle).
    public func evaluate(
        snapshots: [AgentKind: AgentUsageSnapshot],
        enabledAgents: Set<AgentKind>,
        warningThreshold: Int,
        criticalThreshold: Int
    ) -> [QuotaAlertEvent] {
        var triggered: [QuotaAlertEvent] = []

        for kind in AgentKind.allCases where enabledAgents.contains(kind) {
            guard let snap = snapshots[kind], snap.health.isHealthy else { continue }
            for window in snap.quotaWindows {
                // Only alert on percentage-based quota windows (skip absolute Token counters)
                guard window.subLabel != "Tokens", window.valueText.contains("%") else { continue }

                let rem = window.remainingPercent
                let warnKey = "\(kind.rawValue)|\(window.id)|warning"
                let critKey = "\(kind.rawValue)|\(window.id)|critical"

                // Reset deduplication once quota recovers after a cycle reset
                if rem > warningThreshold + 5 {
                    notifiedKeys.remove(warnKey)
                    notifiedKeys.remove(critKey)
                    continue
                }

                if rem <= criticalThreshold {
                    if !notifiedKeys.contains(critKey) {
                        notifiedKeys.insert(critKey)
                        notifiedKeys.insert(warnKey)
                        triggered.append(QuotaAlertEvent(
                            agent: kind,
                            windowId: window.id,
                            windowLabel: window.label,
                            remainingPercent: rem,
                            resetText: window.resetText,
                            severity: .critical
                        ))
                    }
                } else if rem <= warningThreshold {
                    if !notifiedKeys.contains(warnKey) {
                        notifiedKeys.insert(warnKey)
                        triggered.append(QuotaAlertEvent(
                            agent: kind,
                            windowId: window.id,
                            windowLabel: window.label,
                            remainingPercent: rem,
                            resetText: window.resetText,
                            severity: .warning
                        ))
                    }
                }
            }
        }

        return triggered
    }

    public func postNotifications(_ events: [QuotaAlertEvent]) {
        guard !events.isEmpty, Self.isRunningInAppBundle else { return }
        requestAuthorizationIfBundled()

        let center = UNUserNotificationCenter.current()
        for event in events {
            let content = UNMutableNotificationContent()
            let levelTag = event.severity == .critical ? "紧急预警" : "额度预警"
            content.title = "TokenManager · \(event.agent.displayName) \(levelTag)"
            let resetSuffix = event.resetText.isEmpty ? "" : "（\(event.resetText)）"
            content.body = "\(event.windowLabel)仅剩 \(event.remainingPercent)%\(resetSuffix)"
            content.sound = .default

            let request = UNNotificationRequest(
                identifier: "tokenmanager.\(event.agent.rawValue).\(event.windowId).\(event.severity.rawValue)",
                content: content,
                trigger: nil
            )
            center.add(request)
        }
    }

    private static var isRunningInAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }
}
