import AppKit
import Foundation
import Observation
import ServiceManagement
import SwiftUI

@Observable
@MainActor
public final class AppState {
    private enum PrefKey {
        static let enabledAgents = "tm.enabledAgents"
        static let capsuleMode = "tm.capsuleMode"
        static let refreshInterval = "tm.refreshIntervalMinutes"
        static let lowQuotaAlertEnabled = "tm.lowQuotaAlertEnabled"
        static let warningThreshold = "tm.warningThresholdPercent"
        static let criticalThreshold = "tm.criticalThresholdPercent"
        static let isPinned = "tm.isPinned"
    }

    public var activeTab: PanelTab = .agent(.codex)
    public var isPinned: Bool = false {
        didSet {
            defaults.set(isPinned, forKey: PrefKey.isPinned)
            onPinChanged?(isPinned)
        }
    }
    public var isPanelVisible: Bool = true
    public var isSettingsPresented: Bool = false
    public var isRefreshing: Bool = false

    public var capsuleMode: CapsuleDisplayMode = .selected {
        didSet {
            defaults.set(capsuleMode.rawValue, forKey: PrefKey.capsuleMode)
            onCapsuleSummaryChanged?()
        }
    }
    public var heatmapGranularity: HeatmapGranularity = .daily
    /// 0 means manual refresh only; otherwise interval in minutes (5 / 10 / 30).
    public var refreshIntervalMinutes: Int = 10 {
        didSet {
            defaults.set(refreshIntervalMinutes, forKey: PrefKey.refreshInterval)
            if backgroundRefreshEnabled {
                restartAutoRefreshTimer()
            }
        }
    }
    public var lowQuotaAlertEnabled: Bool = true {
        didSet {
            defaults.set(lowQuotaAlertEnabled, forKey: PrefKey.lowQuotaAlertEnabled)
            if lowQuotaAlertEnabled {
                alertManager.requestAuthorizationIfBundled()
            }
        }
    }
    public var warningThresholdPercent: Int = 20 {
        didSet { defaults.set(warningThresholdPercent, forKey: PrefKey.warningThreshold) }
    }
    public var criticalThresholdPercent: Int = 10 {
        didSet { defaults.set(criticalThresholdPercent, forKey: PrefKey.criticalThreshold) }
    }
    public var launchAtLogin: Bool = false

    public var enabledAgents: Set<AgentKind> = Set(AgentKind.allCases) {
        didSet {
            defaults.set(enabledAgents.map(\.rawValue), forKey: PrefKey.enabledAgents)
            // If currently viewing a disabled agent, switch cleanly to overview
            if case .agent(let current) = activeTab, !enabledAgents.contains(current) {
                activeTab = .overview
            }
            onCapsuleSummaryChanged?()
        }
    }

    public var snapshots: [AgentKind: AgentUsageSnapshot] = [:]
    public var lastUpdated: Date = Date()

    public var onPinChanged: ((Bool) -> Void)?
    public var onTogglePanelRequested: (() -> Void)?
    public var onCollapsePanelRequested: (() -> Void)?
    public var onCapsuleSummaryChanged: (() -> Void)?

    private let registry: ProviderRegistry
    private let keychain: KeychainStore
    private let defaults: UserDefaults
    private let alertManager: QuotaAlertManager
    private let backgroundRefreshEnabled: Bool
    private var autoRefreshTask: Task<Void, Never>?
    private var wakeObserver: NSObjectProtocol?
    private var logWatcher: LogDirectoryWatcher?

    public init(
        registry: ProviderRegistry? = nil,
        keychain: KeychainStore = KeychainStore(),
        defaults: UserDefaults = .standard,
        alertManager: QuotaAlertManager = QuotaAlertManager(),
        enableBackgroundRefresh: Bool = true
    ) {
        self.defaults = defaults
        self.alertManager = alertManager
        self.backgroundRefreshEnabled = enableBackgroundRefresh

        if let registry {
            self.registry = registry
        } else if let store = try? SQLiteStore() {
            self.registry = .makeLive(store: store, keychain: keychain)
        } else {
            self.registry = .makeDefaultMock()
        }
        self.keychain = keychain

        loadPersistedPreferences()
        self.launchAtLogin = SMAppService.mainApp.status == .enabled

        if lowQuotaAlertEnabled {
            alertManager.requestAuthorizationIfBundled()
        }

        Task { await self.refreshAll() }
        if enableBackgroundRefresh {
            startBackgroundServices()
        }
    }

    private func loadPersistedPreferences() {
        if let savedRaw = defaults.stringArray(forKey: PrefKey.enabledAgents) {
            let parsed = Set(savedRaw.compactMap(AgentKind.init(rawValue:)))
            if !parsed.isEmpty {
                self.enabledAgents = parsed
            }
        }
        if let modeRaw = defaults.string(forKey: PrefKey.capsuleMode),
           let mode = CapsuleDisplayMode(rawValue: modeRaw) {
            self.capsuleMode = mode
        }
        if defaults.object(forKey: PrefKey.refreshInterval) != nil {
            self.refreshIntervalMinutes = defaults.integer(forKey: PrefKey.refreshInterval)
        }
        if defaults.object(forKey: PrefKey.lowQuotaAlertEnabled) != nil {
            self.lowQuotaAlertEnabled = defaults.bool(forKey: PrefKey.lowQuotaAlertEnabled)
        }
        if defaults.object(forKey: PrefKey.warningThreshold) != nil {
            let v = defaults.integer(forKey: PrefKey.warningThreshold)
            if v > 0 { self.warningThresholdPercent = v }
        }
        if defaults.object(forKey: PrefKey.criticalThreshold) != nil {
            let v = defaults.integer(forKey: PrefKey.criticalThreshold)
            if v > 0 { self.criticalThresholdPercent = v }
        }
        if defaults.object(forKey: PrefKey.isPinned) != nil {
            self.isPinned = defaults.bool(forKey: PrefKey.isPinned)
        }
    }

    private func startBackgroundServices() {
        restartAutoRefreshTimer()

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.refreshAll()
            }
        }

        let home = FileManager.default.homeDirectoryForCurrentUser
        let watchPaths = [
            home.appendingPathComponent(".codex", isDirectory: true).path,
            home.appendingPathComponent(".gemini/antigravity/brain", isDirectory: true).path
        ]
        let watcher = LogDirectoryWatcher(debounceSeconds: 2.0) { [weak self] in
            Task { @MainActor in
                await self?.refreshAll()
            }
        }
        watcher.start(paths: watchPaths)
        self.logWatcher = watcher
    }

    private func restartAutoRefreshTimer() {
        autoRefreshTask?.cancel()
        guard refreshIntervalMinutes > 0 else { return }
        let intervalMinutes = refreshIntervalMinutes
        autoRefreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(intervalMinutes * 60))
                guard !Task.isCancelled else { break }
                await self?.refreshAll()
            }
        }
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

    /// Resolves which agent should be summarized in the menu bar.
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
        guard !isRefreshing else { return }
        isRefreshing = true
        let fetched = await registry.fetchAll()
        snapshots = fetched
        lastUpdated = Date()
        isRefreshing = false
        onCapsuleSummaryChanged?()

        if lowQuotaAlertEnabled {
            let alerts = alertManager.evaluate(
                snapshots: fetched,
                enabledAgents: enabledAgents,
                warningThreshold: warningThresholdPercent,
                criticalThreshold: criticalThresholdPercent
            )
            alertManager.postNotifications(alerts)
        }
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
            // Unpackaged swift run executables may not support SMAppService registration until installed in /Applications.
        }
    }

    public func saveCredential(_ secret: String, for kind: AgentKind) {
        try? keychain.saveSecret(secret, account: "\(kind.rawValue).credential")
        Task { await refreshAll() }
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
