import SwiftUI

struct AgentIconView: View {
    let kind: AgentKind
    var size: CGFloat = 15

    var body: some View {
        ZStack {
            Circle()
                .fill(badgeBackground)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                )

            iconGlyph
                .frame(width: size * 0.62, height: size * 0.62)
        }
        .frame(width: size, height: size)
    }

    private var badgeBackground: LinearGradient {
        switch kind {
        case .codex:
            return LinearGradient(
                colors: [Color(red: 0.10, green: 0.56, blue: 0.42), Color(red: 0.06, green: 0.34, blue: 0.27)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .antigravity:
            return LinearGradient(
                colors: [Color(red: 0.16, green: 0.58, blue: 0.96), Color(red: 0.26, green: 0.32, blue: 0.88)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .deepseek:
            return LinearGradient(
                colors: [Color(red: 0.28, green: 0.40, blue: 0.98), Color(red: 0.18, green: 0.24, blue: 0.78)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .grok:
            return LinearGradient(
                colors: [Color(red: 0.18, green: 0.19, blue: 0.24), Color(red: 0.08, green: 0.09, blue: 0.12)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    @ViewBuilder
    private var iconGlyph: some View {
        switch kind {
        case .codex:
            CodexKnotShape()
                .stroke(Color.white, style: StrokeStyle(lineWidth: max(1.1, size * 0.095), lineCap: .round, lineJoin: .round))
        case .antigravity:
            AntigravityDeltaShape()
                .stroke(Color.white, style: StrokeStyle(lineWidth: max(1.2, size * 0.11), lineCap: .round, lineJoin: .round))
        case .deepseek:
            DeepSeekWaveShape()
                .fill(Color.white)
        case .grok:
            GrokSlashShape()
                .stroke(Color.white, style: StrokeStyle(lineWidth: max(1.2, size * 0.11), lineCap: .round, lineJoin: .round))
        }
    }
}

/// OpenAI / Codex inspired 6-petal geometric rosette
private struct CodexKnotShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) * 0.32
        for i in 0..<6 {
            let angle = CGFloat(i) * (.pi / 3) - .pi / 2
            let petalCenter = CGPoint(
                x: center.x + cos(angle) * r * 0.55,
                y: center.y + sin(angle) * r * 0.55
            )
            path.addEllipse(in: CGRect(
                x: petalCenter.x - r * 0.52,
                y: petalCenter.y - r * 0.52,
                width: r * 1.04,
                height: r * 1.04
            ))
        }
        return path
    }
}

/// Antigravity stylized upward A-delta mark
private struct AntigravityDeltaShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.14, y: rect.maxY - rect.height * 0.12))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.10))
        path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.14, y: rect.maxY - rect.height * 0.12))
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.28, y: rect.maxY - rect.height * 0.30))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - rect.width * 0.28, y: rect.maxY - rect.height * 0.30),
            control: CGPoint(x: rect.midX, y: rect.midY - rect.height * 0.05)
        )
        return path
    }
}

/// DeepSeek stylized whale silhouette
private struct DeepSeekWaveShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        path.move(to: CGPoint(x: rect.minX + w * 0.12, y: rect.midY + h * 0.10))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + w * 0.68, y: rect.minY + h * 0.22),
            control: CGPoint(x: rect.minX + w * 0.32, y: rect.minY + h * 0.12)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - w * 0.08, y: rect.minY + h * 0.16),
            control: CGPoint(x: rect.maxX - w * 0.18, y: rect.minY + h * 0.30)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + w * 0.74, y: rect.midY + h * 0.26),
            control: CGPoint(x: rect.maxX - w * 0.14, y: rect.midY + h * 0.16)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + w * 0.12, y: rect.midY + h * 0.10),
            control: CGPoint(x: rect.minX + w * 0.38, y: rect.maxY - h * 0.08)
        )
        path.closeSubpath()
        return path
    }
}

/// Grok / xAI stylized ring with diagonal slash
private struct GrokSlashShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let inset = min(rect.width, rect.height) * 0.18
        path.addEllipse(in: rect.insetBy(dx: inset, dy: inset))
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.16, y: rect.maxY - rect.height * 0.14))
        path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.14, y: rect.minY + rect.height * 0.14))
        return path
    }
}
