import Foundation
import Observation
import ServiceManagement
import SwiftUI

@Observable
@MainActor
public final class AppState {
    public var activeTab: PanelTab = .agent(.codex)
    public var isPinned: Bool = false {
        didSet { onPinChanged?(isPinned) }
    }
    public var isPanelVisible: Bool = true
    public var isSettingsPresented: Bool = false
    public var isRefreshing: Bool = false

    public var capsuleMode: CapsuleDisplayMode = .selected {
        didSet { onCapsuleSummaryChanged?() }
    }
    public var heatmapGranularity: HeatmapGranularity = .daily
    public var refreshIntervalMinutes: Int = 10
    public var lowQuotaAlertEnabled: Bool = true
    public var warningThresholdPercent: Int = 20
    public var criticalThresholdPercent: Int = 10
    public var launchAtLogin: Bool = false

    public var enabledAgents: Set<AgentKind> = Set(AgentKind.allCases)
    public var snapshots: [AgentKind: AgentUsageSnapshot] = [:]
    public var lastUpdated: Date = Date()

    public var onPinChanged: ((Bool) -> Void)?
    public var onTogglePanelRequested: (() -> Void)?
    public var onCollapsePanelRequested: (() -> Void)?
    public var onCapsuleSummaryChanged: (() -> Void)?

    private let registry: ProviderRegistry
    private let keychain: KeychainStore

    public init(
        registry: ProviderRegistry = .makeDefaultMock(),
        keychain: KeychainStore = KeychainStore()
    ) {
        self.registry = registry
        self.keychain = keychain
        self.launchAtLogin = SMAppService.mainApp.status == .enabled
        // Pre-populate synchronously with deterministic mock data so first frame is never blank.
        Task { await self.refreshAll() }
    }

    public var orderedEnabledAgents: [AgentKind] {
        AgentKind.allCases.filter { enabledAgents.contains($0) }
    }

    public var totalDayTokens: Int64 {
        orderedEnabledAgents.compactMap { snapshots[$0]?.dayTokens }.reduce(0, +)
    }

    public var totalMonthTokens: Int64 {
        orderedEnabledAgents.compactMap { snapshots[$0]?.monthTokens }.reduce(0, +)
    }

    public var totalCost30dUSD: Double {
        orderedEnabledAgents.compactMap { snapshots[$0]?.cost30dUSD }.reduce(0, +)
    }

    public var degradedCount: Int {
        orderedEnabledAgents.compactMap { snapshots[$0] }.filter { !$0.health.isHealthy }.count
    }

    /// Resolves which agent should be summarized in the floating capsule and menu bar.
    public var capsuleTargetSnapshot: AgentUsageSnapshot? {
        let activeList = orderedEnabledAgents.compactMap { snapshots[$0] }
        guard !activeList.isEmpty else { return nil }

        switch capsuleMode {
        case .selected:
            if case .agent(let kind) = activeTab, let snap = snapshots[kind], enabledAgents.contains(kind) {
                return snap
            }
            return snapshots[.codex] ?? activeList.first
        case .mostUrgent:
            return activeList.min { $0.remainingPercent < $1.remainingPercent }
        }
    }

    public var mergedOverviewHeatmap: [HeatmapCell] {
        let allMaps = orderedEnabledAgents.compactMap { snapshots[$0]?.heatmapCells }
        guard let template = allMaps.first else { return [] }
        return template.indices.map { idx in
            let cell = template[idx]
            let summedTokens = allMaps.reduce(Int64(0)) { acc, map in
                idx < map.count ? acc + map[idx].tokens : acc
            }
            let level: Int
            switch summedTokens {
            case 0: level = 0
            case ..<8_000_000: level = 1
            case ..<20_000_000: level = 2
            case ..<36_000_000: level = 3
            default: level = 4
            }
            return HeatmapCell(
                id: cell.id,
                row: cell.row,
                col: cell.col,
                dateLabel: cell.dateLabel,
                tokens: summedTokens,
                level: level
            )
        }
    }

    public func refreshAll() async {
        isRefreshing = true
        let fetched = await registry.fetchAll()
        // Preserve any simulated expired state during M1 if already toggled
        var merged = fetched
        for (kind, existing) in snapshots {
            if case .sessionExpired = existing.health, let fresh = fetched[kind] {
                merged[kind] = fresh.withHealth(existing.health)
            }
        }
        snapshots = merged
        lastUpdated = Date()
        isRefreshing = false
        onCapsuleSummaryChanged?()
    }

    public func toggleSimulatedGrokExpiry() {
        guard let grok = snapshots[.grok] else { return }
        if grok.health.isHealthy {
            snapshots[.grok] = grok.withHealth(.sessionExpired(message: "Grok 网页登录态已过期，当前展示本地缓存快照。"))
        } else {
            snapshots[.grok] = grok.withHealth(.healthy)
        }
        onCapsuleSummaryChanged?()
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLogin = enabled
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Unpackaged swift run executables may not support SMAppService registration until bundled as .app.
        }
    }

    public func saveCredential(_ secret: String, for kind: AgentKind) {
        try? keychain.saveSecret(secret, account: "\(kind.rawValue).credential")
    }

    public func hasCredential(for kind: AgentKind) -> Bool {
        (try? keychain.readSecret(account: "\(kind.rawValue).credential")) != nil
    }

    public var formattedLastUpdated: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return "更新于 \(formatter.string(from: lastUpdated))"
    }

    public static func statusColor(for remainingPercent: Int) -> Color {
        if remainingPercent <= 20 {
            return Color(red: 0.98, green: 0.42, blue: 0.48)
        } else if remainingPercent <= 50 {
            return Color(red: 0.98, green: 0.76, blue: 0.24)
        } else {
            return Color(red: 0.20, green: 0.86, blue: 0.52)
        }
    }
}
