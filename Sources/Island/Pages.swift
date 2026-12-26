import SwiftUI
import UniformTypeIdentifiers

// MARK: Playing

struct PlayingPage: View {
    private let media = Media.shared, volume = Volume.shared
    @State private var dragging: Double?

    var body: some View {
        let hidden = PrivacyGuard.shared.hidden, has = media.hasMedia
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                Artwork(image: media.art, size: 46, radius: 10)
                VStack(alignment: .leading, spacing: 1) {
                    Text(!has ? "Nothing playing" : hidden ? "Playing" : media.title).font(.system(size: 15, weight: .semibold))
                    Text(!has ? (media.missing ? "This copy is missing its media helper" : "Start something in any app") : hidden ? "Title hidden" : media.subtitle).foregroundStyle(Color.soft)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                if has { Wave(color: media.tint, playing: media.isPlaying) }
            }
            .frame(height: 46)

            TimelineView(.periodic(from: .now, by: media.isPlaying ? 0.5 : 60)) { t in
                let p = dragging ?? media.position(at: t.date), d = media.duration
                HStack(spacing: 8) {
                    Text(clock(p)).frame(width: 40, alignment: .leading)
                    Bar(value: d > 0 ? p / d : 0, label: "Position", spoken: clock(p)) { dragging = $0 * d } done: { media.seek(to: $0 * d); dragging = nil }
                        .disabled(d <= 0)
                    Text(d > 0 ? "-" + clock(max(0, d - p)) : "--:--").frame(width: 40, alignment: .trailing)
                }
                .font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(Color.soft)
            }
            .frame(height: 16).padding(.top, 8)

            HStack(spacing: 18) {
                Button { tap(); media.previous() } label: { Image(systemName: "backward.fill").font(.system(size: 17)) }.buttonStyle(RoundKey()).accessibilityLabel("Previous")
                Button { tap(); media.toggle() } label: { Image(systemName: media.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 24)).contentTransition(.symbolEffect(.replace)) }
                    .buttonStyle(RoundKey(size: 38)).accessibilityLabel(media.isPlaying ? "Pause" : "Play")
                Button { tap(); media.next() } label: { Image(systemName: "forward.fill").font(.system(size: 17)) }.buttonStyle(RoundKey()).accessibilityLabel("Next")
            }
            .frame(height: 38)

            HStack(spacing: 8) {
                Image(systemName: "speaker.fill").font(.system(size: 10))
                Bar(value: volume.level, label: "Volume", spoken: "\(Int(volume.level * 100)) percent") { volume.set($0) }.disabled(!volume.adjustable)
                Image(systemName: "speaker.wave.3.fill").font(.system(size: 10))
            }
            .foregroundStyle(Color.soft).frame(height: 18).opacity(volume.adjustable ? 1 : 0.5)
        }
        .padding(.horizontal, 16).padding(.top, 2)
    }

    private func clock(_ s: Double) -> String {
        let n = Int(max(0, s))
        return n >= 3600 ? String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60) : String(format: "%d:%02d", n / 60, n % 60)
    }
}

// MARK: Clipboard

struct ClipboardPage: View {
    private let history = ClipboardHistory.shared
    @FocusState private var typing: Bool

    var body: some View {
        @Bindable var history = history
        VStack(spacing: 0) {
            if let c = history.ready {
                HStack(spacing: 10) {
                    ClipTile(clip: c, size: 30, radius: 8)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(c.line).font(.system(size: 14, weight: .semibold))
                        Text("Ready to paste").font(.system(size: 11)).foregroundStyle(Color.soft)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    Text("⌘V").font(.system(size: 12, weight: .semibold)).padding(.horizontal, 7).padding(.vertical, 3)
                        .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .padding(.leading, 4).padding(.trailing, 6).frame(height: 44)
                .accessibilityElement(children: .combine)
            }
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.soft)
                TextField("Search", text: $history.query, prompt: Text("Search").foregroundStyle(.white.opacity(0.72))).textFieldStyle(.plain).focused($typing).disabled(history.hidden)
                if !history.query.isEmpty {
                    Button { history.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.soft) }.buttonStyle(.plain).accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 10).frame(height: 28)
            .background(.white.opacity(0.13), in: Capsule())
            .contentShape(Capsule()).onTapGesture { typing = true }
            .padding(.top, 4).padding(.bottom, 6)

            Box { list }.frame(height: history.listHeight)
        }
        .padding(.horizontal, 8).padding(.top, 2)
        .animation(.easeOut(duration: 0.25), value: history.query)
    }

    @ViewBuilder private var list: some View {
        let groups = history.groups
        if !Prefs.shared.clipboard { Quiet(text: "Clipboard history is off.", height: 40) }
        else if PrivacyGuard.shared.hidden { Quiet(text: "Hidden while others can see.", height: 40) }
        else if history.locked {
            HStack { Text("Locked").foregroundStyle(Color.soft); Spacer(); Button("Unlock") { history.unlock() }.buttonStyle(Pill()) }.padding(.leading, 12).padding(.trailing, 8).frame(height: 40)
        }
        else if groups.isEmpty { Quiet(text: history.query.isEmpty ? "Copy something and it shows up here." : "Nothing copied matches that.", height: 40) }
        else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(groups, id: \.name) { g in
                        Text(g.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.soft).padding(.horizontal, 12).padding(.top, 4).frame(height: 24).accessibilityAddTraits(.isHeader)
                        ForEach(g.clips) { ClipRow(clip: $0) }
                    }
                }
                .padding(.bottom, 4)
            }
            .scrollIndicators(.never)
        }
    }
}

private struct ClipRow: View {
    let clip: Clip
    private let history = ClipboardHistory.shared
    @State private var hover = false

    var body: some View {
        let on = history.current == clip.id
        Button { history.use(clip) } label: {
            HStack(spacing: 9) {
                ClipTile(clip: clip, size: 20, radius: 5)
                Text(clip.line).lineLimit(1)
                Spacer(minLength: 0)
                Text(time).font(.system(size: 11)).monospacedDigit().foregroundStyle(Color.soft).fixedSize().opacity(hover ? 0 : 1)
            }
            .padding(.leading, 8).padding(.trailing, 10).frame(height: 32)
            .background(.white.opacity(on ? 0.2 : hover ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .trailing) {
            if hover {
                Button { tap(); history.pin(clip) } label: { Image(systemName: clip.pinned ? "pin.fill" : "pin").font(.system(size: 12)).foregroundStyle(clip.pinned ? Color.pin : .white).frame(width: 30, height: 28).contentShape(Rectangle()) }
                    .buttonStyle(.plain).padding(.trailing, 2)
            }
        }
        .padding(.horizontal, 4)
        .onHover { hover = $0 }
        .contextMenu {
            Button(clip.pinned ? "Unpin" : "Pin") { history.pin(clip) }
            Button("Delete") { history.remove(clip) }
            Divider()
            Button("Clear History") { history.clear() }
        }
        .accessibilityLabel("\(clip.line), copied \(time)" + (clip.app.map { " in \($0)" } ?? "") + (on ? ", ready to paste" : ""))
        .accessibilityAction(named: clip.pinned ? "Unpin" : "Pin") { history.pin(clip) }
    }

    private var time: String {
        Calendar.current.isDateInToday(clip.date) || !clip.pinned ? clip.date.formatted(date: .omitted, time: .shortened) : clip.date.formatted(.dateTime.weekday(.wide))
    }
}

struct ClipTile: View {
    let clip: Clip
    let size: CGFloat
    let radius: CGFloat
    var body: some View {
        let s = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            if let t = ClipboardHistory.shared.thumb(clip) { Image(nsImage: t).resizable().aspectRatio(contentMode: .fill) } else {
                if clip.kind == .file, let path = clip.files?.first { Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable() } else { s.fill(fill) }
                if clip.kind != .color, clip.kind != .file || clip.files == nil { Image(systemName: symbol).font(.system(size: size * 0.52, weight: .medium)).foregroundStyle(clip.kind == .file ? Color(white: 0.35) : .white) }
            }
        }
        .frame(width: size, height: size).clipShape(s)
        .overlay { s.strokeBorder(.white.opacity(clip.kind == .file && clip.files != nil ? 0 : 0.25), lineWidth: 0.5) }
        .accessibilityHidden(true)
    }
    private var symbol: String { switch clip.kind { case .text: "text.alignleft"; case .link: "link"; case .photo: "photo"; case .file: "doc.fill"; case .color: "circle" } }
    private var fill: AnyShapeStyle {
        switch clip.kind {
        case .text: AnyShapeStyle(.white.opacity(0.2))
        case .link: AnyShapeStyle(Color(red: 0.04, green: 0.42, blue: 0.86))
        case .photo: AnyShapeStyle(LinearGradient(colors: [Color(red: 1, green: 0.73, blue: 0.54), Color(red: 0.85, green: 0.31, blue: 0.48), Color(red: 0.42, green: 0.23, blue: 0.66)], startPoint: .top, endPoint: .bottom))
        case .file: AnyShapeStyle(.white)
        case .color: AnyShapeStyle(Color(hex: clip.text))
        }
    }
}

extension Color {
    init(hex: String) {
        var h = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# \n\t"))
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        let n = UInt32(h, radix: 16) ?? 0
        self.init(red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
    }
}

// MARK: Undo

struct UndoPage: View {
    private let history = UndoHistory.shared
    var body: some View {
        let items = history.shown
        Box {
            if items.isEmpty {
                Quiet(text: !Prefs.shared.undo ? "Undo history is off." : PrivacyGuard.shared.hidden ? "Hidden while others can see." : "Nothing to undo.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(items) { item in
                            HStack(spacing: 10) {
                                Image(nsImage: icon(item)).resizable().frame(width: 26, height: 26).accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(item.name).font(.system(size: 13, weight: .medium)).truncationMode(.middle)
                                    TimelineView(.everyMinute) { Text("\(item.kind.rawValue), \(item.when($0.date))") }.font(.system(size: 11)).foregroundStyle(Color.soft)
                                }
                                .lineLimit(1)
                                Spacer(minLength: 0)
                                Button(item.verb) { history.undo(item) }.buttonStyle(Pill()).accessibilityLabel("\(item.verb), \(item.name)")
                            }
                            .padding(.leading, 10).padding(.trailing, 8).frame(height: 42)
                            .overlay(alignment: .top) { if item.id != items.first?.id { Line() } }
                        }
                    }
                }
                .scrollIndicators(.never)
                .frame(height: 42 * CGFloat(min(4, items.count)))
            }
        }
        .contextMenu { Button("Clear History") { history.clear() } }
        .padding(.horizontal, 8).padding(.top, 4)
    }

    private func icon(_ item: UndoItem) -> NSImage {
        if item.kind == .quit, let id = item.bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) { return NSWorkspace.shared.icon(forFile: url.path) }
        let ext = ((item.moves.first?.from ?? item.name) as NSString).pathExtension
        return NSWorkspace.shared.icon(for: UTType(filenameExtension: ext) ?? .item)
    }
}

// MARK: Battery

struct BatteryPage: View {
    private let batteries = Batteries.shared
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                if batteries.rings.isEmpty { Text("No batteries to show").foregroundStyle(Color.soft) }
                ForEach(batteries.rings) { RingView(ring: $0).frame(maxWidth: .infinity) }
            }
            .frame(height: 69)
            Box {
                row("macbook", "MacBook") { Text(batteries.power).foregroundStyle(Color.soft).padding(.trailing, 6) }
                ForEach(batteries.rows) { d in
                    row(d.symbol, d.shortName) {
                        if d.isAudio {
                            Button(batteries.busy == d.id ? "Wait" : d.connected ? "Disconnect" : "Connect") { tap(); batteries.toggle(d) }.buttonStyle(Pill()).disabled(batteries.busy != nil)
                        } else { Text(d.levels.first.map { "\($0.level)%" } ?? "Connected").foregroundStyle(Color.soft).padding(.trailing, 6) }
                    }
                    .overlay(alignment: .top) { Line() }
                }
                if batteries.bluetoothOff {
                    row("airpods", "AirPods") {
                        Button("Allow Bluetooth") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth")!) }.buttonStyle(Pill())
                    }
                    .overlay(alignment: .top) { Line() }
                }
            }
        }
        .padding(.horizontal, 8).padding(.top, 7)
    }

    private func row(_ symbol: String, _ name: String, @ViewBuilder _ end: () -> some View) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 14)).frame(width: 20)
            Text(name).lineLimit(1)
            Spacer(minLength: 4)
            end()
        }
        .padding(.leading, 12).padding(.trailing, 6).frame(height: 34)
    }
}

private struct RingView: View {
    let ring: Batteries.Ring
    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                Circle().stroke(.white.opacity(0.2), lineWidth: 5)
                Circle().trim(from: 0, to: Double(ring.level) / 100).stroke(ring.level <= 20 && !ring.charging ? Color.bad : .on, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(ring.level)%").font(.system(size: ring.level == 100 ? 12 : 13, weight: .semibold)).monospacedDigit()
            }
            .padding(2.5).frame(width: 50, height: 50)
            .overlay(alignment: .top) {
                if ring.charging { Image(systemName: "bolt.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.on).padding(2).background(.black.opacity(0.75), in: Circle()).offset(y: -5) }
            }
            Text(ring.name).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.soft).lineLimit(1)
        }
        .accessibilityElement()
        .accessibilityLabel(ring.name)
        .accessibilityValue("\(ring.level) percent" + (ring.charging ? ", charging" : ""))
    }
}

// MARK: Settings

@MainActor
struct Setting: Identifiable {
    enum Kind { case flag(ReferenceWritableKeyPath<Prefs, Bool>), pick(ReferenceWritableKeyPath<Prefs, String>, [String]), login }
    var name: String
    var kind: Kind
    nonisolated var id: String { name }
}

@MainActor
enum SettingsGroup: String, CaseIterable {
    case general = "General", island = "Island", alerts = "Alerts", history = "History", privacy = "Privacy"

    var count: Int { rows.count }
    var rows: [Setting] {
        switch self {
        case .general: [Setting(name: "Open at login", kind: .login), Setting(name: "Show on", kind: .pick(\.display, ["Automatic", "Built-in display", "Main display"])),
                        Setting(name: "Show in full screen", kind: .flag(\.fullScreen)), Setting(name: "Trackpad feedback", kind: .flag(\.haptic)), Setting(name: "Update automatically", kind: .flag(\.updates))]
        case .island: [Setting(name: "Open on hover", kind: .flag(\.hover)), Setting(name: "Two-finger swipe", kind: .flag(\.swipe)),
                       Setting(name: "Peek when a new one plays", kind: .flag(\.peek)), Setting(name: "Show time when idle", kind: .flag(\.clock))]
        case .alerts: [Setting(name: "Charging and low battery", kind: .flag(\.battery)), Setting(name: "AirPods and devices", kind: .flag(\.devices)),
                       Setting(name: "Copied items", kind: .flag(\.copies)), Setting(name: "iPhone alarms and activities", kind: .flag(\.iphone)), Setting(name: "Screen glow", kind: .flag(\.glow))]
        case .history: [Setting(name: "Clipboard history", kind: .flag(\.clipboard)), Setting(name: "Undo history", kind: .flag(\.undo)),
                        Setting(name: "Keep for", kind: .pick(\.keep, ["24 hours", "7 days"])), Setting(name: "Lock with Touch ID", kind: .flag(\.lock))]
        case .privacy: [Setting(name: "Hide titles when sharing", kind: .flag(\.hideSharing)), Setting(name: "Hide titles when presenting", kind: .flag(\.hidePresenting)), Setting(name: "Hide titles on camera", kind: .flag(\.hideCamera))]
        }
    }
}

struct SettingsPage: View {
    private let state = IslandState.shared, prefs = Prefs.shared

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(SettingsGroup.allCases, id: \.self) { g in
                    let on = state.settingsGroup == g
                    Button {
                        IslandController.shared?.willChangePage(from: state.size)
                        withAnimation(IslandState.spring) { state.settingsGroup = g }
                    } label: {
                        Text(g.rawValue).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(on ? .white : Color.soft).fixedSize()
                            .padding(.horizontal, 7).frame(height: 24).background(.white.opacity(on ? 0.2 : 0), in: Capsule()).contentShape(Capsule())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                    if g != .privacy { Spacer(minLength: 0) }
                }
            }
            .frame(height: 28)
            Box {
                ForEach(state.settingsGroup.rows) { s in
                    HStack(spacing: 10) {
                        Text(s.name).lineLimit(1)
                        Spacer(minLength: 0)
                        control(s)
                    }
                    .padding(.leading, 12).padding(.trailing, 10).frame(height: 32)
                    .overlay(alignment: .top) { if s.id != state.settingsGroup.rows.first?.id { Line() } }
                }
            }
        }
        .padding(.horizontal, 8).padding(.top, 2)
    }

    @ViewBuilder private func control(_ s: Setting) -> some View {
        switch s.kind {
        case .flag(let key): Switch(label: s.name, on: prefs[keyPath: key]) { tap(); withAnimation(.snappy(duration: 0.24)) { prefs[keyPath: key].toggle() } }
        case .login: Switch(label: s.name, on: prefs.openAtLogin) { tap(); withAnimation(.snappy(duration: 0.24)) { prefs.setOpenAtLogin(!prefs.openAtLogin) } }
        case .pick(let key, let choices):
            Button {
                tap()
                let i = choices.firstIndex(of: prefs[keyPath: key]) ?? 0
                prefs[keyPath: key] = choices[(i + 1) % choices.count]
            } label: {
                HStack(spacing: 4) { Text(prefs[keyPath: key]); Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)) }
                    .foregroundStyle(Color.soft).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(s.name).accessibilityValue(prefs[keyPath: key])
        }
    }
}
