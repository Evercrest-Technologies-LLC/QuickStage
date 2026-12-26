// Stands in for an app in full screen, and moves the pointer. Used by full-screen.sh.
//   full-screen window SECONDS     full-screen move X Y   (from the top left; X as a fraction of the width)
import AppKit

let a = CommandLine.arguments
if a[1] == "move" {
    let b = CGDisplayBounds(CGMainDisplayID())
    let p = CGPoint(x: b.width * Double(a[2])!, y: Double(a[3])!)
    for d in [3.0, 0] {
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: p.x + d, y: p.y), mouseButton: .left)?.post(tap: .cghidEventTap)
        usleep(60_000)
    }
    exit(0)
}
MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 700, height: 500), styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false)
    w.title = "Full screen"
    w.backgroundColor = .systemTeal
    w.collectionBehavior = .fullScreenPrimary
    w.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { w.toggleFullScreen(nil) }
    DispatchQueue.main.asyncAfter(deadline: .now() + Double(a[2])!) { print("Was full screen: \(w.styleMask.contains(.fullScreen))"); exit(0) }
    app.run()
}
