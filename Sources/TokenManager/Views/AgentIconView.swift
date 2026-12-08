import AppKit
import SwiftUI

struct AgentIconView: View {
    let kind: AgentKind
    var size: CGFloat = 20

    var body: some View {
        Group {
            if let nsImage = Self.loadIcon(for: kind) {
                Image(nsImage: nsImage)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size, height: size)
            } else {
                Image(systemName: "sparkles")
                    .font(.system(size: size * 0.7))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
    }

    private static func loadIcon(for kind: AgentKind) -> NSImage? {
        let name = kind.rawValue
        let searchCandidates: [URL?] = [
            Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Icons"),
            Bundle.module.url(forResource: name, withExtension: "png"),
            Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Icons"),
            Bundle.main.url(forResource: name, withExtension: "png")
        ]
        for case let url? in searchCandidates {
            if let image = NSImage(contentsOf: url) {
                return image
            }
        }
        return nil
    }
}
