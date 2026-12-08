import Foundation
import SwiftUI

public enum AgentKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case codex
    case antigravity
    case deepseek

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .codex: return "Codex"
        case .antigravity: return "Antigravity"
        case .deepseek: return "DeepSeek"
        }
    }

    public var shortCode: String {
        switch self {
        case .codex: return "CX"
        case .antigravity: return "AG"
        case .deepseek: return "DS"
        }
    }

    public var accentColor: Color {
        switch self {
        case .codex: return Color(red: 0.20, green: 0.84, blue: 0.56)
        case .antigravity: return Color(red: 0.22, green: 0.74, blue: 0.97)
        case .deepseek: return Color(red: 0.45, green: 0.50, blue: 0.98)
        }
    }
}

public enum PanelTab: Hashable, Sendable {
    case overview
    case agent(AgentKind)
}

public enum CapsuleDisplayMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case selected
    case mostUrgent

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .selected: return "当前选中 Agent"
        case .mostUrgent: return "最紧迫（剩余最低）"
        }
    }
}

public enum HeatmapGranularity: String, CaseIterable, Identifiable, Sendable {
    case daily = "每天"
    case weekly = "每周"
    case cumulative = "累计"

    public var id: String { rawValue }
}

public enum ProviderHealth: Equatable, Sendable {
    case healthy
    case sessionExpired(message: String)
    case degraded(message: String)

    public var isHealthy: Bool {
        if case .healthy = self { return true }
        return false
    }

    public var warningMessage: String? {
        switch self {
        case .healthy: return nil
        case .sessionExpired(let msg): return msg
        case .degraded(let msg): return msg
        }
    }
}

public struct CostPoint: Identifiable, Sendable {
    public let id: Int
    public let dateLabel: String
    public let costUSD: Double
    public let tokens: Int64

    public init(id: Int, dateLabel: String, costUSD: Double, tokens: Int64) {
        self.id = id
        self.dateLabel = dateLabel
        self.costUSD = costUSD
        self.tokens = tokens
    }
}

public struct HeatmapCell: Identifiable, Sendable {
    public let id: Int
    public let row: Int
    public let col: Int
    public let dateLabel: String
    public let tokens: Int64
    /// Normalized intensity in 0...4
    public let level: Int

    public init(id: Int, row: Int, col: Int, dateLabel: String, tokens: Int64, level: Int) {
        self.id = id
        self.row = row
        self.col = col
        self.dateLabel = dateLabel
        self.tokens = tokens
        self.level = level
    }
}

public struct QuotaWindow: Identifiable, Sendable {
    public let id: String
    public let label: String
    public let resetText: String
    public let remainingPercent: Int
    public let valueText: String
    public let subLabel: String

    public var usedPercent: Int {
        max(0, min(100, 100 - remainingPercent))
    }

    public init(
        id: String,
        label: String,
        resetText: String,
        remainingPercent: Int,
        valueText: String,
        subLabel: String = "剩余"
    ) {
        self.id = id
        self.label = label
        self.resetText = resetText
        self.remainingPercent = remainingPercent
        self.valueText = valueText
        self.subLabel = subLabel
    }
}

public struct AgentUsageSnapshot: Identifiable, Sendable {
    public var id: AgentKind { kind }
    public let kind: AgentKind
    public let quotaTitle: String
    public let resetText: String
    public let capsuleResetText: String
    /// Remaining percentage 0...100 (minimum across quota windows if multiple exist)
    public let remainingPercent: Int
    public let heroValueText: String
    public let heroSubLabel: String
    public let quotaWindows: [QuotaWindow]
    public let dayTokens: Int64
    public let monthTokens: Int64
    public let totalTokens: Int64
    public let planName: String
    public let creditsLabel: String
    public let creditsValue: String
    public let secondaryStatLabel: String
    public let resetCountText: String
    public let cost30dUSD: Double
    public let cost1dUSD: Double
    public let dailyCostSeries: [CostPoint]
    public let heatmapCells: [HeatmapCell]
    public let health: ProviderHealth
    public let updatedAt: Date

    public var usedPercent: Int {
        max(0, min(100, 100 - remainingPercent))
    }

    public init(
        kind: AgentKind,
        quotaTitle: String,
        resetText: String,
        capsuleResetText: String,
        remainingPercent: Int,
        heroValueText: String,
        heroSubLabel: String,
        quotaWindows: [QuotaWindow] = [],
        dayTokens: Int64,
        monthTokens: Int64,
        totalTokens: Int64,
        planName: String,
        creditsLabel: String,
        creditsValue: String,
        secondaryStatLabel: String = "本地会话",
        resetCountText: String,
        cost30dUSD: Double,
        cost1dUSD: Double,
        dailyCostSeries: [CostPoint],
        heatmapCells: [HeatmapCell],
        health: ProviderHealth = .healthy,
        updatedAt: Date = Date()
    ) {
        self.kind = kind
        self.quotaTitle = quotaTitle
        self.resetText = resetText
        self.capsuleResetText = capsuleResetText
        self.remainingPercent = remainingPercent
        self.heroValueText = heroValueText
        self.heroSubLabel = heroSubLabel
        self.quotaWindows = quotaWindows.isEmpty
            ? [QuotaWindow(id: "primary", label: quotaTitle, resetText: resetText, remainingPercent: remainingPercent, valueText: heroValueText, subLabel: heroSubLabel)]
            : quotaWindows
        self.dayTokens = dayTokens
        self.monthTokens = monthTokens
        self.totalTokens = totalTokens
        self.planName = planName
        self.creditsLabel = creditsLabel
        self.creditsValue = creditsValue
        self.secondaryStatLabel = secondaryStatLabel
        self.resetCountText = resetCountText
        self.cost30dUSD = cost30dUSD
        self.cost1dUSD = cost1dUSD
        self.dailyCostSeries = dailyCostSeries
        self.heatmapCells = heatmapCells
        self.health = health
        self.updatedAt = updatedAt
    }

    public func withHealth(_ newHealth: ProviderHealth) -> AgentUsageSnapshot {
        AgentUsageSnapshot(
            kind: kind,
            quotaTitle: quotaTitle,
            resetText: resetText,
            capsuleResetText: capsuleResetText,
            remainingPercent: remainingPercent,
            heroValueText: heroValueText,
            heroSubLabel: heroSubLabel,
            quotaWindows: quotaWindows,
            dayTokens: dayTokens,
            monthTokens: monthTokens,
            totalTokens: totalTokens,
            planName: planName,
            creditsLabel: creditsLabel,
            creditsValue: creditsValue,
            secondaryStatLabel: secondaryStatLabel,
            resetCountText: resetCountText,
            cost30dUSD: cost30dUSD,
            cost1dUSD: cost1dUSD,
            dailyCostSeries: dailyCostSeries,
            heatmapCells: heatmapCells,
            health: newHealth,
            updatedAt: Date()
        )
    }
}

public enum TokenFormatter {
    public static func formatTokens(_ value: Int64) -> String {
        let absVal = Double(abs(value))
        switch absVal {
        case 1_000_000_000...:
            return String(format: "%.1fB", absVal / 1_000_000_000.0)
        case 1_000_000...:
            return String(format: "%.1fM", absVal / 1_000_000.0)
        case 1_000...:
            return String(format: "%.0fK", absVal / 1_000.0)
        default:
            return "\(value)"
        }
    }

    public static func formatUSD(_ value: Double, compact: Bool = false) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = compact ? 0 : 2
        formatter.maximumFractionDigits = compact ? 0 : 2
        let formatted = formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
        return compact ? "$\(formatted)" : "US$\(formatted)"
    }
}
