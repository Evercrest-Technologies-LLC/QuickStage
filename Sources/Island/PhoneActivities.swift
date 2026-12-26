// iPhone alarms and Live Activities. macOS shows them in the menu bar when iPhone Mirroring
// is set up, but offers apps no way to ask for them. This reads the same words VoiceOver
// would, so it needs Accessibility permission and only sees what macOS shows.
// Adapted from Veylit's IPhoneActivities.swift (MIT, github.com/code-savan/veylit).

import AppKit
import ApplicationServices
import Observation
import SwiftUI

struct PhoneActivity: Equatable {
    var id: String
    var title: String
    var detail: String
    var isAlarm: Bool { (title + " " + detail).localizedCaseInsensitiveContains("alarm") }

    /// The short part that fits beside the camera, such as "4 min" or "2-1".
    var short: String {
        let all = title + " " + detail
        for p in [#"\d+\s?(min|mins|m|hr|h|sec|s)\b"#, #"\d{1,2}:\d{2}"#, #"\d{1,3}\s?[–-]\s?\d{1,3}"#] {
            if let r = all.range(of: p, options: .regularExpression) { return String(all[r]).replacingOccurrences(of: #"\s?mins?$"#, with: "m", options: .regularExpression) }
        }
        return ""
    }
    var symbol: String {
        let words = Set((title + " " + detail + " " + id).lowercased().split { !$0.isLetter }.map(String.init))
        let kinds: [(String, Set<String>)] = [
            ("alarm.fill", ["alarm"]), ("timer", ["timer"]),
            ("car.fill", ["uber", "lyft", "ride", "driver", "taxi", "car"]),
            ("bag.fill", ["food", "eats", "delivery", "doordash", "order"]),
            ("airplane", ["flight", "airline", "gate", "boarding"]),
            ("sportscourt.fill", ["score", "match", "vs", "goal", "league"]),
            ("figure.run", ["workout", "run", "walk"])]
        return kinds.first { !$0.1.isDisjoint(with: words) }?.0 ?? "iphone"
    }

    /// "Uber, 4 min away, Silver Prius" becomes a title and the rest.
    static func parse(id: String, title: String, description: String) -> PhoneActivity? {
        let text = [title, description].filter { !$0.isEmpty && !$0.localizedCaseInsensitiveContains("live activit") }
        guard let headline = text.first else { return nil }
        let parts = headline.components(separatedBy: CharacterSet(charactersIn: ",·")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard parts.count > 1 else { return PhoneActivity(id: id, title: headline, detail: text.count > 1 ? text[1] : "iPhone") }
        return PhoneActivity(id: id, title: parts[1], detail: ([parts[0]] + parts.dropFirst(2)).joined(separator: ", "))
    }
}

@MainActor @Observable
final class PhoneActivities {
    static let shared = PhoneActivities()
    private(set) var current: PhoneActivity?

    private var timer: Timer?
    private var busy = false
    private let queue = DispatchQueue(label: "quickstage.phone", qos: .utility)
    private static let hosts: Set<String> = ["com.apple.controlcenter", "com.apple.systemuiserver", "com.apple.screencontinuity"]

    func start() { if Prefs.shared.iphone, !Demo.on { watch() } }

    func askPermission() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        watch()
    }
    func clear() { timer?.invalidate(); timer = nil; withAnimation(IslandState.spring) { current = nil } }
    func demo(_ a: PhoneActivity) { current = a }

    private func watch() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 4, repeats: true) { _ in MainActor.assumeIsolated { PhoneActivities.shared.scan() } }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func scan() {
        guard !busy, AXIsProcessTrusted() else { return }
        let ids = NSWorkspace.shared.runningApplications.filter { app in
            guard let id = app.bundleIdentifier?.lowercased() else { return false }
            return Self.hosts.contains(id) || id.contains("liveactivit")
        }.map(\.processIdentifier)
        busy = true
        queue.async {
            let found = ids.lazy.compactMap(Self.read).first
            Task { @MainActor in PhoneActivities.shared.apply(found) }
        }
    }

    func apply(_ found: PhoneActivity?) {
        busy = false
        guard Prefs.shared.iphone, found != current else { return }
        let new = found.map { $0.id != current?.id } ?? false
        withAnimation(IslandState.spring) { current = found }
        if new, let found { announce(found) }
    }

    func announce(_ a: PhoneActivity) {
        let hidden = PrivacyGuard.shared.hidden
        // A Mac app cannot stop or snooze an iPhone's alarm, so this offers the way to it instead.
        let actions: [IslandAlert.Action] = a.isAlarm ? [.init(title: "Dismiss") { IslandState.shared.close() }, .init(title: "Open", warm: true) { PhoneActivities.shared.openPhone() }] : []
        IslandState.shared.show(IslandAlert(title: hidden ? "iPhone" : a.title, detail: hidden ? "Title hidden" : a.detail, symbol: a.symbol,
                                            tint: a.isAlarm ? .alertOrange : nil, actions: actions, stays: a.isAlarm))
    }

    private func openPhone() {
        IslandState.shared.close()
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ScreenContinuity") { NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
    }

    nonisolated private static func read(_ pid: pid_t) -> PhoneActivity? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.2)
        guard let bar = value(app, kAXExtrasMenuBarAttribute), CFGetTypeID(bar) == AXUIElementGetTypeID() else { return nil }
        let items = value(bar as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement] ?? []
        for item in items.prefix(40) {
            func text(_ key: String) -> String { value(item, key) as? String ?? "" }
            let id = text(kAXIdentifierAttribute), title = text(kAXTitleAttribute), description = text(kAXDescriptionAttribute)
            let all = [id, title, description, text(kAXHelpAttribute)].joined(separator: " ")
            guard all.localizedCaseInsensitiveContains("live activit") || all.localizedCaseInsensitiveContains("liveactivit")
                    || (id.localizedCaseInsensitiveContains("activity") && all.localizedCaseInsensitiveContains("iphone")) else { continue }
            if let a = PhoneActivity.parse(id: id.isEmpty ? title : id, title: title, description: description) { return a }
        }
        return nil
    }
    nonisolated private static func value(_ e: AXUIElement, _ key: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, key as CFString, &v) == .success ? v : nil
    }
}
