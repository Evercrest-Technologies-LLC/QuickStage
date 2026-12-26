import AppKit
import SwiftUI

/// Sample content for screenshots: ISLAND_DEMO=clipboard, and ISLAND_WALL=light for a light desktop behind it.
/// Nothing on the Mac is read or changed while it is on.
@MainActor
enum Demo {
    static let scene = ProcessInfo.processInfo.environment["ISLAND_DEMO"]
    static var on: Bool { scene != nil }
    private static var wall: NSWindow?

    static var clips: [Clip] {
        func c(_ kind: Clip.Kind, _ text: String, _ app: String, _ minutes: Double, pinned: Bool = false) -> Clip { Clip(kind: kind, text: text, app: app, date: Date().addingTimeInterval(-minutes * 60), pinned: pinned) }
        return [c(.text, "Thanks, Thursday at 2 works for me.", "Mail", 2), c(.link, "https://example.com/kitchen-tiles", "Safari", 9), c(.photo, "Photo, 1200 x 800", "Preview", 21),
                c(.text, "1420 Ridgeline Road, Suite 200", "Maps", 65, pinned: true), c(.color, "#1C405F", "Figma", 78), c(.text, "Order 48213", "Mail", 96), c(.file, "Invoice 208.pdf", "Finder", 1090)]
    }
    static var undos: [UndoItem] {
        [UndoItem(kind: .move, name: "Invoice 208.pdf", date: Date().addingTimeInterval(-240)), UndoItem(kind: .quit, name: "Notes", bundleID: "com.apple.Notes", date: Date().addingTimeInterval(-720)),
         UndoItem(kind: .trash, name: "Kitchen plan.png", date: Date().addingTimeInterval(-3700))]
    }
    static let airpods = Device(id: "demo", name: "AirPods Pro", connected: true, isAudio: true, left: 90, right: 85, box: 60)

    static func fill(_ m: Media) { if !["closed", "clock"].contains(scene) { m.demo("Cold Air", "Northline", "Music", art, at: 74, of: 201) } }
    static func fill(_ b: Batteries) { b.demo(level: scene == "alert-low" ? 10 : 62, devices: [airpods]) }

    private static var art: NSImage {
        NSImage(size: NSSize(width: 128, height: 128), flipped: false) { r in
            NSGradient(starting: NSColor(red: 0.25, green: 0.5, blue: 0.68, alpha: 1), ending: NSColor(red: 0.1, green: 0.24, blue: 0.4, alpha: 1))?.draw(in: r, angle: -70)
            NSColor.white.setFill()
            NSBezierPath(ovalIn: NSRect(x: 70, y: 70, width: 36, height: 36)).fill()
            return true
        }
    }

    static func play() {
        showWall()
        NSLog("Transparency \(!NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency), motion \(!NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)")
        let state = IslandState.shared
        switch scene ?? "" {
        case "clock": Prefs.shared.clock = true
        case "ride": PhoneActivities.shared.demo(PhoneActivity(id: "ride", title: "4 min away", detail: "Your ride"))
        case "alert-ride": PhoneActivities.shared.announce(PhoneActivity(id: "ride", title: "4 min away", detail: "Your ride"))
        case "alert-alarm": PhoneActivities.shared.announce(PhoneActivity(id: "alarm", title: "Alarm", detail: "7:30 AM"))
        case "alert-power": Batteries.shared.announcePower()
        case "alert-low": Batteries.shared.announceLow()
        case "alert-airpods": Batteries.shared.announce(airpods)
        case "alert-trash": UndoHistory.shared.announce(undos[2])
        case "alert-quit": UndoHistory.shared.announce(undos[1])
        case let s where s.hasPrefix("copy-"):
            if let c = clips.first(where: { "copy-\($0.kind.rawValue)" == s }) { ClipboardHistory.shared.announce(c) }
        case "alert-hidden": PrivacyGuard.shared.set(.sharing)
        case let s where s.hasPrefix("settings-"):
            state.settingsGroup = SettingsGroup.allCases.first { "settings-\($0.rawValue.lowercased())" == s } ?? .general
            state.open(.settings)
        case let s: if let page = Page(rawValue: s) { state.open(page) }
        }
    }

    private static func showWall() {
        guard let name = ProcessInfo.processInfo.environment["ISLAND_WALL"], let screen = NSScreen.screens.first else { return }
        let colors: [Color] = name == "light" ? [.white, Color(white: 0.86), .white] : name == "warm" ? [.orange, .pink, .purple] : [.cyan, .blue, .indigo]
        let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.level = .statusBar
        w.contentView = NSHostingView(rootView: LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing).overlay {
            Circle().fill(.white.opacity(0.35)).frame(width: 260).offset(x: 90, y: -screen.frame.height / 2 + 130)
        }.ignoresSafeArea())
        w.setFrame(screen.frame, display: true)
        w.orderFrontRegardless()
        wall = w
    }
}
