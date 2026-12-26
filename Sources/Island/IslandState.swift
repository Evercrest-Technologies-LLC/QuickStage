import AppKit
import Observation
import SwiftUI

enum Page: String, CaseIterable {
    case playing, clipboard, undo, battery, settings
    var name: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .playing: "play.circle"
        case .clipboard: "clipboard"
        case .undo: "arrow.uturn.backward"
        case .battery: "battery.75percent"
        case .settings: "switch.2"
        }
    }
}

/// Something that shows up by itself and then leaves.
struct IslandAlert {
    struct Action { var title: String; var warm = false; var run: @MainActor () -> Void }
    var title: String
    var detail: String
    var symbol: String
    var tint: Color?
    var value: String?
    var image: NSImage?
    var actions: [Action] = []
    var stays = false
    /// A copy, drawn as what it is: its color, its picture, its kind.
    var clip: Clip?
    var seconds = 6.0
}

@MainActor @Observable
final class IslandState {
    static let shared = IslandState()

    enum Mode { case closed, page, alert }
    var mode = Mode.closed
    var page = Page.playing
    var alert: IslandAlert?

    /// The real camera housing when there is one, otherwise a stand-in of the same size.
    var notchWidth: CGFloat = 190
    var bar: CGFloat = 34

    nonisolated static let width: CGFloat = 300
    nonisolated static let ear: CGFloat = 10
    static var spring: Animation {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? .easeOut(duration: 0.12) : .timingCurve(0.32, 0.72, 0, 1, duration: 0.42)
    }

    var size: CGSize {
        switch mode {
        case .closed: CGSize(width: closedWidth, height: bar)
        case .alert: CGSize(width: max(316, notchWidth + 60), height: bar + 48)
        case .page: CGSize(width: max(Self.width, notchWidth + 60), height: bar + contentHeight)
        }
    }
    var radius: CGFloat { mode == .closed ? 11 : 25 }

    private var closedWidth: CGFloat {
        if PhoneActivities.shared.current != nil { return notchWidth + 72 }
        if Media.shared.isPlaying { return notchWidth + 66 }
        return Prefs.shared.clock ? notchWidth + 100 : notchWidth
    }
    private var contentHeight: CGFloat {
        switch page {
        case .playing: 178
        case .clipboard: ClipboardHistory.shared.pageHeight
        case .undo: 54 + 42 * CGFloat(max(1, min(4, UndoHistory.shared.shown.count)))
        case .battery: 140 + 34 * CGFloat(Batteries.shared.rowCount)
        case .settings: 88 + 32 * CGFloat(settingsGroup.count)
        }
    }
    var settingsGroup = SettingsGroup.general

    private var leaveWork: DispatchWorkItem?

    func open(_ page: Page) {
        leaveWork?.cancel()
        IslandController.shared?.willChangePage(from: size)
        if page == .playing { Media.shared.refresh() }
        if page == .battery { Batteries.shared.refresh() }
        withAnimation(Self.spring) { self.page = page; mode = .page; alert = nil }
        IslandController.shared?.updateVisible()
    }

    func close() {
        leaveWork?.cancel()
        guard mode != .closed else { return }
        withAnimation(Self.spring) { mode = .closed; alert = nil }
        ClipboardHistory.shared.query = ""
        IslandController.shared?.didClose()
    }

    /// An open page is never interrupted, unless the alert needs an answer.
    func show(_ alert: IslandAlert) {
        guard mode != .page || alert.stays else { return }
        // A hidden island stays hidden in full screen, except for an alarm.
        guard IslandController.shared?.concealed != true || alert.stays else { return }
        guard self.alert?.stays != true || alert.stays else { return }
        leaveWork?.cancel()
        withAnimation(Self.spring) { self.alert = alert; mode = .alert }
        IslandController.shared?.updateVisible()
        guard !alert.stays else { return }
        let work = DispatchWorkItem { MainActor.assumeIsolated { if IslandState.shared.mode == .alert { IslandState.shared.close() } } }
        leaveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + alert.seconds, execute: work)
    }
}
