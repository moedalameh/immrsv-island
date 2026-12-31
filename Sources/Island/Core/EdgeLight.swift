// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

/// Light around the island's edge: a border, a halo that breathes and a streak that runs along the outline.
/// They sit behind the island, so only what spills over the edge shows. While agents work it has their colour,
/// orange while one waits for you, and on a holiday the colour of that day.
@MainActor
final class EdgeLight {
    enum Mode: Equatable { case off, working([Agent.Kind]), waiting, holiday(Holiday) }

    /// Same shape as the island; the stage moves it with the same springs.
    let halo = CALayer()
    /// The border: a little larger than the island and right behind it.
    let rim = CALayer()
    static let border: CGFloat = 1.5
    let streaks = CALayer()
    private let loop = CAShapeLayer(), once = CAShapeLayer()
    private var mode = Mode.off
    private var size = CGSize.zero

    init() {
        for (l, r) in [(halo, 10.0), (rim, 1.6)] { l.shadowOffset = .zero; l.shadowRadius = r; l.shadowOpacity = 0 }
        rim.shadowOpacity = 0.9; rim.opacity = 0
        for l in [loop, once] {
            l.fillColor = nil; l.lineWidth = 5; l.lineCap = .round; l.lineJoin = .round; l.opacity = 0; l.contentsScale = 2
            l.shadowOffset = .zero; l.shadowRadius = 5; l.shadowOpacity = 1
            streaks.addSublayer(l)
        }
    }

    /// The origin is the top middle of the island.
    func update(_ new: Mode, moves: Bool, size: CGSize, radius r: CGFloat, center: CGPoint) {
        let moved = size != self.size
        guard moved || new != mode || moves != self.moves else { return }
        self.moves = moves
        self.size = size
        let w = size.width / 2, h = size.height, p = CGMutablePath()
        p.move(to: CGPoint(x: -w, y: 0))
        p.addArc(tangent1End: CGPoint(x: -w, y: h), tangent2End: CGPoint(x: 0, y: h), radius: r)
        p.addArc(tangent1End: CGPoint(x: w, y: h), tangent2End: CGPoint(x: w, y: 0), radius: r)
        p.addLine(to: CGPoint(x: w, y: 0))
        CATransaction.begin(); CATransaction.setDisableActions(true)
        streaks.position = center
        loop.path = p; once.path = p
        CATransaction.commit()
        let changed = new != mode
        mode = new
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        loop.removeAllAnimations()
        beats?.cancel()
        if changed {
            halo.removeAnimation(forKey: "breathe")
            CATransaction.begin(); CATransaction.setAnimationDuration(0.5)
            if let first = colors(new).first { tint(first) }
            (halo.shadowOpacity, rim.opacity) = switch new { case .off: (0, 0); case .working: (0.85, 1); case .waiting: (0.6, 1); case .holiday: (0.45, 0.55) }
            CATransaction.commit()
        }
        // A holiday lasts all day, so its light rests. So does the light while the island is open or the Mac is short on power.
        guard !still, moves, new != .off else { return }
        if case .holiday = new { return }
        // In beats with pauses: this can last for hours, and a layer that never rests keeps the screen redrawing.
        let waits = new == .waiting, all = colors(new)
        beats = Task { [weak self] in
            try? await Task.sleep(for: .seconds(moved ? 0.45 : 0))
            var pause = waits ? 5.0 : 6.5, turn = 0
            while !Task.isCancelled {
                guard let self else { return }
                // Agents of different kinds take turns.
                let color = all[turn % all.count]
                turn += 1
                if all.count > 1 { CATransaction.begin(); CATransaction.setAnimationDuration(1.2); self.tint(color); CATransaction.commit() }
                self.run(self.loop, color, waits ? 1.5 : 2.4, 1, 0)
                self.breathe(waits ? [0.5, 1, 0.2, 0.5] : [0.8, 1, 0.55, 0.8])
                try? await Task.sleep(for: .seconds(pause))
                // Eager at first, then patient: you may just be away.
                if waits { pause = min(pause + 1.5, 16) }
            }
        }
    }
    private var beats: Task<Void, Never>?
    private var moves = true

    private func colors(_ m: Mode) -> [NSColor] {
        switch m {
        case .off: []
        case .working(let kinds): kinds.map { NSColor($0.color) }
        case .waiting: [.systemOrange]
        case .holiday(let h): [NSColor(h.tint)]
        }
    }
    private func tint(_ c: NSColor) { halo.shadowColor = c.cgColor; rim.shadowColor = c.cgColor; rim.backgroundColor = c.cgColor }

    private func breathe(_ values: [Double]) {
        let b = CAKeyframeAnimation(keyPath: "shadowOpacity")
        b.values = values; b.duration = 2.4
        b.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 3)
        halo.add(b, forKey: "breathe")
    }

    /// One pass of light, for a moment such as plugging in the charger.
    func flash(_ color: Color) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        run(once, NSColor(color), 1.1, 1, CACurrentMediaTime() + 0.35)
    }

    private func run(_ l: CAShapeLayer, _ color: NSColor, _ time: Double, _ strength: CGFloat, _ start: Double) {
        l.strokeColor = color.blended(withFraction: 0.25, of: .white)?.cgColor
        l.shadowColor = color.cgColor
        func key(_ k: String, _ v: [CGFloat], _ t: [Double]) -> CAKeyframeAnimation {
            let a = CAKeyframeAnimation(keyPath: k)
            a.values = v; a.keyTimes = t.map { NSNumber(value: $0) }; a.duration = time; a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            return a
        }
        let g = CAAnimationGroup()
        g.animations = [key("strokeStart", [0, 0.12, 0.62, 1], [0, 0.35, 0.7, 1]), key("strokeEnd", [0, 0.38, 0.88, 1], [0, 0.35, 0.7, 1]),
                        key("opacity", [0, strength, strength, 0], [0, 0.15, 0.85, 1])]
        g.duration = time; g.beginTime = start
        l.add(g, forKey: "run")
    }
}
