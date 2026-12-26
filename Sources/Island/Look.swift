// Colors, shapes and the few controls the island is made of.

import AppKit
import SwiftUI

extension Color {
    static let soft = Color.white.opacity(0.82)
    static let fill = Color.white.opacity(0.09)
    static let on = Color(nsColor: .systemGreen)
    static let bad = Color(nsColor: .systemRed)
    static let pin = Color(nsColor: .systemYellow)
    /// Darker than the system colors, so a white symbol reads on them.
    static let alertGreen = Color(red: 0.14, green: 0.54, blue: 0.24)
    static let alertRed = Color(red: 0.84, green: 0, blue: 0.08)
    static let alertOrange = Color(red: 0.76, green: 0.37, blue: 0)
}

/// Flush with the top of the screen, curving into it at both sides the way the camera housing does.
struct NotchShape: Shape {
    var radius: CGFloat
    var animatableData: CGFloat { get { radius } set { radius = newValue } }

    func path(in r: CGRect) -> Path {
        let e = IslandState.ear, rad = min(radius, (r.height - e) / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addArc(tangent1End: CGPoint(x: r.minX + e, y: r.minY), tangent2End: CGPoint(x: r.minX + e, y: r.minY + e), radius: e)
        p.addArc(tangent1End: CGPoint(x: r.minX + e, y: r.maxY), tangent2End: CGPoint(x: r.midX, y: r.maxY), radius: rad)
        p.addArc(tangent1End: CGPoint(x: r.maxX - e, y: r.maxY), tangent2End: CGPoint(x: r.maxX - e, y: r.midY), radius: rad)
        p.addArc(tangent1End: CGPoint(x: r.maxX - e, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: e)
        p.closeSubpath()
        return p
    }
}

/// Black while closed, so it joins the camera. Glass while open, black at the camera and clearing below it.
struct IslandSurface: View {
    var open: Bool
    var alert: Bool
    var height: CGFloat
    var bar: CGFloat
    var radius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var solid

    var body: some View {
        let shape = NotchShape(radius: radius)
        ZStack {
            if open {
                if solid { shape.fill(Color(white: 0.11)) } else { glass(shape) }
                shape.fill(LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom))
            }
            shape.fill(.black).opacity(open ? 0 : 1)
        }
        .accessibilityHidden(true)
    }

    private var stops: [Gradient.Stop] {
        func at(_ y: CGFloat, _ opacity: Double) -> Gradient.Stop { .init(color: .black.opacity(opacity), location: min(1, y / max(1, height))) }
        return alert ? [at(0, 1), at(bar - 8, 1), at(bar + 10, 0.55), at(bar + 30, 0.34), at(height, 0.3)] : [at(0, 1), at(bar - 5, 1), at(bar + 16, 0.7), at(bar + 50, 0.42), at(height, 0.34)]
    }

    @ViewBuilder private func glass(_ shape: NotchShape) -> some View {
        if #available(macOS 26, *) {
            Color.clear.glassEffect(.regular.tint(.black.opacity(0.3)), in: shape)
        } else {
            Blur().clipShape(shape)
                .overlay { shape.stroke(LinearGradient(colors: [.clear, .white.opacity(0.14), .white.opacity(0.4)], startPoint: .top, endPoint: .bottom), lineWidth: 1) }
                .shadow(color: .black.opacity(0.28), radius: 16, y: 8)
        }
    }
}

/// The glass for macOS 14 and 15, which do not have Liquid Glass.
private struct Blur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

/// Five bars that move while something plays. Core Animation runs it, so it costs the app nothing.
struct Wave: NSViewRepresentable {
    var color: Color
    var playing: Bool

    func makeNSView(context: Context) -> WaveView { WaveView(frame: NSRect(x: 0, y: 0, width: 20.5, height: 16)) }
    func updateNSView(_ v: WaveView, context: Context) { v.set(NSColor(color), playing) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: WaveView, context: Context) -> CGSize? { CGSize(width: 20.5, height: 16) }

    final class WaveView: NSView {
        private var bars: [CALayer] = []
        private var moving: Bool?
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            for i in 0..<5 {
                let b = CALayer()
                b.frame = CGRect(x: CGFloat(i) * 4.5, y: 0, width: 2.5, height: 16)
                b.cornerRadius = 1.25
                b.transform = CATransform3DMakeScale(1, 0.35, 1)
                layer?.addSublayer(b)
                bars.append(b)
            }
            setAccessibilityElement(false)
        }
        required init?(coder: NSCoder) { nil }
        override func viewDidMoveToWindow() { let m = moving; moving = nil; if let m { move(m) } }

        func set(_ color: NSColor, _ playing: Bool) {
            for b in bars { b.backgroundColor = color.cgColor }
            move(playing && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        }
        private func move(_ on: Bool) {
            guard on != moving else { return }
            moving = on
            for (i, b) in bars.enumerated() {
                b.removeAllAnimations()
                guard on else { continue }
                let a = CABasicAnimation(keyPath: "transform.scale.y")
                a.fromValue = 0.3; a.toValue = 1
                a.duration = [0.5, 0.35, 0.43, 0.31, 0.47][i]
                a.timeOffset = [0, 0.25, 0.1, 0.18, 0.35][i]
                a.autoreverses = true; a.repeatCount = .infinity
                a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                a.isRemovedOnCompletion = false
                b.add(a, forKey: "wave")
            }
        }
    }
}

struct Bar: View {
    var value: Double
    var label: String
    var spoken: String
    var change: (Double) -> Void
    var done: (Double) -> Void = { _ in }
    @State private var hover = false
    @State private var dragging: Double?

    var body: some View {
        GeometryReader { g in
            let v = min(1, max(0, dragging ?? value))
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.26))
                Rectangle().fill(.white).frame(width: g.size.width * v)
            }
            .clipShape(Capsule())
            .frame(height: hover || dragging != nil ? 8 : 5)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { let x = min(1, max(0, $0.location.x / max(1, g.size.width))); dragging = x; change(x) }
                .onEnded { _ in if let x = dragging { done(x) }; dragging = nil })
        }
        .frame(height: 16)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(spoken)
        .accessibilityAdjustableAction { d in
            let x = min(1, max(0, value + (d == .increment ? 0.05 : -0.05)))
            change(x); done(x)
        }
    }
}

struct RoundKey: ButtonStyle {
    var size: CGFloat = 36
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, size: size) }
    private struct Face: View {
        let configuration: Configuration
        let size: CGFloat
        @State private var hover = false
        var body: some View {
            configuration.label.frame(width: size, height: size)
                .background(.white.opacity(hover ? 0.14 : 0), in: Circle())
                .scaleEffect(configuration.isPressed ? 0.9 : 1)
                .contentShape(Circle())
                .onHover { hover = $0 }
                .animation(.easeOut(duration: 0.15), value: hover)
        }
    }
}

struct Pill: ButtonStyle {
    enum Kind { case small, plain, main, warm }
    var kind = Kind.small
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, kind: kind) }
    private struct Face: View {
        let configuration: Configuration
        let kind: Kind
        @State private var hover = false
        var body: some View {
            let small = kind == .small, solid = kind == .main || kind == .warm
            configuration.label
                .font(.system(size: small ? 12 : 13, weight: .semibold)).lineLimit(1).fixedSize()
                .foregroundStyle(solid ? .black : .white)
                .padding(.horizontal, small ? 11 : 13)
                .frame(height: small ? 24 : 30)
                // Kept faint: a brighter fill would wash out the white label over a light desktop.
                .background(kind == .warm ? Color.orange : .white.opacity(solid ? 1 : hover ? 0.2 : 0.13), in: Capsule())
                .opacity(solid && hover ? 0.9 : 1)
                .scaleEffect(configuration.isPressed ? 0.96 : 1)
                .contentShape(Capsule())
                .onHover { hover = $0 }
        }
    }
}

/// The macOS switch, at the size these rows need.
struct Switch: View {
    var label: String
    var on: Bool
    var flip: () -> Void
    var body: some View {
        Button(action: flip) {
            Capsule().fill(on ? Color.on : .white.opacity(0.24))
                .frame(width: 38, height: 20)
                .overlay(alignment: on ? .trailing : .leading) {
                    Capsule().fill(.white).frame(width: 22, height: 16).padding(2).shadow(color: .black.opacity(0.25), radius: 1.5, y: 1)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(label, isOn: Binding(get: { on }, set: { _ in flip() })) }
    }
}

/// A group of rows with thin lines between them.
struct Box<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .frame(maxWidth: .infinity)
            .background(Color.fill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct Line: View { var body: some View { Color.white.opacity(0.14).frame(height: 0.5) } }

struct Quiet: View {
    var text: String
    var height: CGFloat = 42
    var body: some View { Text(text).foregroundStyle(Color.soft).padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: height, alignment: .leading) }
}
