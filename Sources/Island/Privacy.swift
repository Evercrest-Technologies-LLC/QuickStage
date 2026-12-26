// Hides titles, copies and file names while the screen is shared, mirrored or, if chosen,
// while the camera is on. Detection follows Veylit's Privacy.swift (MIT, github.com/code-savan/veylit).

import AppKit
import CoreMediaIO
import Observation
import SwiftUI

@MainActor @Observable
final class PrivacyGuard {
    static let shared = PrivacyGuard()
    private(set) var hidden = false

    enum Reason { case sharing, presenting, camera }
    private var reason: Reason?
    private var timer: Timer?
    private var isWatched: (@convention(c) () -> Bool)?
    /// Kept up to date as apps open and quit, so the regular check never lists every app.
    private var helperRunning = false
    /// Apps that only run while a meeting app shares the screen.
    private static let helpers: Set<String> = ["us.zoom.CptHost", "us.zoom.caphost", "com.cisco.webexmeetingsapp.sharing", "com.microsoft.teams2.sharing"]

    func start() {
        guard !Demo.on else { return }
        if let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_LAZY), let f = dlsym(h, "SLSIsScreenWatcherPresent") {
            isWatched = unsafeBitCast(f, to: (@convention(c) () -> Bool).self)
        }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { n in
                let id = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier ?? ""
                MainActor.assumeIsolated { if Self.helpers.contains(id) { PrivacyGuard.shared.listHelpers(); PrivacyGuard.shared.check() } }
            }
        }
        listHelpers()
        let t = Timer(timeInterval: 2, repeats: true) { _ in MainActor.assumeIsolated { PrivacyGuard.shared.check() } }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
        check()
    }

    private func listHelpers() { helperRunning = NSWorkspace.shared.runningApplications.contains { Self.helpers.contains($0.bundleIdentifier ?? "") } }

    func check() {
        guard !Demo.on else { return }
        let p = Prefs.shared
        set(p.hideSharing && (isWatched?() == true || helperRunning) ? .sharing : p.hidePresenting && Self.mirroring ? .presenting : p.hideCamera && Self.cameraOn ? .camera : nil)
    }

    func set(_ new: Reason?) {
        guard new != reason else { return }
        let was = reason
        reason = new
        guard (new != nil) != hidden else { return }
        withAnimation(IslandState.spring) { hidden = new != nil }
        // Close first, so nothing private is left open on a screen that others can now see.
        if hidden { IslandState.shared.close() }
        let words = switch new ?? was { case .presenting: ("While you present", "You stopped presenting"); case .camera: ("While your camera is on", "Your camera is off"); default: ("While you share your screen", "You stopped sharing") }
        IslandState.shared.show(IslandAlert(title: hidden ? "Titles hidden" : "Titles showing", detail: hidden ? words.0 : words.1, symbol: hidden ? "eye.slash" : "eye"))
    }

    private static var mirroring: Bool {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &count)
        return count > 1 && ids.prefix(Int(count)).contains { CGDisplayIsInMirrorSet($0) != 0 }
    }

    private static var cameraOn: Bool {
        func address(_ selector: some BinaryInteger, _ scope: some BinaryInteger, _ element: some BinaryInteger) -> CMIOObjectPropertyAddress {
            CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(selector), mScope: CMIOObjectPropertyScope(scope), mElement: CMIOObjectPropertyElement(element))
        }
        var a = address(kCMIOHardwarePropertyDevices, kCMIOObjectPropertyScopeGlobal, 0), size: UInt32 = 0, used: UInt32 = 0
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        guard CMIOObjectGetPropertyDataSize(system, &a, 0, nil, &size) == 0, size > 0 else { return false }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        guard CMIOObjectGetPropertyData(system, &a, 0, nil, size, &used, &ids) == 0 else { return false }
        return ids.contains { id in
            var a = address(kCMIODevicePropertyDeviceIsRunningSomewhere, kCMIOObjectPropertyScopeWildcard, kCMIOObjectPropertyElementWildcard), on: UInt32 = 0, used: UInt32 = 0
            return CMIOObjectGetPropertyData(id, &a, 0, nil, 4, &used, &on) == 0 && on != 0
        }
    }
}
