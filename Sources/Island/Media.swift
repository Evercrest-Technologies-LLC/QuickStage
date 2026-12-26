// Reads whatever is playing on this Mac, from any app, through the bundled
// mediaremote-adapter helper (BSD-3-Clause, github.com/ungive/mediaremote-adapter).
// macOS only lets its own tools ask, so the helper runs under /usr/bin/perl.
// The stream handling follows Veylit's (MIT, github.com/code-savan/veylit).

import AppKit
import Observation
import SwiftUI

@MainActor @Observable
final class Media {
    static let shared = Media()

    private(set) var title = ""
    private(set) var artist = ""
    private(set) var appName = ""
    private(set) var art: NSImage?
    private(set) var tint = Color.white
    private(set) var isPlaying = false
    private(set) var duration = 0.0
    private(set) var missing = false

    private var base = 0.0
    private var stamp = Date()
    private var rate = 0.0
    private var trackKey = ""
    private var artKey = 0

    var hasMedia: Bool { !title.isEmpty }
    var subtitle: String { [artist, appName].filter { !$0.isEmpty }.joined(separator: ", ") }

    func position(at now: Date = Date()) -> Double {
        let p = base + (rate > 0 ? now.timeIntervalSince(stamp) * rate : 0)
        return max(0, duration > 0 ? min(duration, p) : p)
    }

    func start() {
        if Demo.on { Demo.fill(self); return }
        MediaHelper.shared.start { info in Task { @MainActor in Media.shared.apply(info) } }
        missing = !MediaHelper.shared.available
    }
    func refresh() { if !Demo.on { MediaHelper.shared.refresh() } }
    func toggle() { MediaHelper.shared.send("2") }
    func next() { MediaHelper.shared.send("4") }
    func previous() { MediaHelper.shared.send("5") }
    func seek(to seconds: Double) {
        base = seconds; stamp = Date()
        MediaHelper.shared.seek(to: seconds)
    }

    struct Info: @unchecked Sendable {
        var title = "", artist = "", bundleID = ""
        var playing = false
        var duration = 0.0
        /// Nil when the update did not say, which is common on pause.
        var elapsed: Double?
        var stamp = Date()
        var rate = 1.0
        var art: Data?
    }

    func apply(_ i: Info) {
        let now = Date(), key = [i.bundleID, i.title, i.artist].joined(separator: "|"), changed = key != trackKey
        let here = position(at: now)
        if title != i.title { title = i.title }
        if artist != i.artist { artist = i.artist }
        if duration != i.duration { duration = i.duration }
        if changed {
            appName = NSWorkspace.shared.urlForApplication(withBundleIdentifier: i.bundleID).map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? ""
        }
        if let e = i.elapsed { base = e; stamp = i.stamp } else if changed { base = 0; stamp = now } else { base = here; stamp = now }
        rate = i.playing ? max(i.rate, 0.1) : 0
        if let d = i.art {
            if d.hashValue != artKey { artKey = d.hashValue; setArt(NSImage(data: d)) }
        } else if changed { artKey = 0; setArt(nil) }
        if isPlaying != i.playing { withAnimation(IslandState.spring) { isPlaying = i.playing } }
        if changed {
            let first = trackKey.isEmpty
            trackKey = key
            if !first, i.playing, !i.title.isEmpty, Prefs.shared.peek, !PrivacyGuard.shared.hidden {
                IslandState.shared.show(IslandAlert(title: i.title, detail: subtitle, symbol: "play.fill", image: art))
            }
        }
    }

    func setArt(_ image: NSImage?) { art = image; tint = image?.brightColor ?? .white }
    func demo(_ t: String, _ a: String, _ app: String, _ image: NSImage, at p: Double, of d: Double) {
        title = t; artist = a; appName = app; setArt(image); duration = d; base = p; stamp = Date(); rate = 1; isPlaying = true
    }
}

/// Runs the helper and turns its lines into updates. All state is confined to `queue`.
final class MediaHelper: @unchecked Sendable {
    static let shared = MediaHelper()
    private let queue = DispatchQueue(label: "quickstage.media", qos: .userInitiated)
    private var process: Process?
    private var buffer = Data()
    private var payload: [String: Any] = [:]
    private var update: (@Sendable (Media.Info) -> Void)?
    private var delay = 2.0
    private var stopping = false
    private var seekWork: DispatchWorkItem?

    private let script = Bundle.main.resourceURL?.appendingPathComponent("mediaremote-adapter.pl").path ?? ""
    private let framework = Bundle.main.resourceURL?.appendingPathComponent("MediaRemoteAdapter.framework").path ?? ""
    var available: Bool { FileManager.default.fileExists(atPath: script) && FileManager.default.fileExists(atPath: framework) }

    func start(_ update: @escaping @Sendable (Media.Info) -> Void) {
        guard available else { return }
        queue.async {
            self.update = update
            self.clearLeftovers()
            self.stream()
            self.read()
        }
    }

    func stop() {
        queue.sync { stopping = true; process?.terminationHandler = nil; process?.terminate(); process = nil }
    }
    func refresh() { queue.async { self.read() } }
    func send(_ command: String) { queue.async { self.launch(["send", command]) } }
    func seek(to seconds: Double) {
        queue.async {
            self.seekWork?.cancel()
            let work = DispatchWorkItem { self.launch(["seek", String(Int(max(0, seconds) * 1_000_000))]) }
            self.seekWork = work
            self.queue.asyncAfter(deadline: .now() + 0.08, execute: work)
        }
    }

    private func make(_ arguments: [String]) -> Process {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [script, framework] + arguments
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        return p
    }
    private func launch(_ arguments: [String]) { if available { try? make(arguments).run() } }

    /// A crash can leave this copy's helper running with nobody listening. Only those are ended.
    private func clearLeftovers() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        p.arguments = ["-P", "1", "-f", NSRegularExpression.escapedPattern(for: script)]
        p.standardError = FileHandle.nullDevice
        if (try? p.run()) != nil { p.waitUntilExit() }
    }

    private func stream() {
        let p = make(["stream", "--micros"]), out = Pipe()
        p.standardOutput = out
        p.terminationHandler = { [weak self] _ in
            self?.queue.async {
                guard let self, !self.stopping else { return }
                self.process = nil; self.buffer.removeAll()
                let wait = self.delay
                self.delay = min(60, wait * 2)
                self.queue.asyncAfter(deadline: .now() + wait) { if !self.stopping, self.process == nil { self.stream() } }
            }
        }
        out.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { handle.readabilityHandler = nil; return }
            self?.queue.async { self?.ingest(data) }
        }
        do { try p.run(); process = p } catch { NSLog("Media helper: \(error)") }
    }

    private func ingest(_ data: Data) {
        buffer.append(data)
        while let end = buffer.firstIndex(of: 0x0A) {
            let line = buffer.subdata(in: buffer.startIndex..<end)
            buffer.removeSubrange(buffer.startIndex...end)
            guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any], object["type"] as? String == "data",
                  let change = object["payload"] as? [String: Any] else { continue }
            payload = Self.merge(payload, change, isDiff: object["diff"] as? Bool ?? false)
            delay = 2
            update?(Self.info(payload, timed: change["elapsedTimeMicros"] is NSNumber))
        }
    }

    private func read() {
        guard available else { return }
        let p = make(["get", "--micros"]), out = Pipe()
        p.standardOutput = out
        guard (try? p.run()) != nil else { return }
        DispatchQueue.global().asyncAfter(deadline: .now() + 5) { if p.isRunning { p.terminate() } }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        payload = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        update?(Self.info(payload, timed: true))
    }

    static func merge(_ old: [String: Any], _ change: [String: Any], isDiff: Bool) -> [String: Any] {
        var merged = isDiff ? old : [:]
        for (key, value) in change { if value is NSNull { merged[key] = nil } else { merged[key] = value } }
        return merged
    }

    static func info(_ d: [String: Any], timed: Bool) -> Media.Info {
        func number(_ key: String) -> Double? { (d[key] as? NSNumber)?.doubleValue }
        var i = Media.Info()
        i.title = d["title"] as? String ?? ""
        i.artist = d["artist"] as? String ?? ""
        i.bundleID = d["parentApplicationBundleIdentifier"] as? String ?? d["bundleIdentifier"] as? String ?? ""
        i.playing = d["playing"] as? Bool ?? false
        i.duration = (number("durationMicros") ?? 0) / 1_000_000
        if timed { i.elapsed = number("elapsedTimeMicros").map { $0 / 1_000_000 } }
        if let s = number("timestampEpochMicros"), s > 0 { i.stamp = Date(timeIntervalSince1970: s / 1_000_000) }
        i.rate = number("playbackRate").flatMap { $0 > 0 ? $0 : nil } ?? 1
        i.art = (d["artworkData"] as? String).flatMap { Data(base64Encoded: $0) }
        return i
    }
}

extension NSImage {
    /// The strongest color in the picture, lightened enough to read on dark glass.
    var brightColor: Color? {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let n = 16
        var px = [UInt8](repeating: 0, count: n * n * 4)
        guard let ctx = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
        var best: NSColor?, score = 0.12
        for i in stride(from: 0, to: px.count, by: 4) {
            let c = NSColor(deviceRed: CGFloat(px[i]) / 255, green: CGFloat(px[i + 1]) / 255, blue: CGFloat(px[i + 2]) / 255, alpha: 1)
            let s = Double(c.saturationComponent * (0.3 + c.brightnessComponent))
            if s > score { score = s; best = c }
        }
        return best.map { Color(hue: $0.hueComponent, saturation: min(0.5, $0.saturationComponent), brightness: 0.96) }
    }
}
