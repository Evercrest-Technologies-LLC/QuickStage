import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ note: Notification) {
        // A second copy would draw a second island on top of the first.
        let me = NSRunningApplication.current
        if !Demo.on, let id = Bundle.main.bundleIdentifier, NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0 != me }) { NSApp.terminate(nil); return }

        _ = IslandController()
        PrivacyGuard.shared.start()
        Media.shared.start()
        Volume.shared.start()
        ClipboardHistory.shared.start()
        UndoHistory.shared.start()
        Batteries.shared.start()
        PhoneActivities.shared.start()
        Updater.shared.start()
        if Demo.on { Demo.play() } else { welcome() }
    }

    func applicationWillTerminate(_ note: Notification) { MediaHelper.shared.stop() }

    /// Opening the app again, from Spotlight or Finder, opens the island.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        IslandState.shared.open(.settings)
        // The pointer is somewhere else, so give it time to get here.
        IslandController.shared?.closeSoon(after: 6)
        return false
    }

    private func welcome() {
        guard !UserDefaults.standard.bool(forKey: "welcomed") else { return }
        UserDefaults.standard.set(true, forKey: "welcomed")
        if Bundle.main.bundlePath.contains("/Applications/") { Prefs.shared.setOpenAtLogin(true) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            MainActor.assumeIsolated { IslandState.shared.show(IslandAlert(title: "\(AppInfo.name) is on", detail: "Rest the pointer here", symbol: "cursorarrow.rays")) }
        }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
