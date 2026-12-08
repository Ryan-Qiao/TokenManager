import AppKit
import SwiftUI

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var cornerRadius: CGFloat = 24
    var tintAlpha: CGFloat = 0.28

    func makeNSView(context: Context) -> NSView {
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.style = .regular
            glass.cornerRadius = cornerRadius
            glass.tintColor = NSColor(calibratedRed: 0.03, green: 0.04, blue: 0.07, alpha: tintAlpha)
            glass.appearance = NSAppearance(named: .darkAqua)
            return glass
        } else {
            let view = NSVisualEffectView()
            view.material = material
            view.blendingMode = blendingMode
            view.state = .active
            view.appearance = NSAppearance(named: .darkAqua)
            view.wantsLayer = true
            view.layer?.cornerRadius = cornerRadius
            view.layer?.masksToBounds = true
            return view
        }
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if #available(macOS 26.0, *), let glass = nsView as? NSGlassEffectView {
            glass.cornerRadius = cornerRadius
            glass.tintColor = NSColor(calibratedRed: 0.03, green: 0.04, blue: 0.07, alpha: tintAlpha)
        } else if let view = nsView as? NSVisualEffectView {
            view.material = material
            view.blendingMode = blendingMode
            view.layer?.cornerRadius = cornerRadius
        }
    }
}
