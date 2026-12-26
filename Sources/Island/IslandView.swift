import SwiftUI

struct IslandView: View {
    private let state = IslandState.shared
    private let prefs = Prefs.shared

    var body: some View {
        let size = state.size, open = state.mode != .closed
        ZStack(alignment: .top) {
            IslandSurface(open: open, alert: state.mode == .alert, height: size.height, bar: state.bar, radius: state.radius)
                .frame(width: size.width + 2 * IslandState.ear, height: size.height)
            content
                .frame(width: size.width, height: size.height, alignment: .top)
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: state.radius, bottomTrailingRadius: state.radius, style: .continuous))
        }
        .contextMenu {
            Button("Settings") { state.open(.settings) }
            Button("Check for Updates") { Updater.shared.check(asked: true) }
            Divider()
            Button("Quit \(AppInfo.name)") { NSApp.terminate(nil) }
        }
        .foregroundStyle(.white)
        .font(.system(size: 13))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private var content: some View {
        switch state.mode {
        case .closed: ClosedView().transition(.opacity)
        case .alert: if let a = state.alert { AlertView(alert: a).padding(.top, state.bar).transition(Self.arrive) }
        case .page:
            ZStack(alignment: .top) {
                Group {
                    switch state.page {
                    case .playing: PlayingPage()
                    case .clipboard: ClipboardPage()
                    case .undo: UndoPage()
                    case .battery: BatteryPage()
                    case .settings: SettingsPage()
                    }
                }
                .padding(.top, state.bar)
                .id(state.page)
                .transition(Self.arrive)
                PageBar().frame(maxHeight: .infinity, alignment: .bottom)
            }
            .transition(Self.arrive)
        }
    }

    static var arrive: AnyTransition { .asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.97)), removal: .opacity.animation(.easeOut(duration: 0.12))) }
}

/// What sits on either side of the camera when nothing is open.
private struct ClosedView: View {
    private let state = IslandState.shared, media = Media.shared, phone = PhoneActivities.shared

    var body: some View {
        Button { state.open(state.page) } label: {
            HStack(spacing: 0) {
                if let a = phone.current {
                    Image(systemName: a.symbol).font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Text(PrivacyGuard.shared.hidden ? "" : a.short)
                } else if media.isPlaying {
                    Artwork(image: media.art, size: 20, radius: 5)
                    Spacer()
                    Wave(color: media.tint, playing: true)
                } else if Prefs.shared.clock {
                    Spacer()
                    TimelineView(.everyMinute) { Text($0.date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute()) }
                }
            }
            .font(.system(size: 13, weight: .semibold)).monospacedDigit().lineLimit(1)
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity).frame(height: state.bar)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open \(AppInfo.name)")
    }
}

private struct AlertView: View {
    let alert: IslandAlert
    var body: some View {
        HStack(spacing: 10) {
            if let clip = alert.clip {
                ClipTile(clip: clip, size: 36, radius: 9)
            } else if let image = alert.image {
                Artwork(image: image, size: 36, radius: 9)
            } else {
                Image(systemName: alert.symbol).font(.system(size: 17, weight: .medium)).symbolRenderingMode(.monochrome)
                    .frame(width: 36, height: 36).background(alert.tint ?? .white.opacity(0.2), in: Circle())
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(alert.title).font(.system(size: 14, weight: .semibold))
                Text(alert.detail).font(.system(size: 12)).monospacedDigit().foregroundStyle(Color.soft)
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            if let v = alert.value { Text(v).font(.system(size: 20, weight: .semibold)).monospacedDigit().padding(.trailing, 4) }
            ForEach(alert.actions.indices, id: \.self) { i in
                let a = alert.actions[i]
                Button(a.title) { a.run() }.buttonStyle(Pill(kind: a.warm ? .warm : i == alert.actions.count - 1 ? .main : .plain))
            }
        }
        .padding(.horizontal, 12).padding(.bottom, 6)
        .frame(height: 48)
        .accessibilityElement(children: .contain)
        .onAppear { AccessibilityNotification.Announcement("\(alert.title), \(alert.detail)").post() }
    }
}

private struct PageBar: View {
    private let state = IslandState.shared
    var body: some View {
        HStack(spacing: 2) {
            ForEach(Page.allCases, id: \.self) { page in
                let on = state.page == page
                Button { tap(); state.open(page) } label: {
                    Image(systemName: page.symbol).font(.system(size: 14, weight: .medium)).foregroundStyle(on ? .white : .white.opacity(0.8))
                        .frame(maxWidth: .infinity).frame(height: 28)
                        .background(.white.opacity(on ? 0.2 : 0), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain).help(page.name).accessibilityLabel(page.name).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.white.opacity(0.1), in: Capsule())
        .overlay { Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.26), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 0.5) }
        .padding(8)
    }
}

struct Artwork: View {
    var image: NSImage?
    var size: CGFloat
    var radius: CGFloat
    var body: some View {
        ZStack {
            if let image, !PrivacyGuard.shared.hidden { Image(nsImage: image).resizable().aspectRatio(contentMode: .fill) } else {
                Rectangle().fill(.white.opacity(0.16))
                Image(systemName: "play.fill").font(.system(size: size * 0.36)).foregroundStyle(.white.opacity(0.8))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}
