import AppKit
import SwiftUI

/// A soft light around the edge of the screen, for plugging in and running low.
@MainActor
final class Glow {
    static let shared = Glow()
    enum Tone { case green, red }
    private var window: NSWindow?
    private var turn = 0

    func flash(_ tone: Tone, hold: Double = 1.9) {
        guard let screen = IslandController.shared?.currentScreen else { return }
        turn += 1
        let now = turn
        window?.orderOut(nil)
        let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.isOpaque = false
        w.backgroundColor = .clear
        w.ignoresMouseEvents = true
        w.level = .statusBar
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        w.contentView = NSHostingView(rootView: GlowView(color: Color(nsColor: tone == .green ? .systemGreen : .systemRed)))
        w.setFrame(screen.frame, display: true)
        w.alphaValue = 0
        w.orderFrontRegardless()
        window = w
        NSAnimationContext.runAnimationGroup { $0.duration = 0.7; w.animator().alphaValue = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7 + hold) {
            MainActor.assumeIsolated {
                guard Glow.shared.turn == now else { return }
                NSAnimationContext.runAnimationGroup { $0.duration = 0.7; w.animator().alphaValue = 0 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    MainActor.assumeIsolated { guard Glow.shared.turn == now else { return }; w.orderOut(nil); Glow.shared.window = nil }
                }
            }
        }
    }
}

private struct GlowView: View {
    let color: Color
    var body: some View {
        ZStack {
            Rectangle().stroke(color, lineWidth: 44).blur(radius: 26).opacity(0.75)
            Rectangle().strokeBorder(color, lineWidth: 2)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}
