// Remembers apps you quit and files you moved, renamed or put in the Trash in Finder,
// so they can be brought back. Only names and places are kept, never what is in a file.
// Adapted from Veylit's Recents.swift (MIT, github.com/code-savan/veylit).

import AppKit
import CoreServices
import Observation
import SwiftUI

struct UndoItem: Identifiable, Codable, Equatable {
    enum Kind: String, Codable { case quit = "Quit", move = "Moved", rename = "Renamed", trash = "Trashed" }
    struct Move: Codable, Hashable {
        var from: String, to: String
        /// The file's own number, so another file that later takes its place is never moved instead.
        var file: UInt64?
    }
    var id = UUID()
    var kind: Kind
    var name: String
    var bundleID: String?
    var moves: [Move] = []
    var date = Date()

    var verb: String { kind == .quit ? "Reopen" : "Put Back" }
    func when(_ now: Date = Date()) -> String {
        let m = Int(now.timeIntervalSince(date) / 60)
        return m < 1 ? "just now" : m < 60 ? "\(m) min ago" : m < 1440 ? "\(m / 60) hr ago" : date.formatted(.dateTime.weekday(.wide))
    }
}

/// Finds moves in a stream of "this file's path changed" events. macOS sends one for the
/// old path and one for the new, sharing the file's ID.
struct MoveFinder {
    private var waiting: [UInt64: (path: String, at: Date)] = [:]
    let home: String
    init(home: String = NSHomeDirectory()) { self.home = home }

    mutating func add(id: UInt64, path: String, at now: Date = Date()) -> UndoItem.Move? {
        waiting = waiting.filter { now.timeIntervalSince($0.value.at) < 3 }
        guard let old = waiting.removeValue(forKey: id), old.path != path else { waiting[id] = (path, now); return nil }
        // Coming out of the Trash is itself an undo.
        guard !inTrash(old.path), isPersonal(old.path), isPersonal(path) else { return nil }
        return UndoItem.Move(from: old.path, to: path, file: id)
    }

    func inTrash(_ path: String) -> Bool { path.hasPrefix(home + "/.Trash/") }

    /// Leaves out hidden files, half-finished downloads and the insides of apps and packages.
    func isPersonal(_ path: String) -> Bool {
        guard path.hasPrefix(home + "/") else { return false }
        var parts = path.dropFirst(home.count).split(separator: "/").map(String.init)
        guard let last = parts.last else { return false }
        if parts.first == ".Trash" { parts.removeFirst() }
        if last.contains(".sb-") || last.hasPrefix("~$") { return false }
        func ext(_ s: String) -> String { (s as NSString).pathExtension.lowercased() }
        if ["download", "crdownload", "part", "partial", "tmp"].contains(ext(last)) { return false }
        if parts.contains(where: { $0.hasPrefix(".") || $0 == "node_modules" }) { return false }
        return !parts.dropLast().contains { ["app", "photoslibrary", "bundle", "framework", "xcodeproj", "fcpbundle", "band"].contains(ext($0)) }
    }

    func kind(of m: UndoItem.Move) -> UndoItem.Kind {
        if inTrash(m.to) { return .trash }
        return (m.from as NSString).deletingLastPathComponent == (m.to as NSString).deletingLastPathComponent ? .rename : .move
    }
}

enum PutBack {
    enum Failure: String {
        case gone = "It was moved or deleted since", taken = "That name is taken there now", noFolder = "Its old folder is gone", blocked = "Move it back in Finder"
    }

    /// Never replaces anything. If the old place is taken, the file stays where it is.
    static func run(_ m: UndoItem.Move) -> Failure? {
        let fm = FileManager.default
        // Changing only capitals looks taken on most Macs, because it is the same file.
        guard m.from.lowercased() == m.to.lowercased() || !fm.fileExists(atPath: m.from) else { return .taken }
        guard fm.fileExists(atPath: (m.from as NSString).deletingLastPathComponent) else { return .noFolder }
        if let file = m.file, let now = (try? fm.attributesOfItem(atPath: m.to))?[.systemFileNumber] as? NSNumber, now.uint64Value != file { return .gone }
        // Just try. macOS can refuse to say what is in the Trash and still allow the move.
        do { try fm.moveItem(atPath: m.to, toPath: m.from); return nil }
        catch CocoaError.fileNoSuchFile, CocoaError.fileReadNoSuchFile { return .gone }
        catch CocoaError.fileWriteFileExists { return .taken }
        catch { return throughFinder(m) }
    }

    /// Only Finder may take things out of the Trash, so ask it to. macOS checks with the person once.
    private static func throughFinder(_ m: UndoItem.Move) -> Failure? {
        let fm = FileManager.default
        let folder = (m.from as NSString).deletingLastPathComponent, name = (m.to as NSString).lastPathComponent
        // The Trash renames a file when two names clash, so it may come back under that name first.
        let landed = folder + "/" + name
        guard (m.to as NSString).deletingLastPathComponent == NSHomeDirectory() + "/.Trash", !fm.fileExists(atPath: landed) else { return .blocked }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", """
            on run argv
              with timeout of 120 seconds
                tell application "Finder" to move item (item 1 of argv) of trash to folder ((POSIX file (item 2 of argv)) as text)
              end timeout
            end run
            """, name.replacingOccurrences(of: ":", with: "/"), folder]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return .blocked }
        p.waitUntilExit()
        guard p.terminationStatus == 0, fm.fileExists(atPath: landed) else { return .blocked }
        if landed != m.from { try? fm.moveItem(atPath: landed, toPath: m.from) }
        return nil
    }
}

@MainActor @Observable
final class UndoHistory {
    static let shared = UndoHistory()

    private(set) var items: [UndoItem] = []
    var shown: [UndoItem] { PrivacyGuard.shared.hidden || !Prefs.shared.undo ? [] : items }

    private var stream: FSEventStreamRef?
    private var regular: Set<String> = []
    private var shuttingDown = false
    private var finderLeft = Date.distantPast
    private var mine: Set<UndoItem.Move> = []
    private var busy: Set<UUID> = []
    private var saveWork: DispatchWorkItem?
    private var recording: Bool { Prefs.shared.undo && !shuttingDown }

    func start() {
        if Demo.on { items = Demo.undos; return }
        if let d = try? Data(contentsOf: AppInfo.folder.appendingPathComponent("undo.json")), let list = try? JSONDecoder().decode([UndoItem].self, from: d) { items = list }
        prune()
        watchApps()
        sync()
        let t = Timer(timeInterval: 900, repeats: true) { _ in MainActor.assumeIsolated { UndoHistory.shared.prune(); ClipboardHistory.shared.prune() } }
        t.tolerance = 120
        RunLoop.main.add(t, forMode: .common)
    }

    func sync() { if !Demo.on { Prefs.shared.undo ? watchFiles() : stopWatching() } }
    func prune() {
        let kept = items.filter { $0.date > Prefs.shared.cutoff }.prefix(200)
        if kept.count != items.count { items = Array(kept); save() }
    }
    func clear() { withAnimation(IslandState.spring) { items = [] }; save() }
    private func remove(_ a: UndoItem) { withAnimation(IslandState.spring) { items.removeAll { $0.id == a.id } }; save() }
    private func add(_ a: UndoItem) { withAnimation(IslandState.spring) { items.insert(a, at: 0) }; prune(); save() }

    // MARK: Apps

    private func watchApps() {
        let center = NSWorkspace.shared.notificationCenter
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular { if let id = app.bundleIdentifier { regular.insert(id) } }
        func on(_ name: Notification.Name, _ block: @escaping @MainActor (NSRunningApplication?) -> Void) {
            center.addObserver(forName: name, object: nil, queue: .main) { n in
                let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                MainActor.assumeIsolated { block(app) }
            }
        }
        on(NSWorkspace.didActivateApplicationNotification) { app in
            if let app, let id = app.bundleIdentifier, app.activationPolicy == .regular { UndoHistory.shared.regular.insert(id) }
        }
        on(NSWorkspace.didLaunchApplicationNotification) { app in
            guard let id = app?.bundleIdentifier else { return }
            for old in UndoHistory.shared.items where old.kind == .quit && old.bundleID == id { UndoHistory.shared.remove(old) }
        }
        on(NSWorkspace.didDeactivateApplicationNotification) { app in
            if app?.bundleIdentifier == "com.apple.finder" { UndoHistory.shared.finderLeft = Date() }
        }
        on(NSWorkspace.didTerminateApplicationNotification) { app in
            if let app, let id = app.bundleIdentifier { UndoHistory.shared.quit(id, name: app.localizedName ?? id) }
        }
        on(NSWorkspace.willPowerOffNotification) { _ in
            // Shutting down quits everything, which is nothing to undo. It can be cancelled, though.
            UndoHistory.shared.shuttingDown = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 90) { MainActor.assumeIsolated { UndoHistory.shared.shuttingDown = false } }
        }
    }

    func quit(_ id: String, name: String) {
        guard recording, regular.contains(id), id != Bundle.main.bundleIdentifier, id != "com.apple.finder" else { return }
        items.removeAll { $0.kind == .quit && $0.bundleID == id }
        let item = UndoItem(kind: .quit, name: name, bundleID: id)
        add(item)
        announce(item)
    }

    func announce(_ item: UndoItem) {
        let hidden = PrivacyGuard.shared.hidden, quit = item.kind == .quit
        IslandState.shared.show(IslandAlert(title: hidden ? (quit ? "App" : "File") : item.name, detail: quit ? "Closed just now" : "Moved to Trash",
                                            symbol: quit ? "arrow.uturn.backward" : "trash", actions: [.init(title: item.verb) { UndoHistory.shared.undo(item) }]))
    }

    // MARK: Files

    private final class Watcher { var finder = MoveFinder() }

    private func watchFiles() {
        guard stream == nil else { return }
        let home = NSHomeDirectory()
        let folders = ["Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures", ".Trash", "Library/Mobile Documents/com~apple~CloudDocs"].map { "\(home)/\($0)" }
        let watcher = Unmanaged.passRetained(Watcher())
        var context = FSEventStreamContext(version: 0, info: watcher.toOpaque(), retain: nil, release: { p in p.map { Unmanaged<Watcher>.fromOpaque($0).release() } }, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
            guard let info else { return }
            let w = Unmanaged<Watcher>.fromOpaque(info).takeUnretainedValue()
            let list = unsafeBitCast(paths, to: CFArray.self) as NSArray
            var moves: [UndoItem.Move] = []
            for i in 0..<count where flags[i] & UInt32(kFSEventStreamEventFlagItemRenamed) != 0 {
                guard let e = list[i] as? [String: Any], let path = e[kFSEventStreamEventExtendedDataPathKey as String] as? String,
                      let id = (e[kFSEventStreamEventExtendedFileIDKey as String] as? NSNumber)?.uint64Value else { continue }
                if let m = w.finder.add(id: id, path: path) { moves.append(m) }
            }
            guard !moves.isEmpty else { return }
            let found = moves
            Task { @MainActor in UndoHistory.shared.moved(found) }
        }
        let flags = kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagUseExtendedData
        guard let s = FSEventStreamCreate(nil, callback, &context, folders as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.5, UInt32(flags)) else { watcher.release(); return }
        FSEventStreamSetDispatchQueue(s, DispatchQueue(label: "quickstage.undo", qos: .utility))
        FSEventStreamStart(s)
        stream = s
    }

    private func stopWatching() {
        guard let s = stream else { return }
        FSEventStreamStop(s); FSEventStreamInvalidate(s); FSEventStreamRelease(s)
        stream = nil
    }

    private func moved(_ found: [UndoItem.Move]) {
        let new = found.filter { mine.remove(.init(from: $0.from, to: $0.to)) == nil }
        // Only what happens in Finder counts. Other apps rename files constantly while saving.
        let inFinder = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" || Date().timeIntervalSince(finderLeft) < 1.5
        guard recording, inFinder, !new.isEmpty else { return }
        record(new)
        if let first = items.first, first.kind == .trash { announce(first) }
    }

    /// Things moved together come back together.
    func record(_ moves: [UndoItem.Move], at now: Date = Date()) {
        let finder = MoveFinder()
        for m in moves {
            let kind = finder.kind(of: m)
            if kind != .rename, let first = items.first, first.kind == kind, now.timeIntervalSince(first.date) < 1.5, let last = first.moves.last,
               (last.to as NSString).deletingLastPathComponent == (m.to as NSString).deletingLastPathComponent {
                items[0].moves.append(m)
                items[0].name = "\(items[0].moves.count) items"
            } else {
                add(UndoItem(kind: kind, name: ((kind == .rename ? m.to : m.from) as NSString).lastPathComponent, moves: [m], date: now))
            }
        }
        save()
    }

    // MARK: Undo

    func undo(_ given: UndoItem) {
        // The alert may be older than the list, if more files joined the same move.
        guard let item = items.first(where: { $0.id == given.id }), busy.insert(item.id).inserted else { return }
        tap()
        if Demo.on { busy.remove(item.id); remove(item); return }
        Task {
            let problem = await bring(item)
            busy.remove(item.id)
            let name = PrivacyGuard.shared.hidden ? "Done" : item.name
            if let problem {
                IslandState.shared.show(IslandAlert(title: "Couldn't undo that", detail: problem, symbol: "exclamationmark"))
            } else {
                IslandState.shared.show(IslandAlert(title: name, detail: item.kind == .quit ? "Open again" : "Back where it was", symbol: "checkmark", tint: .alertGreen))
            }
        }
    }

    /// Returns why it could not, or nil when it is back.
    private func bring(_ a: UndoItem) async -> String? {
        if a.kind == .quit {
            guard let id = a.bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return "It is not on this Mac now" }
            do { _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init()) } catch { return "It did not open" }
            remove(a)
            return nil
        }
        let back = Array(a.moves.reversed())
        for m in back {
            mine.insert(.init(from: m.to, to: m.from))
            // Coming out of the Trash can take a second step, back to its own name.
            let landed = (m.from as NSString).deletingLastPathComponent + "/" + (m.to as NSString).lastPathComponent
            if a.kind == .trash, landed != m.from { mine.insert(.init(from: landed, to: m.from)) }
        }
        let results = await Task.detached(priority: .userInitiated) { back.map { PutBack.run($0) } }.value
        let left = zip(back, results).filter { $0.1 != nil }
        for (m, _) in left { mine.remove(.init(from: m.to, to: m.from)) }
        guard let why = left.first?.1 else { remove(a); return nil }
        // Keep what is still out of place, unless it is gone for good.
        let still = left.filter { $0.1 != .gone }.map(\.0)
        if still.isEmpty { remove(a) } else if let i = items.firstIndex(where: { $0.id == a.id }) { items[i].moves = still.reversed(); save() }
        return why.rawValue
    }

    private func save() {
        guard !Demo.on else { return }
        saveWork?.cancel()
        let list = items
        let work = DispatchWorkItem { if let d = try? JSONEncoder().encode(list) { AppInfo.write(d, to: "undo.json") } }
        saveWork = work
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.5, execute: work)
    }
}
