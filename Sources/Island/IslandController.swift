import AppKit
import SwiftUI

/// A borderless window that can take typing without bringing the app forward.
final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { MainActor.assumeIsolated { IslandState.shared.close() } }

    /// There is no menu bar, so the usual editing keys are handled here.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let keys = ["a": "selectAll:", "c": "copy:", "v": "paste:", "x": "cut:", "z": "undo:"]
        if event.modifierFlags.contains(.command), let key = event.charactersIgnoringModifiers, let name = keys[key],
           NSApp.sendAction(NSSelectorFromString(name), to: nil, from: self) { return true }
        return super.performKeyEquivalent(with: event)
    }
}

final class IslandHost: NSHostingView<IslandView> {
    var onScroll: ((NSEvent) -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func scrollWheel(with event: NSEvent) { onScroll?(event); super.scrollWheel(with: event) }
}

/// Places the island at the top of the screen and opens and closes it as the pointer comes and goes.
/// The window is a fixed clear canvas; the island changes size inside it.
@MainActor
final class IslandController {
    static var shared: IslandController?

    nonisolated static let openDelay = 0.09, closeDelay = 0.28

    let panel: IslandPanel
    private let host: IslandHost
    private let state = IslandState.shared
    private let canvas = CGSize(width: 480, height: 460)
    private var screen = NSScreen.main ?? NSScreen.screens[0]
    private var monitors: [Any] = []
    private var poll: Timer?
    private var openWork: DispatchWorkItem?
    private var closeWork: DispatchWorkItem?
    private var inside = false
    /// After switching to a shorter page the pointer can be below the island without having moved.
    /// The taller outline counts as inside until the pointer comes back or leaves it.
    private var held: CGSize?
    private var scroll = CGSize.zero
    private var scrolled = false
    /// Set while a system sheet such as Touch ID is up.
    var holdOpen = false
    /// Replaced in tests, which have no hand on the trackpad.
    var pointer: () -> NSPoint = { NSEvent.mouseLocation }
    var pressed: () -> Bool = { NSEvent.pressedMouseButtons != 0 }

    init() {
        panel = IslandPanel(contentRect: NSRect(origin: .zero, size: canvas), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        host = IslandHost(rootView: IslandView())
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: canvas)
        panel.contentView = host
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.ignoresMouseEvents = true
        panel.title = AppInfo.name
        Self.shared = self
        host.onScroll = { [weak self] in self?.scrolled($0) }
        // Set once and never changed: macOS ignores a switch between the full screen kinds on a window that is showing.
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        layout()
        panel.orderFrontRegardless()

        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp]
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: moves) { _ in MainActor.assumeIsolated { IslandController.shared?.pointerMoved() } } as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: moves) { e in MainActor.assumeIsolated { IslandController.shared?.pointerMoved() }; return e } as Any)
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { IslandController.shared?.layout() }
        }
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { IslandController.shared?.checkFullScreen() }
            }
        }
        // The right-click menu reaches past the island, which must not close under it.
        NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { IslandController.shared?.holdOpen = true }
        }
        NotificationCenter.default.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { IslandController.shared?.sheetEnded() }
        }
    }

    // MARK: Full screen

    /// True while a full screen app fills the island's display.
    var fullScreen = false { didSet { if fullScreen != oldValue { summoned = false; pointerMoved(); updateVisible() } } }
    /// Set by reaching for the top edge, until the pointer goes back down.
    private var summoned = false
    private(set) var visible = true
    private var checks: [DispatchWorkItem] = []

    /// Out of sight in full screen, unless the setting keeps it there or something is open.
    var concealed: Bool { fullScreen && !Prefs.shared.fullScreen && !summoned && state.mode == .closed }

    /// Looks again as the full screen animation ends, because the news comes before it does.
    func checkFullScreen() {
        checks.forEach { $0.cancel() }
        checks = [0, 0.4, 1.2].map { delay in
            let work = DispatchWorkItem { MainActor.assumeIsolated { if let c = IslandController.shared { c.fullScreen = FullScreen.on(c.screen) } } }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            return work
        }
    }

    func updateVisible() {
        guard visible == concealed else { return }
        visible = !concealed
        if visible { panel.orderFrontRegardless() }
        if Demo.on { NSLog("Island \(visible ? "visible" : "hidden"), \(state.mode), full screen \(fullScreen)") }
        NSAnimationContext.runAnimationGroup { $0.duration = 0.16; panel.animator().alphaValue = visible ? 1 : 0 }
    }

    private func reach(_ p: NSPoint) {
        guard fullScreen, !Prefs.shared.fullScreen, state.mode == .closed else { return }
        let top = screen.frame.maxY
        let across = (screen.frame.minX...screen.frame.maxX).contains(p.x) && p.y <= top + 1
        if !summoned { summoned = across && p.y >= top - 2 && !pressed() } else if !across || p.y < top - state.bar - 6 { summoned = false }
        updateVisible()
    }

    // MARK: Place

    func layout() {
        let screens = NSScreen.screens
        guard let first = screens.first else { return }
        let builtIn = screens.first { $0.safeAreaInsets.top > 0 } ?? screens.first { CGDisplayIsBuiltin($0.displayID) != 0 }
        switch Prefs.shared.display {
        case "Built-in display": screen = builtIn ?? first
        case "Main display": screen = first
        default: screen = screens.first { $0.safeAreaInsets.top > 0 } ?? first
        }
        // Another display can have its own full screen app.
        checkFullScreen()
        var center = screen.frame.midX
        if screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            state.notchWidth = max(120, right.minX - left.maxX)
            state.bar = screen.safeAreaInsets.top
            center = (left.maxX + right.minX) / 2
        } else {
            let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
            state.notchWidth = 190
            state.bar = (22...44).contains(menuBar) ? menuBar : 26
        }
        panel.setFrame(NSRect(x: (center - canvas.width / 2).rounded(), y: screen.frame.maxY - canvas.height, width: canvas.width, height: canvas.height), display: true)
    }

    var currentScreen: NSScreen { screen }

    func outline(_ size: CGSize) -> CGRect {
        // Runs a point past the top edge, where the pointer rests after a flick upwards.
        CGRect(x: panel.frame.midX - size.width / 2, y: screen.frame.maxY - size.height, width: size.width, height: size.height + 1)
    }

    // MARK: Pointer

    func pointerMoved() {
        let p = pointer()
        reach(p)
        if outline(state.size).contains(p) { held = nil }
        let now = !concealed && (outline(state.size).contains(p) || held.map { outline($0).contains(p) } == true)
        // A drag that began on a slider keeps the island open until it is let go.
        if !now, inside, pressed() { return }
        if now != inside { inside = now; now ? entered() : left() }
    }

    private func entered() {
        closeWork?.cancel()
        panel.ignoresMouseEvents = false
        startPolling()
        guard state.mode == .closed, Prefs.shared.hover, !pressed() else { return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.inside, self.state.mode == .closed else { return }
                tap(.levelChange)
                self.state.open(self.state.page)
            }
        }
        openWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.openDelay, execute: work)
    }

    private func left() {
        openWork?.cancel()
        held = nil
        poll?.invalidate(); poll = nil
        panel.ignoresMouseEvents = true
        closeSoon()
    }

    func closeSoon(after delay: Double = closeDelay) {
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.inside, !self.holdOpen, self.state.mode == .page else { return }
                self.state.close()
            }
        }
        closeWork?.cancel(); closeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Our own window gets the events while the pointer is over it, so look now and then as well.
    private func startPolling() {
        guard poll == nil else { return }
        let t = Timer(timeInterval: 1 / 30, repeats: true) { _ in MainActor.assumeIsolated { IslandController.shared?.pointerMoved() } }
        RunLoop.main.add(t, forMode: .common)
        poll = t
    }

    func willChangePage(from size: CGSize) {
        guard inside, state.mode == .page else { return }
        held = CGSize(width: size.width, height: max(size.height, held?.height ?? 0))
    }

    func sheetEnded() { holdOpen = false; if !inside { closeSoon() } }

    func didClose() {
        held = nil
        if panel.isKeyWindow { giveBackKeyboard() }
        // The closed island is smaller, so the pointer may be outside it now.
        DispatchQueue.main.async { MainActor.assumeIsolated { IslandController.shared?.pointerMoved() } }
    }

    /// macOS only returns typing to the app in front when the window that has it goes away.
    private func giveBackKeyboard() {
        panel.makeFirstResponder(nil)
        let empty = IslandPanel(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        empty.alphaValue = 0
        empty.isReleasedWhenClosed = false
        empty.makeKeyAndOrderFront(nil)
        empty.orderOut(nil)
    }

    // MARK: Two-finger swipes

    private func scrolled(_ e: NSEvent) {
        guard Prefs.shared.swipe, e.momentumPhase.isEmpty else { return }
        if e.phase == .began { scroll = .zero; scrolled = false }
        guard !scrolled else { return }
        scroll.width += e.scrollingDeltaX; scroll.height += e.scrollingDeltaY
        guard abs(scroll.width) > 70, abs(scroll.width) > abs(scroll.height) * 1.5 else { return }
        scrolled = true
        tap()
        if state.mode == .closed || state.page == .playing {
            scroll.width < 0 ? Media.shared.next() : Media.shared.previous()
        } else if state.mode == .page, let i = Page.allCases.firstIndex(of: state.page) {
            let j = i + (scroll.width < 0 ? 1 : -1)
            if Page.allCases.indices.contains(j) { state.open(Page.allCases[j]) }
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID { (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0 }
}
