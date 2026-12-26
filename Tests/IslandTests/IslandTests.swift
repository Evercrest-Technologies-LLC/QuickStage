import AppKit
import XCTest
@testable import Island

@MainActor
final class ClipboardTests: XCTestCase {
    private func make() -> (NSPasteboard, ClipboardHistory) {
        let board = NSPasteboard(name: .init("test-\(UUID())"))
        board.clearContents()
        return (board, ClipboardHistory(board: board, saves: false))
    }
    override func tearDown() async throws { IslandState.shared.close() }
    private func copy(_ text: String, _ board: NSPasteboard, _ h: ClipboardHistory) { board.clearContents(); board.setString(text, forType: .string); h.look() }

    func testClickingAnOldCopyOnlyMakesItTheNextPaste() throws {
        let (board, h) = make()
        for t in ["one", "two", "three"] { copy(t, board, h) }
        XCTAssertEqual(h.clips.map(\.text), ["three", "two", "one"])
        let before = h.clips
        h.use(try XCTUnwrap(h.clips.last))
        h.look(); h.look()
        XCTAssertEqual(board.string(forType: .string), "one")
        XCTAssertEqual(h.clips, before, "nothing is copied again, moved or given a new time")
        XCTAssertEqual(h.ready?.text, "one")
        copy("four", board, h)
        XCTAssertEqual(h.ready?.text, "four")
        XCTAssertEqual(h.clips.map(\.text), ["four", "three", "two", "one"])
    }

    func testPasswordsAreNeverKept() {
        let (board, h) = make()
        copy("hello", board, h)
        board.clearContents()
        board.setString("hunter2", forType: .string)
        board.setString("", forType: .init(ClipboardHistory.concealed[0]))
        h.look()
        XCTAssertEqual(h.clips.map(\.text), ["hello"])
        XCTAssertNil(h.ready, "what Command-V pastes now is not in the list, so nothing is marked")
    }

    func testCopyingShowsAnAlertAndNotThePage() {
        let (board, h) = make(), s = IslandState.shared
        defer { s.close() }
        for (text, title) in [("https://example.com", "Link copied"), ("#30D158", "Color copied"), ("hi", "Text copied")] {
            copy(text, board, h)
            XCTAssertEqual(s.mode, .alert); XCTAssertEqual(s.alert?.title, title)
        }
        s.close()
        h.use(h.clips[1])
        h.look()
        XCTAssertEqual(s.mode, .closed, "picking an old copy is not a new copy")
    }

    func testFormattingComesBack() throws {
        let (board, h) = make()
        let html = Data("<b>bold</b>".utf8)
        board.clearContents(); board.setString("bold", forType: .string); board.setData(html, forType: .html); h.look()
        copy("other", board, h)
        h.use(try XCTUnwrap(h.clips.last))
        XCTAssertEqual(board.data(forType: .html), html)
    }

    func testSearchAndGroups() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 15))!
        func clip(_ minutes: Double) -> Clip { Clip(kind: .link, text: "https://www.example.com/tiles", app: "Safari", date: now.addingTimeInterval(-minutes * 60)) }
        XCTAssertEqual([0.5, 30, 100, 300, 1000].map { clip($0).group(now: now, calendar: cal) }, ["Just now", "Last hour", "This afternoon", "This morning", "Yesterday"])
        XCTAssertTrue(clip(1000).matches("yesterday safari", now: now))
        XCTAssertFalse(clip(1000).matches("mail", now: now))
        XCTAssertEqual(clip(1).line, "example.com/tiles")
        XCTAssertEqual(Clip.kind(of: "#1C405F"), .color)
        XCTAssertEqual(Clip.kind(of: "see https://example.com"), .text)
    }

    func testLockComesBackByItself() {
        let (board, h) = make()
        copy("one", board, h)
        Prefs.shared.lock = true
        defer { Prefs.shared.lock = false }
        XCTAssertTrue(h.hidden)
        h.stayUnlocked(for: 0.2)
        XCTAssertFalse(h.hidden)
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        XCTAssertTrue(h.hidden); XCTAssertNil(h.unlockedUntil)
        board.clearContents()
        h.use(h.clips[0])
        XCTAssertNil(board.string(forType: .string), "nothing can be picked while it is locked")
    }

    func testPinsStayOnTop() throws {
        let (board, h) = make()
        for t in ["one", "two"] { copy(t, board, h) }
        h.pin(try XCTUnwrap(h.clips.last))
        XCTAssertEqual(h.groups.first?.name, "Pinned")
        h.clear()
        XCTAssertEqual(h.clips.map(\.text), ["one"])
    }
}

@MainActor
final class UndoTests: XCTestCase {
    func testFindsMovesByFileID() {
        var f = MoveFinder(home: "/Users/a")
        XCTAssertNil(f.add(id: 1, path: "/Users/a/Desktop/x.pdf"))
        let m = f.add(id: 1, path: "/Users/a/.Trash/x.pdf")
        XCTAssertEqual(m.map(f.kind), .trash)
        XCTAssertNil(f.add(id: 2, path: "/Users/a/.Trash/y.pdf"))
        XCTAssertNil(f.add(id: 2, path: "/Users/a/Desktop/y.pdf"), "taking something out of the Trash is not a move to undo")
        XCTAssertNil(f.add(id: 3, path: "/Users/a/Downloads/z.zip.download"))
        XCTAssertNil(f.add(id: 3, path: "/Users/a/Downloads/z.zip"))
    }

    func testPutBackNeverReplacesAFile() throws {
        let fm = FileManager.default, dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: dir.appendingPathComponent("b"), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let a = dir.appendingPathComponent("x.txt").path, b = dir.appendingPathComponent("b/x.txt").path
        try "moved".write(toFile: b, atomically: true, encoding: .utf8)
        try "newer".write(toFile: a, atomically: true, encoding: .utf8)
        let m = UndoItem.Move(from: a, to: b)
        XCTAssertEqual(PutBack.run(m), .taken)
        XCTAssertEqual(try String(contentsOfFile: a, encoding: .utf8), "newer")
        try fm.removeItem(atPath: a)
        XCTAssertNil(PutBack.run(m))
        XCTAssertEqual(try String(contentsOfFile: a, encoding: .utf8), "moved")
        XCTAssertEqual(PutBack.run(m), .taken)

        // A different file now sits where the moved one was.
        try fm.removeItem(atPath: a)
        try "other".write(toFile: b, atomically: true, encoding: .utf8)
        XCTAssertEqual(PutBack.run(UndoItem.Move(from: a, to: b, file: 1)), .gone)
        XCTAssertFalse(fm.fileExists(atPath: a))
    }
}

@MainActor
final class HoverTests: XCTestCase {
    private var at = NSPoint.zero, down = false
    fileprivate func wait(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }

    func testHoverOpensAndLeavingCloses() throws {
        _ = NSApplication.shared
        let c = IslandController(), s = IslandState.shared
        c.pointer = { self.at }; c.pressed = { self.down }
        defer { s.close(); c.panel.orderOut(nil) }
        let top = NSPoint(x: c.panel.frame.midX, y: c.panel.frame.maxY - 2), away = NSPoint(x: top.x, y: top.y - 420)
        func go(_ p: NSPoint) { at = p; c.pointerMoved() }

        s.close(); s.page = .playing
        go(top); wait(0.03); go(away); wait(0.3)
        XCTAssertEqual(s.mode, .closed, "a quick pass does not open it")
        go(top); wait(0.25)
        XCTAssertEqual(s.mode, .page)
        go(away); wait(0.1); go(top); wait(0.4)
        XCTAssertEqual(s.mode, .page, "slipping off for a moment does not close it")

        s.settingsGroup = .general; s.open(.settings)
        let low = NSPoint(x: top.x, y: c.panel.frame.maxY - s.size.height + 4)
        go(low); s.open(.playing); wait(0.6)
        XCTAssertFalse(c.outline(s.size).contains(low))
        XCTAssertEqual(s.mode, .page, "a shorter page is not the pointer leaving")
        go(away); wait(0.5)
        XCTAssertEqual(s.mode, .closed, "leaving closes it")

        go(top); wait(0.25); down = true; go(away); wait(0.5)
        XCTAssertEqual(s.mode, .page, "a drag holds it open")
        down = false; c.pointerMoved(); wait(0.5)
        XCTAssertEqual(s.mode, .closed)

        s.show(IslandAlert(title: "Alarm", detail: "", symbol: "alarm", stays: true))
        go(top); wait(0.2); go(away); wait(0.5)
        XCTAssertEqual(s.mode, .alert, "the pointer does not dismiss an alarm")
        s.show(IslandAlert(title: "Charging", detail: "", symbol: "bolt"))
        XCTAssertEqual(s.alert?.title, "Alarm", "and nothing else replaces it")
    }
}

extension HoverTests {
    func testFullScreen() {
        _ = NSApplication.shared
        let c = IslandController(), s = IslandState.shared, p = Prefs.shared
        s.close(); s.page = .playing
        var at = NSPoint(x: c.panel.frame.midX, y: 100)
        c.pointer = { at }; c.pressed = { false }
        wait(1.4)
        defer { p.fullScreen = false; s.close(); c.fullScreen = false; c.panel.orderOut(nil) }
        let top = c.panel.frame.maxY
        func go(_ x: CGFloat, _ y: CGFloat) { at = NSPoint(x: x, y: y); c.pointerMoved() }

        p.fullScreen = false; c.fullScreen = true
        XCTAssertFalse(c.visible, "off: it leaves in full screen")
        go(at.x, top - 12); wait(0.25)
        XCTAssertFalse(c.visible); XCTAssertEqual(s.mode, .closed, "using the app near the top does not bring it out")
        go(c.panel.frame.minX - 60, top - 1)
        XCTAssertTrue(c.visible, "reaching the very top does")
        go(c.panel.frame.midX, top - 1); wait(0.3)
        XCTAssertEqual(s.mode, .page, "and resting on it opens it")
        go(at.x, 100); wait(0.6)
        XCTAssertEqual(s.mode, .closed); XCTAssertFalse(c.visible, "leaving puts it away")
        s.show(IslandAlert(title: "Text copied", detail: "", symbol: "doc"))
        XCTAssertFalse(c.visible)
        s.show(IslandAlert(title: "Alarm", detail: "", symbol: "alarm", stays: true))
        XCTAssertTrue(c.visible, "an alarm still shows")
        s.close(); wait(0.2)
        XCTAssertFalse(c.visible)

        p.fullScreen = true
        XCTAssertTrue(c.visible, "on: it stays")
        p.fullScreen = false
        XCTAssertFalse(c.visible)
        c.fullScreen = false
        XCTAssertTrue(c.visible, "back on the desktop it is always there")
    }

    func testReadsTheDisplaysCurrentSpace() {
        let list: [[String: Any]] = [["Display Identifier": "A", "Current Space": ["type": 0]], ["Display Identifier": "B", "Current Space": ["type": 4]]]
        XCTAssertFalse(FullScreen.isFull(list, display: "A")); XCTAssertTrue(FullScreen.isFull(list, display: "B"))
        XCTAssertTrue(FullScreen.isFull([["Display Identifier": "Main", "Current Space": ["type": 4]]], display: "A"))
        XCTAssertFalse(FullScreen.isFull([], display: nil))
    }
}

@MainActor
final class SmallTests: XCTestCase {
    func testVersions() {
        XCTAssertTrue(Updater.isNewer("1.10.0", than: "1.9.2"))
        XCTAssertFalse(Updater.isNewer("1.0.0", than: "1.0.0"))
    }
    func testPhoneActivities() {
        let ride = PhoneActivity.parse(id: "x", title: "Uber, 4 min away, Silver Prius", description: "")
        XCTAssertEqual(ride, PhoneActivity(id: "x", title: "4 min away", detail: "Uber, Silver Prius"))
        XCTAssertEqual(ride?.short, "4m"); XCTAssertEqual(ride?.symbol, "car.fill"); XCTAssertEqual(ride?.isAlarm, false)
        XCTAssertNil(PhoneActivity.parse(id: "x", title: "Live Activities", description: ""))
    }
    func testMediaUpdatesMerge() {
        let a: [String: Any] = ["title": "Song", "artist": "Band", "playing": true, "elapsedTimeMicros": 5_000_000]
        let b = MediaHelper.merge(a, ["playing": false, "artist": NSNull()], isDiff: true)
        let i = MediaHelper.info(b, timed: false)
        XCTAssertEqual(i.title, "Song"); XCTAssertEqual(i.artist, ""); XCTAssertFalse(i.playing); XCTAssertNil(i.elapsed)
        XCTAssertEqual(MediaHelper.info(a, timed: true).elapsed, 5)
    }
}
