// The Mac's own battery, and the batteries of Bluetooth devices such as AirPods.
// Reading AirPods levels follows Veylit's approach (MIT, github.com/code-savan/veylit).

import AppKit
import CoreBluetooth
import IOBluetooth
import IOKit.ps
import Observation
import SwiftUI

struct Device: Identifiable, Equatable {
    let id: String
    var name: String
    var connected: Bool
    var isAudio: Bool
    var single: Int?
    var left: Int?
    var right: Int?
    var box: Int?

    var levels: [(name: String, level: Int)] {
        let parts = [("Left", left), ("Right", right), ("Case", box)].compactMap { p in p.1.map { (p.0, $0) } }
        return parts.isEmpty ? single.map { [(shortName, $0)] } ?? [] : parts
    }
    /// "Jeff's AirPods Pro" is too long for a row that already sits under rings.
    var shortName: String {
        for known in ["AirPods Max", "AirPods Pro", "AirPods"] where name.localizedCaseInsensitiveContains(known) { return known }
        return name
    }
    var symbol: String {
        let n = name.lowercased()
        if n.contains("airpods max") { return "airpodsmax" }
        if n.contains("airpods pro") { return "airpodspro" }
        if n.contains("airpods") { return "airpods" }
        if n.contains("keyboard") { return "keyboard" }
        if n.contains("trackpad") { return "rectangle.and.hand.point.up.left.fill" }
        if n.contains("mouse") { return "computermouse.fill" }
        return isAudio ? "headphones" : "dot.radiowaves.left.and.right"
    }
    var summary: String {
        levels.count > 1 ? levels.map { ($0.name == "Case" ? "Case " : String($0.name.prefix(1)) + " ") + "\($0.level)%" }.joined(separator: "   ") : levels.first.map { "\($0.level)%" } ?? "Connected"
    }
}

@MainActor @Observable
final class Batteries: NSObject {
    static let shared = Batteries()

    private(set) var hasBattery = false
    private(set) var level = 100
    private(set) var plugged = false
    private(set) var charging = false
    private(set) var devices: [Device] = []
    private(set) var bluetoothOff = false
    private(set) var busy: String?

    private var source: CFRunLoopSource?
    private var started = false
    private var lowShown = false
    private var central: CBCentralManager?
    private var connectNote: IOBluetoothUserNotification?
    private var disconnectNotes: [String: IOBluetoothUserNotification] = [:]
    private var timer: Timer?

    struct Ring: Identifiable { let id: String; var name: String; var level: Int; var charging = false }
    var rings: [Ring] {
        var out: [Ring] = hasBattery ? [Ring(id: "mac", name: "MacBook", level: level, charging: plugged)] : []
        for d in devices where d.connected { out += d.levels.map { Ring(id: d.id + $0.name, name: $0.name, level: $0.level) } }
        return Array(out.prefix(4))
    }
    /// Connected devices, then headphones that could be connected.
    var rows: [Device] { Array((devices.filter { $0.connected && ($0.isAudio || !$0.levels.isEmpty) } + devices.filter { !$0.connected && $0.isAudio }).prefix(3)) }
    var rowCount: Int { 1 + max(rows.count, bluetoothOff ? 1 : 0) }
    var power: String { !hasBattery ? "Plugged in" : charging ? "Charging" : plugged ? "Plugged in" : level <= 20 ? "Low battery" : "On battery" }

    func start() {
        if Demo.on { Demo.fill(self); return }
        readMac()
        source = IOPSNotificationCreateRunLoopSource({ _ in Task { @MainActor in Batteries.shared.macChanged() } }, nil)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
        startBluetooth()
    }

    func refresh() { guard !Demo.on else { return }; readMac(); if started { readDevices(announce: nil) } }

    // MARK: Mac

    private func macChanged() {
        let was = plugged
        readMac()
        guard hasBattery else { return }
        if plugged {
            lowShown = false
            if !was { announcePower() }
        } else if level <= 10, !lowShown {
            lowShown = true
            announceLow()
        }
        if level > 15 { lowShown = false }
    }

    func announcePower() {
        if Prefs.shared.glow { Glow.shared.flash(.green) }
        guard Prefs.shared.battery else { return }
        IslandState.shared.show(IslandAlert(title: charging ? "Charging" : "Plugged in", detail: "MacBook", symbol: "battery.100percent.bolt", tint: .alertGreen, value: "\(level)%"))
    }
    func announceLow() {
        if Prefs.shared.glow { Glow.shared.flash(.red) }
        guard Prefs.shared.battery else { return }
        IslandState.shared.show(IslandAlert(title: "Low battery", detail: "Plug in soon", symbol: "battery.25percent", tint: .alertRed, value: "\(level)%"))
    }

    private func readMac() {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for item in list {
            guard let d = IOPSGetPowerSourceDescription(blob, item)?.takeUnretainedValue() as? [String: Any], d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let most = d[kIOPSMaxCapacityKey] as? Int ?? 100
            hasBattery = true
            level = most > 0 ? (d[kIOPSCurrentCapacityKey] as? Int ?? 0) * 100 / most : 100
            plugged = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            charging = d[kIOPSIsChargingKey] as? Bool ?? false
            return
        }
    }

    // MARK: Bluetooth

    /// IOBluetooth freezes the app until the permission question is answered, so ask with CoreBluetooth first.
    private func startBluetooth() {
        switch CBManager.authorization {
        case .allowedAlways: watchDevices()
        case .notDetermined: central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
        default: bluetoothOff = true
        }
    }

    private func watchDevices() {
        guard !started else { return }
        started = true; bluetoothOff = false
        connectNote = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(deviceConnected(_:device:)))
        readDevices(announce: nil)
        let t = Timer(timeInterval: 60, repeats: true) { _ in MainActor.assumeIsolated { Batteries.shared.readDevices(announce: nil) } }
        t.tolerance = 15
        RunLoop.main.add(t, forMode: .common)
        timer = t
        // Connected devices are reported at launch too. Those are not news.
        quietUntil = Date().addingTimeInterval(8)
    }
    private var quietUntil = Date.distantPast

    @objc private func deviceConnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        let id = device.addressString
        let news = Date() > quietUntil
        // Levels arrive a moment after the link comes up.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { MainActor.assumeIsolated { Batteries.shared.readDevices(announce: news ? id : nil) } }
    }
    @objc private func deviceLeft(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        note.unregister()
        if let id = device.addressString { disconnectNotes[id] = nil }
        readDevices(announce: nil)
    }

    private func readDevices(announce: String?) {
        let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
        let list = paired.compactMap { d -> Device? in
            guard let id = d.addressString, let name = d.name else { return nil }
            if d.isConnected(), disconnectNotes[id] == nil { disconnectNotes[id] = d.register(forDisconnectNotification: self, selector: #selector(deviceLeft(_:device:))) }
            func level(_ key: String) -> Int? {
                guard d.responds(to: NSSelectorFromString(key)), let n = (d.value(forKey: key) as? NSNumber)?.intValue, (1...100).contains(n) else { return nil }
                return n
            }
            return Device(id: id, name: name, connected: d.isConnected(), isAudio: d.deviceClassMajor == UInt32(kBluetoothDeviceClassMajorAudio) || name.localizedCaseInsensitiveContains("airpods"),
                          single: level("batteryPercentSingle") ?? level("batteryPercentCombined"), left: level("batteryPercentLeft"), right: level("batteryPercentRight"), box: level("batteryPercentCase"))
        }.sorted { ($0.connected ? 0 : 1, $0.name) < ($1.connected ? 0 : 1, $1.name) }
        if devices != list { withAnimation(IslandState.spring) { devices = list } }
        if let announce, Prefs.shared.devices, let d = list.first(where: { $0.id == announce && $0.connected }), d.isAudio || !d.levels.isEmpty { self.announce(d) }
    }

    func announce(_ d: Device) {
        IslandState.shared.show(IslandAlert(title: PrivacyGuard.shared.hidden ? d.shortName : d.name, detail: d.summary, symbol: d.symbol, tint: .alertGreen))
    }

    func toggle(_ device: Device) {
        guard busy == nil, let d = IOBluetoothDevice(addressString: device.id) else { return }
        busy = device.id
        let connect = !device.connected
        nonisolated(unsafe) let target = d
        DispatchQueue.global(qos: .userInitiated).async {
            _ = connect ? target.openConnection() : target.closeConnection()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { MainActor.assumeIsolated { Batteries.shared.busy = nil; Batteries.shared.readDevices(announce: nil) } }
        }
    }

    func demo(level: Int, devices: [Device]) { hasBattery = true; self.level = level; self.devices = devices }
}

extension Batteries: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        MainActor.assumeIsolated {
            if CBManager.authorization == .allowedAlways { watchDevices() } else if CBManager.authorization != .notDetermined { bluetoothOff = true }
            if CBManager.authorization != .notDetermined { self.central = nil }
        }
    }
}
