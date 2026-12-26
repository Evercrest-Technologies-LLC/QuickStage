import AppKit
import Observation
import ServiceManagement

/// Every setting. Views read them here, and each one saves itself.
@MainActor @Observable
final class Prefs {
    static let shared = Prefs()

    var display = Prefs.text("display", "Automatic") { didSet { save(display, "display"); IslandController.shared?.layout() } }
    var fullScreen = Prefs.flag("fullScreen", false) { didSet { save(fullScreen, "fullScreen"); IslandController.shared?.updateVisible() } }
    var haptic = Prefs.flag("haptic", true) { didSet { save(haptic, "haptic") } }
    var updates = Prefs.flag("updates", true) { didSet { save(updates, "updates"); if updates { Updater.shared.check() } } }

    var hover = Prefs.flag("hover", true) { didSet { save(hover, "hover") } }
    var swipe = Prefs.flag("swipe", true) { didSet { save(swipe, "swipe") } }
    var peek = Prefs.flag("peek", true) { didSet { save(peek, "peek") } }
    var clock = Prefs.flag("clock", false) { didSet { save(clock, "clock") } }

    var battery = Prefs.flag("battery", true) { didSet { save(battery, "battery") } }
    var devices = Prefs.flag("devices", true) { didSet { save(devices, "devices") } }
    var copies = Prefs.flag("copies", true) { didSet { save(copies, "copies") } }
    var iphone = Prefs.flag("iphone", false) { didSet { save(iphone, "iphone"); if iphone { PhoneActivities.shared.askPermission() } else { PhoneActivities.shared.clear() } } }
    var glow = Prefs.flag("glow", true) { didSet { save(glow, "glow") } }

    var clipboard = Prefs.flag("clipboard", true) { didSet { save(clipboard, "clipboard") } }
    var undo = Prefs.flag("undo", true) { didSet { save(undo, "undo"); UndoHistory.shared.sync() } }
    var keep = Prefs.text("keep", "24 hours") { didSet { save(keep, "keep"); ClipboardHistory.shared.prune(); UndoHistory.shared.prune() } }
    var lock = Prefs.flag("lock", false) { didSet { save(lock, "lock"); ClipboardHistory.shared.unlockedUntil = nil } }

    var hideSharing = Prefs.flag("hideSharing", true) { didSet { save(hideSharing, "hideSharing"); PrivacyGuard.shared.check() } }
    var hidePresenting = Prefs.flag("hidePresenting", true) { didSet { save(hidePresenting, "hidePresenting"); PrivacyGuard.shared.check() } }
    var hideCamera = Prefs.flag("hideCamera", false) { didSet { save(hideCamera, "hideCamera"); PrivacyGuard.shared.check() } }

    var openAtLogin = SMAppService.mainApp.status == .enabled
    func setOpenAtLogin(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { NSLog("Open at login: \(error)") }
        openAtLogin = SMAppService.mainApp.status == .enabled
    }

    var keepSeconds: Double { keep == "7 days" ? 7 * 86_400 : 86_400 }
    var cutoff: Date { Date().addingTimeInterval(-keepSeconds) }

    private static func flag(_ key: String, _ fallback: Bool) -> Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? fallback }
    private static func text(_ key: String, _ fallback: String) -> String { UserDefaults.standard.string(forKey: key) ?? fallback }
    private func save(_ value: Any, _ key: String) { if !Demo.on { UserDefaults.standard.set(value, forKey: key) } }
}

enum AppInfo {
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Island"
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    static let repo = Bundle.main.object(forInfoDictionaryKey: "IslandRepo") as? String ?? ""

    /// Private to this Mac account. Nothing in here is ever sent anywhere.
    static let folder: URL = {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(name)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return url
    }()

    /// Writes a file only this account can read.
    static func write(_ data: Data, to name: String) {
        let url = folder.appendingPathComponent(name)
        try? data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

@MainActor func tap(_ pattern: NSHapticFeedbackManager.FeedbackPattern = .alignment) {
    guard Prefs.shared.haptic else { return }
    NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
}
