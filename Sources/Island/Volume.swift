import CoreAudio
import Foundation
import Observation

/// The volume of whatever the Mac is playing through.
@MainActor @Observable
final class Volume {
    static let shared = Volume()
    private(set) var level = 0.5
    private(set) var adjustable = true

    private static let queue = DispatchQueue(label: "quickstage.volume")
    private var device = AudioDeviceID(0)
    private var listener: AudioObjectPropertyListenerBlock?

    func start() {
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, Self.queue) { _, _ in
            Task { @MainActor in Volume.shared.follow() }
        }
        follow()
    }

    func set(_ value: Double) {
        level = value
        var v = Float(max(0, min(1, value)))
        for element in Self.elements(device) {
            var address = Self.address(kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput, element)
            AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float>.size), &v)
        }
        if v > 0 {
            var mute: UInt32 = 0
            var address = Self.address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
            if Self.settable(device, address) { AudioObjectSetPropertyData(device, &address, 0, nil, 4, &mute) }
        }
    }

    private func follow() {
        if let listener { for var a in Self.watched { AudioObjectRemovePropertyListenerBlock(device, &a, Self.queue, listener) } }
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr else { adjustable = false; return }
        let block: AudioObjectPropertyListenerBlock = { _, _ in Task { @MainActor in Volume.shared.read() } }
        listener = block
        for var a in Self.watched where AudioObjectHasProperty(device, &a) { AudioObjectAddPropertyListenerBlock(device, &a, Self.queue, block) }
        read()
    }

    private func read() {
        let elements = Self.elements(device)
        adjustable = !elements.isEmpty
        var total: Float = 0
        for element in elements {
            var address = Self.address(kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput, element)
            var v: Float = 0, size = UInt32(MemoryLayout<Float>.size)
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, &v)
            total += v
        }
        var mute: UInt32 = 0, size: UInt32 = 4
        var address = Self.address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
        if AudioObjectHasProperty(device, &address) { AudioObjectGetPropertyData(device, &address, 0, nil, &size, &mute) }
        let now = mute != 0 || elements.isEmpty ? 0 : Double(total) / Double(elements.count)
        if abs(now - level) > 0.004 { level = now }
    }

    /// The main control when there is one, otherwise left and right.
    private static func elements(_ device: AudioDeviceID) -> [UInt32] {
        func ok(_ e: UInt32) -> Bool { settable(device, address(kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput, e)) }
        return ok(0) ? [0] : [1, 2].filter(ok)
    }
    private static func settable(_ device: AudioDeviceID, _ address: AudioObjectPropertyAddress) -> Bool {
        var address = address, flag = DarwinBoolean(false)
        return AudioObjectHasProperty(device, &address) && AudioObjectIsPropertySettable(device, &address, &flag) == noErr && flag.boolValue
    }
    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, _ element: UInt32 = 0) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }
    private static var watched: [AudioObjectPropertyAddress] {
        [0, 1, 2].map { address(kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput, $0) } + [address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)]
    }
}
