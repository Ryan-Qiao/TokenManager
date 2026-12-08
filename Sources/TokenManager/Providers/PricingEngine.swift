import Foundation

public struct ModelPricing: Sendable {
    /// USD per 1,000,000 tokens
    public let inputPerMillion: Double
    public let outputPerMillion: Double
    public let cacheReadPerMillion: Double
    public let cacheWritePerMillion: Double

    public init(
        inputPerMillion: Double,
        outputPerMillion: Double,
        cacheReadPerMillion: Double,
        cacheWritePerMillion: Double = 0
    ) {
        self.inputPerMillion = inputPerMillion
        self.outputPerMillion = outputPerMillion
        self.cacheReadPerMillion = cacheReadPerMillion
        self.cacheWritePerMillion = cacheWritePerMillion
    }
}

/// Estimates USD API-equivalent cost from token counts across OpenAI/Codex, Gemini/Antigravity, and DeepSeek models.
public enum PricingEngine {
    public static func pricing(for modelName: String, provider: AgentKind) -> ModelPricing {
        let m = modelName.lowercased()

        // OpenAI / Codex models
        if m.contains("gpt-5") || m.contains("codex") {
            if m.contains("mini") || m.contains("nano") {
                return ModelPricing(inputPerMillion: 0.25, outputPerMillion: 2.00, cacheReadPerMillion: 0.025)
            }
            return ModelPricing(inputPerMillion: 1.50, outputPerMillion: 10.00, cacheReadPerMillion: 0.15)
        }
        if m.contains("o3") || m.contains("o4") {
            return ModelPricing(inputPerMillion: 2.00, outputPerMillion: 8.00, cacheReadPerMillion: 0.50)
        }
        if m.contains("gpt-4.1") || m.contains("gpt-4o") {
            return ModelPricing(inputPerMillion: 2.00, outputPerMillion: 8.00, cacheReadPerMillion: 0.50)
        }

        // Google Gemini / Antigravity models
        if m.contains("gemini") {
            if m.contains("flash-lite") || m.contains("lite") {
                return ModelPricing(inputPerMillion: 0.10, outputPerMillion: 0.40, cacheReadPerMillion: 0.025)
            }
            if m.contains("flash") {
                return ModelPricing(inputPerMillion: 0.30, outputPerMillion: 2.50, cacheReadPerMillion: 0.075)
            }
            // Pro / Neon / Ultra tier
            return ModelPricing(inputPerMillion: 1.25, outputPerMillion: 10.00, cacheReadPerMillion: 0.3125)
        }

        // DeepSeek models
        if m.contains("deepseek") {
            if m.contains("reasoner") || m.contains("r1") {
                return ModelPricing(inputPerMillion: 0.55, outputPerMillion: 2.19, cacheReadPerMillion: 0.14)
            }
            return ModelPricing(inputPerMillion: 0.27, outputPerMillion: 1.10, cacheReadPerMillion: 0.07)
        }

        // Provider defaults
        switch provider {
        case .codex:
            return ModelPricing(inputPerMillion: 1.50, outputPerMillion: 10.00, cacheReadPerMillion: 0.15)
        case .antigravity:
            return ModelPricing(inputPerMillion: 1.25, outputPerMillion: 10.00, cacheReadPerMillion: 0.3125)
        case .deepseek:
            return ModelPricing(inputPerMillion: 0.27, outputPerMillion: 1.10, cacheReadPerMillion: 0.07)
        }
    }

    public static func estimateCostUSD(
        model: String,
        provider: AgentKind,
        inputTokens: Int64,
        outputTokens: Int64,
        cacheReadTokens: Int64 = 0,
        cacheWriteTokens: Int64 = 0
    ) -> Double {
        let p = pricing(for: model, provider: provider)
        // Non-cached input tokens (avoid double-counting when inputTokens includes cacheReadTokens)
        let billableInput = max(0, inputTokens - cacheReadTokens)
        let inputCost = Double(billableInput) / 1_000_000.0 * p.inputPerMillion
        let cacheReadCost = Double(max(0, cacheReadTokens)) / 1_000_000.0 * p.cacheReadPerMillion
        let cacheWriteCost = Double(max(0, cacheWriteTokens)) / 1_000_000.0 * p.cacheWritePerMillion
        let outputCost = Double(max(0, outputTokens)) / 1_000_000.0 * p.outputPerMillion
        return inputCost + cacheReadCost + cacheWriteCost + outputCost
    }
}
