// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

extension Color {
    /// Cards sit just above black, so the island as a whole reads as part of the notch.
    static let tile = Color.white.opacity(0.045)
    /// Home, from back to front: the island is black, a widget sits on it in a cool graphite, and what matters inside
    /// a widget sits in a lighter `well`. Colour is kept for what means something.
    static let widget = Color(red: 0.098, green: 0.106, blue: 0.137)
    static let down = Color(red: 0.35, green: 0.78, blue: 1.0)
    static let up = Color(red: 0.72, green: 0.56, blue: 1.0)
}

struct Card: ViewModifier {
    var padding: CGFloat = 12
    var color = Color.tile
    func body(content: Content) -> some View {
        content.padding(padding).background(color, in: .rect(cornerRadius: 16, style: .continuous))
    }
}
extension View {
    func card(_ padding: CGFloat = 12, color: Color = .tile) -> some View { modifier(Card(padding: padding, color: color)) }
    /// A raised place inside a widget, tinted when what it shows is active.
    func well(_ tint: Color? = nil) -> some View {
        background(tint?.opacity(0.2) ?? .white.opacity(0.06), in: .rect(cornerRadius: 10, style: .continuous))
    }
}

/// Button feedback for everything in the island: a hover fill and a small press.
struct IslandButtonStyle: ButtonStyle {
    var radius: CGFloat = 9
    var fill = 0.0
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(.white.opacity(configuration.isPressed ? 0.22 : hovering ? max(0.13, fill + 0.06) : fill), in: .rect(cornerRadius: radius, style: .continuous))
            .contentShape(.rect)
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: hovering)
            .onHover { hovering = $0 }
    }
}

struct IconButton: View {
    let icon: String
    let label: String
    var size: CGFloat = 12
    var box: CGFloat = 26
    var tint: Color = .white.opacity(0.8)
    /// Shows `label` as a tooltip, for an icon that does not speak for itself.
    var hasHint = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size, weight: .semibold)).foregroundStyle(tint)
                .contentTransition(.symbolEffect(.replace)).frame(width: box, height: box)
        }
        .buttonStyle(IslandButtonStyle(radius: box / 3)).hint(hasHint ? label : "").accessibilityLabel(label)
    }
}

struct SpeedText: View {
    let bytes: Double
    var size: CGFloat = 11
    var unitSize: CGFloat = 9
    var body: some View {
        let s = Format.speed(bytes, bits: Settings.shared.useBits)
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(s.value).font(.system(size: size, weight: .semibold, design: .rounded)).monospacedDigit()
            Text(s.unit).font(.system(size: unitSize, weight: .medium)).foregroundStyle(.white.opacity(0.55))
        }
        .lineLimit(1).fixedSize()
    }
}

/// A speed that follows the network only while it is on screen and holds its last value otherwise.
/// Digits change without a rolling effect: that one redraws in software and cost 30% CPU at rest.
struct LiveSpeed: View {
    let network: NetworkMonitor
    let value: KeyPath<NetworkMonitor, Double>
    let isLive: Bool
    var size: CGFloat = 11
    var unitSize: CGFloat = 9
    @State private var held = 0.0
    var body: some View {
        SpeedText(bytes: isLive ? network[keyPath: value] : held, size: size, unitSize: unitSize).loading(!network.hasSpeeds || Loading.isHeld)
            .onChange(of: isLive) { _, live in if !live { held = network[keyPath: value] } }
    }
}

/// A measured internet speed, or a placeholder until there is one.
struct MeasuredSpeed: View {
    let mbps: Double?
    let isWaiting: Bool
    var size: CGFloat = 11
    var unitSize: CGFloat = 9
    var body: some View {
        if let mbps { SpeedText(bytes: mbps * 125_000, size: size, unitSize: unitSize).loading(Loading.isHeld) }
        else if isWaiting { SpeedText(bytes: 12_500_000, size: size, unitSize: unitSize).loading(true) }
        else { Text("–").font(.system(size: size, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.5)) }
    }
}

extension CAAnimation {
    /// For small, slow movements: fewer frames look the same at this size. A 60 Hz display ignores it, so what never pauses moves in steps instead (Sketch.loop).
    func calm() { preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: 30, preferred: 20) }
}

/// Playing indicator. Core Animation drives it in the window server, so it costs this app nothing per frame.
struct Equalizer: NSViewRepresentable {
    var isPlaying: Bool
    var color: Color

    final class Bars: NSView {
        let bars = (0..<4).map { _ in CALayer() }
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            for b in bars { b.cornerRadius = 1.25; layer?.addSublayer(b) }
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layout() {
            super.layout()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            for (i, b) in bars.enumerated() {
                b.bounds = CGRect(x: 0, y: 0, width: 2.5, height: bounds.height)
                b.position = CGPoint(x: 1.25 + CGFloat(i) * 4.5, y: bounds.midY)
            }
            CATransaction.commit()
        }
        func update(playing: Bool, color: NSColor) {
            for (i, b) in bars.enumerated() {
                b.backgroundColor = color.cgColor
                let moves = playing && Resources.shared.level == .full
                if moves, b.animation(forKey: "eq") == nil {
                    let a = CAKeyframeAnimation(keyPath: "transform.scale.y")
                    let levels: [[CGFloat]] = [[0.35, 0.9, 0.5, 1, 0.35], [0.8, 0.4, 1, 0.55, 0.8], [0.5, 1, 0.35, 0.8, 0.5], [0.9, 0.45, 0.75, 0.3, 0.9]]
                    // In steps, like a holiday's scenery (Sketch.loop): music plays for hours.
                    let n = [16, 14, 18, 15][i], v = levels[i]
                    a.values = (0..<n).map { step -> CGFloat in
                        let x = CGFloat(step * 4) / CGFloat(n), k = Int(x), u = x - CGFloat(k)
                        return v[k] + (v[k + 1] - v[k]) * u * u * (3 - 2 * u)
                    }
                    a.duration = Double(n) / Sketch.rate
                    a.beginTime = 1
                    a.repeatCount = .infinity
                    a.calculationMode = .discrete
                    a.isRemovedOnCompletion = false
                    b.add(a, forKey: "eq")
                } else if !moves { b.removeAnimation(forKey: "eq") }
                b.transform = CATransform3DMakeScale(1, playing ? [0.5, 0.9, 0.65, 0.4][i] : 0.25, 1)
            }
        }
    }
    func makeNSView(context: Context) -> Bars { Bars() }
    func updateNSView(_ v: Bars, context: Context) { v.update(playing: isPlaying, color: NSColor(color)) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Bars, context: Context) -> CGSize? { CGSize(width: 16, height: 13) }
}

/// What this Mac used of the network in the last minute. The path changes once a second and Core Animation scrolls it in between.
struct SpeedGraph: NSViewRepresentable {
    let network: NetworkMonitor
    var isRunning: Bool

    func makeNSView(context: Context) -> Graph { Graph() }
    func updateNSView(_ v: Graph, context: Context) {
        guard isRunning else { v.pause(); return }
        v.update(down: network.downHistory, up: network.upHistory, tick: network.tick)
    }

    final class Graph: NSView {
        private let content = CALayer()
        private let fills = [CAGradientLayer(), CAGradientLayer()]
        private let masks = [CAShapeLayer(), CAShapeLayer()]
        private let lines = [CAShapeLayer(), CAShapeLayer()]
        private var values: [[Double]] = [[], []]
        private var peak = 50_000.0
        private var tick = -1

        override var isFlipped: Bool { true }
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.masksToBounds = true
            layer?.addSublayer(content)
            for i in 0..<2 {
                let c = NSColor(i == 0 ? Color.down : .up)
                fills[i].colors = [c.withAlphaComponent(0.32).cgColor, c.withAlphaComponent(0.02).cgColor]
                fills[i].startPoint = CGPoint(x: 0.5, y: 0); fills[i].endPoint = CGPoint(x: 0.5, y: 1)
                fills[i].mask = masks[i]
                lines[i].strokeColor = c.cgColor; lines[i].fillColor = nil; lines[i].lineWidth = 1.5
                lines[i].lineCap = .round; lines[i].lineJoin = .round
                content.addSublayer(fills[i]); content.addSublayer(lines[i])
            }
            setAccessibilityHidden(true)
        }
        required init?(coder: NSCoder) { fatalError() }

        override func layout() {
            super.layout()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            for l in fills { l.frame = CGRect(x: 0, y: 0, width: bounds.width + step * 2, height: bounds.height) }
            draw(peak)
            CATransaction.commit()
        }

        func pause() { tick = -1; content.removeAllAnimations() }

        func update(down: [Double], up: [Double], tick: Int) {
            guard tick != self.tick else { return }
            let resumed = self.tick == -1
            self.tick = tick
            values = [down, up]
            let old = peak
            peak = max(50_000, down.max() ?? 0, up.max() ?? 0) * 1.1
            CATransaction.begin(); CATransaction.setDisableActions(true)
            draw(peak)
            if !resumed, old != peak {
                for i in 0..<2 {
                    for (l, closed) in [(masks[i], true), (lines[i], false)] {
                        let a = CABasicAnimation(keyPath: "path")
                        a.fromValue = path(values[i], old, closed)
                        a.duration = 0.5
                        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                        l.add(a, forKey: "peak")
                    }
                }
            }
            let slide = CABasicAnimation(keyPath: "transform.translation.x")
            slide.fromValue = 0; slide.toValue = -step
            slide.duration = 1; slide.fillMode = .forwards; slide.isRemovedOnCompletion = false
            content.add(slide, forKey: "slide")
            CATransaction.commit()
        }

        private var step: CGFloat { bounds.width / CGFloat(NetworkMonitor.samples - 3) }

        private func draw(_ peak: Double) {
            for i in 0..<2 { masks[i].path = path(values[i], peak, true); lines[i].path = path(values[i], peak, false) }
        }

        private func path(_ v: [Double], _ peak: Double, _ closed: Bool) -> CGPath? {
            guard v.count > 1, bounds.width > 0 else { return nil }
            let h = bounds.height
            func pt(_ i: Int) -> CGPoint { CGPoint(x: CGFloat(i) * step, y: h - 1 - (h - 3) * min(1, v[i] / peak)) }
            let p = CGMutablePath()
            p.move(to: pt(0))
            for i in 1..<v.count {
                let a = pt(i - 1), b = pt(i), mx = (a.x + b.x) / 2
                p.addCurve(to: b, control1: CGPoint(x: mx, y: a.y), control2: CGPoint(x: mx, y: b.y))
            }
            if closed {
                p.addLine(to: CGPoint(x: pt(v.count - 1).x, y: h)); p.addLine(to: CGPoint(x: 0, y: h)); p.closeSubpath()
            }
            return p
        }
    }
}

struct Ring: View {
    let value: Double
    var tint: Color
    var width: CGFloat = 4
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.14), lineWidth: width)
            Circle().trim(from: 0, to: max(0.001, min(1, value))).stroke(tint, style: .init(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90))
        }
        .animation(.smooth(duration: 0.5), value: value)
    }
}

/// A thin level bar.
struct Meter: View {
    let value: Double
    var tint: Color
    var track = Color.white.opacity(0.16)
    var body: some View {
        GeometryReader { g in
            Capsule().fill(track).overlay(alignment: .leading) { Capsule().fill(tint).frame(width: max(g.size.height, g.size.width * min(1, value))) }
        }
        .animation(.smooth(duration: 0.5), value: value)
    }
}

struct EmptyState: View {
    let icon: String
    let title: String
    let detail: String
    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 22, weight: .medium)).foregroundStyle(.white.opacity(0.45)).padding(.bottom, 2)
            Text(title).font(.system(size: 13, weight: .semibold))
            Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
