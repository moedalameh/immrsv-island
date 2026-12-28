// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import AppKit

struct ScenePlay: Equatable {
    let id = UUID()
    let holiday: Holiday
    /// Holidays with more than one scene take turns.
    let variant: Int
}

/// Plays one short holiday scene inside the closed island, which grows a little to make room for it.
/// The camera covers the middle, so whatever crosses passes behind it, with its feet in view below.
/// Every animation is finite and handed to Core Animation in one go.
@MainActor
final class HolidaySceneView: NSView {
    static let wing: CGFloat = 100
    static let drop: CGFloat = 14
    static let duration = 14.0

    private var playing: ScenePlay?
    private var stage = CALayer()
    private var start = 0.0
    override var isFlipped: Bool { true }

    override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true; setAccessibilityHidden(true) }
    required init?(coder: NSCoder) { fatalError() }

    private var w: CGFloat { bounds.width }
    private var h: CGFloat { bounds.height }
    /// Where things stand.
    private var floor: CGFloat { h - 3 }

    func play(_ p: ScenePlay?, notch: CGSize) {
        guard p != playing else { return }
        playing = p
        let old = stage
        // The slot fades out first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { old.removeFromSuperlayer() }
        guard let p, w > 0 else { return }
        stage = CALayer()
        layer?.addSublayer(stage)
        start = CACurrentMediaTime() + 0.5
        CATransaction.begin(); CATransaction.setDisableActions(true)
        switch p.holiday {
        case .christmas: p.variant % 2 == 0 ? snowplow() : santa()
        case .newYear: newYear(p.variant)
        case .easter: bunny([0xF6B8CC, 0xA9DCCB, 0xF9E08B, 0xBDB9F2], band: 0xFFFFFF)
        case .orthodoxEaster: bunny([0xC43A32, 0xB02E28, 0xD04A3E, 0xB93630], band: 0xF2CE7A)
        case .halloween: ghost()
        case .valentine: arrow()
        case .ramadan: city(celebrates: false)
        case .eidFitr: city(celebrates: true)
        case .eidAdha: sheep()
        }
        CATransaction.commit()
    }

    // MARK: Drawing

    private typealias P = CGPoint
    private func c(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a) }
    @discardableResult
    private func fill(_ p: CGPath, _ hex: UInt32, _ l: CALayer, alpha: CGFloat = 1, glow: CGFloat = 0) -> CAShapeLayer {
        let s = CAShapeLayer(); s.path = p; s.fillColor = c(hex, alpha); s.contentsScale = 2
        if glow > 0 { s.shadowColor = c(hex); s.shadowRadius = glow; s.shadowOpacity = 0.9; s.shadowOffset = .zero }
        l.addSublayer(s); return s
    }
    @discardableResult
    private func line(_ pts: [P], _ hex: UInt32, _ width: CGFloat, _ l: CALayer) -> CAShapeLayer {
        let p = CGMutablePath(); p.addLines(between: pts); return stroke(p, hex, width, l)
    }
    @discardableResult
    private func stroke(_ p: CGPath, _ hex: UInt32, _ width: CGFloat, _ l: CALayer) -> CAShapeLayer {
        let s = CAShapeLayer(); s.path = p; s.fillColor = nil; s.strokeColor = c(hex); s.lineWidth = width; s.lineCap = .round; s.lineJoin = .round; s.contentsScale = 2
        l.addSublayer(s); return s
    }
    private func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath { CGPath(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h), transform: nil) }
    private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat = 0) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: min(r, w / 2), cornerHeight: min(r, h / 2), transform: nil)
    }
    private func poly(_ pts: [(CGFloat, CGFloat)]) -> CGPath { let p = CGMutablePath(); p.addLines(between: pts.map { P(x: $0.0, y: $0.1) }); p.closeSubpath(); return p }
    private func path(_ draw: (CGMutablePath) -> Void) -> CGPath { let p = CGMutablePath(); draw(p); return p }
    private func group(_ x: CGFloat = 0, _ y: CGFloat = 0, in l: CALayer? = nil) -> CALayer {
        let g = CALayer(); g.position = P(x: x, y: y); (l ?? stage).addSublayer(g); return g
    }

    // MARK: Moving

    private enum Ease { case linear, out, into, both }
    /// Values are absolute. A layer holds its first value before `at` and its last one afterwards.
    /// Add movements of the same property in order: only the first one may hold its value beforehand.
    private func move(_ l: CALayer, _ key: String, _ v: [Any], at: Double, for d: Double, times: [Double]? = nil, _ ease: Ease = .both, repeats: Float = 1) {
        let a = CAKeyframeAnimation(keyPath: key)
        a.values = v; a.keyTimes = times?.map { NSNumber(value: $0) }
        a.duration = d; a.repeatCount = repeats
        let isFirst = !(l.animationKeys() ?? []).contains { k in
            let other = k.split(separator: "@")[0]
            return other == key || other.hasPrefix(key + ".") || key.hasPrefix(other + ".")
        }
        a.beginTime = start + at; a.fillMode = isFirst ? .both : .forwards; a.isRemovedOnCompletion = false
        let name: CAMediaTimingFunctionName = switch ease { case .linear: .linear; case .out: .easeOut; case .into: .easeIn; case .both: .easeInEaseOut }
        let f = CAMediaTimingFunction(name: name)
        a.timingFunctions = Array(repeating: f, count: v.count - 1)
        a.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        l.add(a, forKey: key + "@" + String(at))
    }
    private func at(_ x: CGFloat, _ y: CGFloat) -> NSValue { NSValue(point: P(x: x, y: y)) }
    private func pop(_ l: CALayer, at t: Double) { move(l, "transform.scale", [0, 1.25, 0.92, 1], at: t, for: 0.45, times: [0, 0.5, 0.78, 1], .out) }

    private func stars(_ n: Int, from t: Double = 0) {
        for i in 0..<n {
            // Only where the sky shows: beside the camera.
            let x = i % 2 == 0 ? CGFloat.random(in: 12...Self.wing - 8) : CGFloat.random(in: w - Self.wing + 8...w - 46)
            let s = fill(oval(x, .random(in: 5...19), 1.5, 1.5), 0xFFFFFF, stage)
            move(s, "opacity", [0, 0.9, 0.35, 0.9, 0.5], at: t + .random(in: 0...1.5), for: 9)
        }
    }

    // MARK: Christmas

    private func flakes(_ n: Int, over time: Double) {
        for _ in 0..<n {
            let r = CGFloat.random(in: 1.4...2.8), x = CGFloat.random(in: 4...w - 4), d = Double.random(in: 2.4...3.6)
            let f = fill(oval(0, 0, r, r), 0xFFFFFF, stage, alpha: .random(in: 0.6...1))
            f.position = P(x: x, y: -6)
            move(f, "position", [at(x, -6), at(x + .random(in: -7...7), h * 0.5), at(x + .random(in: -7...7), h + 4)], at: .random(in: 0...time), for: d, .linear)
        }
    }

    private func snowplow() {
        flakes(64, over: 6)
        // The snow settles in uneven drifts.
        let step: CGFloat = 9, n = Int(w / step) + 2
        let drifts: [CGFloat] = (0..<n).map { i in
            let k = CGFloat(i), wide: CGFloat = 2.6 * sin(k * 0.9), fine: CGFloat = 1.6 * sin(k * 2.3 + 1)
            return 8 + wide + fine
        }
        func bank(_ k: CGFloat) -> CGPath {
            path { p in
                p.move(to: P(x: -2, y: h + 1)); p.addLine(to: P(x: -2, y: h - drifts[0] * k))
                for i in 1..<n {
                    let a = P(x: CGFloat(i - 1) * step, y: h - drifts[i - 1] * k), b = P(x: CGFloat(i) * step, y: h - drifts[i] * k), m = (a.x + b.x) / 2
                    p.addCurve(to: b, control1: P(x: m, y: a.y), control2: P(x: m, y: b.y))
                }
                p.addLine(to: P(x: w + 20, y: h + 1)); p.closeSubpath()
            }
        }
        let snow = fill(bank(0), 0xF4F8FF, stage)
        move(snow, "path", [bank(0), bank(0.45), bank(1)], at: 1.4, for: 6, .linear)
        let from: CGFloat = -64, to = w + 60, begin = 7.8, time = 4.8
        // What the blade has passed is gone.
        let mask = CALayer(); mask.backgroundColor = .black; mask.anchorPoint = .zero; mask.bounds = CGRect(x: 0, y: 0, width: w * 2, height: h * 2)
        snow.mask = mask
        move(mask, "position.x", [from + 20, to + 20], at: begin, for: time, .linear)

        let truck = group(from, floor)
        move(truck, "position.x", [from, to], at: begin, for: time, .linear)
        let body = group(in: truck)
        move(body, "position.y", [0, -0.7, 0], at: begin, for: 0.22, repeats: 22)
        // Beam, pushed snow, then the truck itself.
        let beam = CAGradientLayer(), cone = CAShapeLayer()
        beam.frame = CGRect(x: 13, y: -20, width: 48, height: 24); beam.colors = [c(0xFFE9A8, 0.34), c(0xFFE9A8, 0)]
        beam.startPoint = P(x: 0, y: 0.5); beam.endPoint = P(x: 1, y: 0.5)
        cone.path = poly([(0, 9), (0, 11), (48, 23), (48, 1)]); beam.mask = cone
        truck.addSublayer(beam)
        let heap = group(19, 3, in: truck)
        fill(path { p in p.move(to: .zero); p.addCurve(to: P(x: 9, y: -11), control1: P(x: 0, y: -7), control2: P(x: 4, y: -12)); p.addCurve(to: P(x: 22, y: 0), control1: P(x: 15, y: -10), control2: P(x: 17, y: -2)); p.closeSubpath() }, 0xFFFFFF, heap)
        move(heap, "transform.scale", [0.35, 1, 1.2], at: begin, for: time, .linear)
        for i in 0..<9 {
            let r = CGFloat.random(in: 1.8...3.6), puff = fill(oval(0, 0, r, r), 0xFFFFFF, truck, alpha: 0.95), far = CGFloat.random(in: 34...52), high = CGFloat.random(in: -27 ... -15)
            let t = begin + Double(i) * 0.07
            puff.position = P(x: 24, y: -6)
            move(puff, "position", [at(24, -6), at((24 + far) / 2, high), at(far, 2)], at: t, for: 0.63, .linear, repeats: 7)
        }
        fill(box(-18, -8, 32, 4, 1.5), 0x33363D, body)
        fill(path { p in p.addLines(between: [P(x: -19, y: -18), P(x: -3, y: -18), P(x: -3, y: -7), P(x: -16, y: -7)]); p.closeSubpath() }, 0xF0B22E, body)
        for x in [-14.0, -10, -6] { line([P(x: x, y: -16), P(x: x + 0.5, y: -9)], 0xC98C1C, 1, body) }
        fill(path { p in p.move(to: P(x: -2, y: -7)); p.addLine(to: P(x: -2, y: -20)); p.addQuadCurve(to: P(x: 0, y: -22), control: P(x: -2, y: -22)); p.addLine(to: P(x: 7, y: -22)); p.addLine(to: P(x: 10, y: -14)); p.addLine(to: P(x: 14, y: -13)); p.addLine(to: P(x: 14, y: -7)); p.closeSubpath() }, 0xF27B2A, body)
        fill(poly([(0.6, -19.8), (5.8, -19.8), (8, -14), (0.6, -14)]), 0xCDEBFA, body)
        fill(oval(13.2, -10, 2.2, 2.4), 0xFFF1B8, body, glow: 3)
        let lamp = fill(oval(2.4, -23.2, 4.4, 2.8), 0xFFB52E, body, glow: 4)
        move(lamp, "opacity", [1, 0.2, 1], at: begin, for: 0.5, repeats: 9)
        for x in [-11.0, 7] {
            let wheel = group(x, -3.6, in: truck)
            fill(oval(0, 0, 8.4, 8.4), 0x1D1F24, wheel); fill(oval(0, 0, 3.8, 3.8), 0xAEB6C2, wheel); line([P(x: 0, y: -1.5), P(x: 0, y: 1.5)], 0x5A616C, 0.9, wheel)
            move(wheel, "transform.rotation.z", [0, 2 * Double.pi], at: begin, for: 0.34, .linear, repeats: 14)
        }
        line([P(x: 13, y: -5.5), P(x: 18, y: -5)], 0x5A616C, 2, truck)
        stroke(path { p in p.move(to: P(x: 21, y: -13)); p.addQuadCurve(to: P(x: 20.5, y: 1.4), control: P(x: 14.5, y: -5)) }, 0xD6DEE8, 2.8, truck)
    }

    private func santa() {
        stars(12)
        flakes(16, over: 9)
        let time = 6.4, begin = 1.2, away: CGFloat = 90
        let convoy = group()
        // Swoops under the camera and climbs out on the other side.
        let route = [at(-away, 12), at(w * 0.16, 19), at(w * 0.5, 34), at(w * 0.8, 20), at(w + 60, 2)]
        let times = [0, 0.26, 0.5, 0.74, 1]
        convoy.position = P(x: -away, y: 12)
        let a = CAKeyframeAnimation(keyPath: "position")
        a.values = route; a.keyTimes = times.map { NSNumber(value: $0) }; a.calculationMode = .cubic
        a.duration = time; a.beginTime = start + begin; a.fillMode = .both; a.isRemovedOnCompletion = false
        convoy.add(a, forKey: "route")
        move(convoy, "transform.rotation.z", [0.06, 0.16, 0, -0.18, -0.26], at: begin, for: time, times: times)

        line([P(x: 9, y: -3), P(x: 24, y: -3.4), P(x: 44, y: -3.4)], 0xC9A24A, 0.8, convoy)
        for (i, x) in [27.0, 46].enumerated() {
            let d = group(x, 0, in: convoy)
            move(d, "position.y", [0, -1.8, 0], at: begin, for: 0.5, repeats: 13)
            for (k, lx) in [-4.4, -3, 3.4, 4.8].enumerated() {
                let leg = group(lx, 2, in: d)
                line([.zero, P(x: k < 2 ? -1 : 1, y: 6)], k % 2 == 0 ? 0x6E4630 : 0x8A5A3C, 1.5, leg)
                move(leg, "transform.rotation.z", k < 2 ? [0.7, -0.5, 0.7] : [-0.7, 0.5, -0.7], at: begin, for: 0.5, repeats: 13)
            }
            fill(oval(0, 0, 14, 6.8), 0x9A6643, d)
            fill(oval(-7, -2, 3, 2.2), 0xF1E3D0, d)
            line([P(x: 5, y: -1), P(x: 8.4, y: -6.6)], 0x9A6643, 3.4, d)
            fill(oval(10, -7.6, 6.4, 4), 0x9A6643, d)
            for s in [-1.0, 1] { line([P(x: 8, y: -9.4), P(x: 7 + s, y: -13.4), P(x: 7 + s * 2.6, y: -15)], 0xD8B88F, 0.9, d); line([P(x: 7 + s * 0.8, y: -12), P(x: 7 + s * 2.8, y: -12.4)], 0xD8B88F, 0.8, d) }
            fill(oval(9.4, -8.4, 1, 1), 0x20140E, d)
            fill(oval(13, -7.4, i == 1 ? 2.4 : 1.6, i == 1 ? 2.4 : 1.6), i == 1 ? 0xFF3B30 : 0x2C1B13, d, glow: i == 1 ? 4 : 0)
        }
        let sleigh = group(in: convoy)
        move(sleigh, "transform.rotation.z", [0, -0.05, 0, 0.04, 0], at: begin, for: 1, repeats: 6)
        stroke(path { p in p.move(to: P(x: -12, y: 7)); p.addLine(to: P(x: 9, y: 7)); p.addQuadCurve(to: P(x: 14, y: 1.6), control: P(x: 14.4, y: 7)) }, 0xE6BE5C, 1.5, sleigh)
        line([P(x: -7, y: 4), P(x: -7, y: 7)], 0xE6BE5C, 1.2, sleigh); line([P(x: 5, y: 4), P(x: 5, y: 7)], 0xE6BE5C, 1.2, sleigh)
        fill(oval(-6.4, -6.6, 11.6, 11.6), 0x9C7748, sleigh); line([P(x: -8.4, y: -12), P(x: -4.6, y: -12)], 0xE6BE5C, 1.2, sleigh)
        fill(oval(3.4, -5, 9, 10), 0xD53A33, sleigh)
        fill(oval(4, -11, 6, 6), 0xF4CDAA, sleigh)
        fill(oval(4.6, -8.6, 6.8, 5.4), 0xFFFFFF, sleigh)
        fill(oval(6, -11.4, 0.9, 1.1), 0x2A1A12, sleigh); fill(oval(7.4, -10.4, 1.5, 1.3), 0xEFA58B, sleigh)
        fill(poly([(0.6, -12.6), (7.4, -12.6), (4.4, -17.4), (-1.4, -17.8)]), 0xD53A33, sleigh)
        fill(box(0, -13.6, 8, 2.4, 1.2), 0xFFFFFF, sleigh); fill(oval(-1.6, -17.6, 3, 3), 0xFFFFFF, sleigh)
        let arm = group(5.6, -6.6, in: sleigh)
        line([.zero, P(x: 4.4, y: -4.4)], 0xD53A33, 2.8, arm); fill(oval(5, -5, 2.8, 2.8), 0xFFFFFF, arm)
        move(arm, "transform.rotation.z", [0, -0.6, 0], at: begin, for: 0.7, repeats: 9)
        fill(path { p in
            p.move(to: P(x: -14, y: -6)); p.addQuadCurve(to: P(x: -9, y: 4.6), control: P(x: -13.6, y: 4.6)); p.addLine(to: P(x: 7, y: 4.6))
            p.addQuadCurve(to: P(x: 12.6, y: -5), control: P(x: 13, y: 4)); p.addQuadCurve(to: P(x: 6, y: -1.6), control: P(x: 9.6, y: -1.4)); p.addLine(to: P(x: -7, y: -1.6)); p.addQuadCurve(to: P(x: -14, y: -6), control: P(x: -11.6, y: -2)); p.closeSubpath()
        }, 0xB3261E, sleigh)
        line([P(x: -8.6, y: 1.8), P(x: 8, y: 1.8)], 0xE6BE5C, 1.1, sleigh)

        // Glitter where they have been, and one present let go on the way out.
        for i in 0..<22 {
            let k = CGFloat(i) / 21, x = -10 + k * (w + 10), y = 14 + 19 * sin(k * .pi) + .random(in: -4...5)
            let s = fill(Shapes.star(.zero, .random(in: 1...2)), i % 3 == 0 ? 0xFFFFFF : 0xFFDF8A, stage, glow: 1.5)
            s.position = P(x: x, y: y); s.opacity = 0
            move(s, "opacity", [0, 1, 0.4, 0], at: begin + 0.95 + Double(k) * 4.6, for: 1.5)
        }
        let gx = w - 42, gift = group(gx, -20)
        fill(box(-6, -11, 12, 11, 1.5), 0x2F9E5B, gift); fill(box(-1.3, -11, 2.6, 11), 0xF7F1E3, gift)
        fill(oval(-2.6, -12.6, 5, 3.2), 0xF7F1E3, gift); fill(oval(2.6, -12.6, 5, 3.2), 0xF7F1E3, gift)
        move(gift, "position.y", [-20, floor, floor - 8, floor, floor - 2.5, floor], at: 7.2, for: 1.5, times: [0, 0.45, 0.62, 0.8, 0.9, 1], .into)
        move(gift, "transform.rotation.z", [-0.5, 0.1, -0.06, 0], at: 7.2, for: 1.5)
        move(gift, "transform.scale", [1, 1.12, 1, 1.12, 1], at: 9.6, for: 0.9)
    }

    // MARK: New Year

    private func text(_ s: String, _ size: CGFloat, _ x: CGFloat, _ hex: UInt32, in l: CALayer) -> CATextLayer {
        let t = CATextLayer(), base = NSFont.systemFont(ofSize: size, weight: .bold)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        t.string = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: NSColor(cgColor: c(hex))!])
        t.alignmentMode = .center; t.contentsScale = 2
        t.bounds = CGRect(x: 0, y: 0, width: 96, height: size * 1.25); t.position = P(x: x, y: 18)
        l.addSublayer(t)
        return t
    }

    private func newYear(_ variant: Int) {
        let now = Calendar.current.dateComponents([.year, .month, .day], from: .now), isDecember = now.month == 12
        // The year that is starting. Previews on other days in December show both scenes in turn.
        let year = now.year! + (isDecember ? 1 : 0), isEve = isDecember && (now.day == 31 || variant % 2 == 0)
        let left = Self.wing / 2, right = w - Self.wing / 2
        if isEve {
            let hours = 24 - Calendar.current.component(.hour, from: .now)
            let a = text(String(year), 22, left, 0xFFFFFF, in: stage), b = text(hours > 1 ? "in \(hours)h" : "almost", 20, right, 0xFFD46B, in: stage)
            for (t, d) in [(a, 0.3), (b, 0.9)] { pop(t, at: d) }
            for i in 0..<26 {
                // Bubbles, like a glass that has just been poured.
                let x = i % 2 == 0 ? CGFloat.random(in: 14...Self.wing) : .random(in: w - Self.wing...w - 14), r = CGFloat.random(in: 1.4...3.2)
                let s = stroke(oval(0, 0, r, r), 0xFFD46B, 0.8, stage); s.position = P(x: x, y: h + 4)
                move(s, "position", [at(x, h + 4), at(x + .random(in: -4...4), -5)], at: .random(in: 0.5...9), for: .random(in: 2.2...3.6), .linear)
            }
            return
        }
        let a = text(String(year / 100), 26, left, 0xFFFFFF, in: stage)
        pop(a, at: 0.2)
        // The last digits roll over like a departure board.
        let old = text(String(format: "%02d", (year - 1) % 100), 26, right, 0xFFFFFF, in: stage), new = text(String(format: "%02d", year % 100), 26, right, 0xFFD46B, in: stage)
        pop(old, at: 0.4)
        move(old, "position.y", [18, 20, -26], at: 2.6, for: 0.45, times: [0, 0.3, 1], .into)
        move(new, "position.y", [64, 14, 19.5, 18], at: 2.85, for: 0.6, times: [0, 0.55, 0.8, 1], .out)
        let colors: [UInt32] = [0xFFD46B, 0xFFFFFF, 0x7CC7FF, 0xFF8A7A, 0xB8A5FF]
        for i in 0..<80 {
            // Two poppers, one behind each side of the camera.
            let isLeft = i % 2 == 0, x0 = isLeft ? Self.wing + 4 : w - Self.wing - 4, side: CGFloat = isLeft ? -1 : 1
            let x1 = x0 + side * .random(in: 4...Self.wing - 4), top = CGFloat.random(in: 1...20)
            let s = fill(i % 5 == 0 ? oval(0, 0, 2.4, 2.4) : box(-1, -1.7, 2, 3.4, 0.5), colors[i % 5], stage)
            s.position = P(x: x0, y: h + 6)
            let t = 3.05 + Double.random(in: 0...0.25) + (i % 4 == 0 ? 3 : 0), d = Double.random(in: 2.6...4.4)
            move(s, "position", [at(x0, h + 6), at(x1, top), at(x1 + .random(in: -6...6), h + 6)], at: t, for: d, times: [0, 0.14, 1], .out)
            move(s, "transform.rotation.z", [0, Double.random(in: -9...9)], at: t, for: d, .linear)
        }
        move(new, "transform.scale", [1, 1.1, 1], at: 3.6, for: 1.2, repeats: 3)
    }

    // MARK: Easter

    private func eggPath(_ s: CGFloat = 1) -> CGPath {
        path { p in
            p.move(to: P(x: 0, y: -12 * s)); p.addCurve(to: P(x: 0, y: 0), control1: P(x: 4.6 * s, y: -12 * s), control2: P(x: 7.4 * s, y: 0))
            p.addCurve(to: P(x: 0, y: -12 * s), control1: P(x: -7.4 * s, y: 0), control2: P(x: -4.6 * s, y: -12 * s))
        }
    }

    private func bunny(_ colors: [UInt32], band: UInt32) {
        // Grass along the floor.
        for i in 0..<Int(w / 5) {
            let x = CGFloat(i) * 5 + .random(in: -2...2), t = .random(in: 3...6.5) as CGFloat
            line([P(x: x, y: h), P(x: x + .random(in: -1.6...1.6), y: h - t)], i % 3 == 0 ? 0x4E9F5B : 0x3B8449, 1.3, stage)
        }
        let hop = 0.52, begin = 0.6, count = 13, from: CGFloat = -24, stride = (w + 60) / CGFloat(count)
        func when(_ x: CGFloat) -> Double { begin + Double((x - from) / stride) * hop }

        let spots = [30, 74, w - 78, w - 34]
        var last: CALayer?
        for (i, x) in spots.enumerated() {
            let egg = group(x, floor + 1)
            let isLast = i == spots.count - 1
            if isLast { last = egg } else { drawEgg(egg, colors[i], band, clip: nil) }
            pop(egg, at: when(x) + 0.25)
        }
        if let last {
            // The last one hatches.
            let shell = eggPath(), zig = path { p in
                p.move(to: P(x: -10, y: 4)); p.addLine(to: P(x: -10, y: -6))
                for i in 0...6 { p.addLine(to: P(x: -6 + CGFloat(i) * 2, y: i % 2 == 0 ? -5 : -7.6)) }
                p.addLine(to: P(x: 10, y: -6)); p.addLine(to: P(x: 10, y: 4)); p.closeSubpath()
            }
            let chick = group(0, 1.5, in: last)
            fill(oval(0, -4.6, 8.6, 9), 0xFFD84F, chick); fill(oval(-1.7, -6, 1.3, 1.5), 0x2A1D10, chick); fill(oval(1.9, -6, 1.3, 1.5), 0x2A1D10, chick)
            fill(poly([(-1.1, -4.6), (1.3, -4.6), (0.1, -3)]), 0xF08A2E, chick)
            line([P(x: 0, y: -9), P(x: -1, y: -11)], 0xFFD84F, 1.1, chick); line([P(x: 0, y: -9), P(x: 1.2, y: -10.8)], 0xFFD84F, 1.1, chick)
            move(chick, "position.y", [1.5, -7.5, -5.4, -6.2], at: 10.1, for: 0.7, times: [0, 0.5, 0.78, 1], .out)
            move(chick, "transform.rotation.z", [0, 0.16, -0.16, 0.12, 0], at: 11, for: 1.6)
            let bottom = group(in: last), top = group(in: last)
            drawEgg(bottom, colors[3], band, clip: shell.intersection(zig)); drawEgg(top, colors[3], band, clip: shell.subtracting(zig))
            move(last, "transform.rotation.z", [0, 0.2, -0.2, 0.16, -0.16, 0], at: 8.6, for: 0.7, repeats: 2)
            move(top, "position", [at(0, 0), at(6, -12), at(15, 5)], at: 10.05, for: 0.7, .linear)
            move(top, "transform.rotation.z", [0, 2.4], at: 10.05, for: 0.7, .out)
        }

        let b = group(from, floor)
        var pts: [NSValue] = [at(from, floor)], times = [0.0]
        for i in 0..<count {
            let x = from + CGFloat(i) * stride, t = Double(i)
            pts += [at(x + stride * 0.12, floor), at(x + stride * 0.56, floor - 9), at(x + stride, floor)]
            times += [(t + 0.3) / Double(count), (t + 0.65) / Double(count), (t + 1) / Double(count)]
        }
        let a = CAKeyframeAnimation(keyPath: "position")
        a.values = pts; a.keyTimes = times.map { NSNumber(value: $0) }
        a.timingFunctions = (0..<count).flatMap { _ in [CAMediaTimingFunction(name: .linear), CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn)] }
        a.duration = hop * Double(count); a.beginTime = start + begin; a.fillMode = .both; a.isRemovedOnCompletion = false
        b.add(a, forKey: "hop")
        let body = group(in: b)
        move(body, "transform.scale.y", [0.88, 1.1, 1, 0.88], at: begin, for: hop, times: [0.1, 0.5, 0.8, 1].enumerated().map { $0 == 0 ? 0 : $1 }, repeats: Float(count))
        move(body, "transform.rotation.z", [0, -0.2, 0.16, 0], at: begin, for: hop, repeats: Float(count))
        let fur: UInt32 = 0xF6EFE7, dim: UInt32 = 0xDDD0C4
        for (x, far) in [(4.4, true), (6.6, false)] {
            let ear = group(x, -20, in: body)
            fill(oval(0, -6, 4.2, 13), far ? dim : fur, ear); if !far { fill(oval(0.2, -5.6, 1.9, 9), 0xF2A9A6, ear) }
            move(ear, "transform.rotation.z", [-0.15, -0.65, -0.3, -0.15], at: begin, for: hop, repeats: Float(count))
        }
        fill(oval(-10.4, -8.6, 6, 6), 0xFFFFFF, body)
        fill(oval(-1.4, -8.6, 18, 13.6), fur, body); fill(oval(-4, -6.4, 11, 9.6), dim, body, alpha: 0.55)
        fill(box(-9, -3, 11, 3.6, 1.8), fur, body); fill(box(4.4, -6.4, 3.6, 6.8, 1.8), fur, body)
        fill(oval(7.6, -16, 11.6, 10.2), fur, body)
        fill(oval(9.6, -16.8, 1.9, 2.4), 0x2B1C16, body); fill(oval(10, -17.4, 0.7, 0.7), 0xFFFFFF, body)
        fill(oval(13.2, -15.4, 1.9, 1.5), 0xE98B88, body); fill(oval(8.6, -13.6, 2.6, 1.6), 0xF7C3BE, body)
    }

    private func drawEgg(_ l: CALayer, _ color: UInt32, _ band: UInt32, clip: CGPath?) {
        let g = CALayer(); l.addSublayer(g)
        let m = CAShapeLayer(); m.path = clip ?? eggPath(); g.mask = m
        fill(box(-10, -14, 20, 18), color, g)
        stroke(path { p in p.move(to: P(x: -7, y: -5)); for i in 0..<7 { p.addLine(to: P(x: -7 + CGFloat(i + 1) * 2, y: i % 2 == 0 ? -7.4 : -5)) } }, band, 1.2, g)
        for x in [-2.6, 0, 2.6] { fill(oval(x, -2.6, 1.3, 1.3), band, g) }
        fill(oval(-1.8, -9, 1.6, 2.6), 0xFFFFFF, g, alpha: 0.5)
    }

    // MARK: Halloween

    private func ghost() {
        let px = w - 34
        let pumpkin = group(px, floor)
        func gourd(_ l: CALayer, _ side: UInt32, _ middle: UInt32) {
            for (x, c) in [(-5.6, side), (5.6, side), (-2.8, middle), (2.8, middle), (0, middle)] as [(CGFloat, UInt32)] { fill(oval(x, -7, 9, 13.6), c, l) }
        }
        fill(path { p in p.move(to: P(x: -1, y: -13)); p.addQuadCurve(to: P(x: 2.6, y: -18), control: P(x: -0.6, y: -17)); p.addLine(to: P(x: 3.6, y: -16.6)); p.addQuadCurve(to: P(x: 1.6, y: -13), control: P(x: 1.6, y: -15.6)); p.closeSubpath() }, 0x5E8C3C, pumpkin)
        gourd(pumpkin, 0x8A430F, 0x9E4E12)
        let lit = group(in: pumpkin); gourd(lit, 0xE06D12, 0xF7871F)
        lit.shadowColor = c(0xFF9A2E); lit.shadowRadius = 9; lit.shadowOpacity = 0.9; lit.shadowOffset = .zero
        move(lit, "opacity", [0, 1, 0.55, 1], at: 6.1, for: 0.6)
        move(lit, "opacity", [1, 0.86, 1, 0.92, 1], at: 7, for: 1.4, repeats: 4)
        func face(_ l: CALayer, _ hex: UInt32) {
            for s in [-1.0, 1] { fill(poly([(s * 1.6, -7.6), (s * 5.4, -7.6), (s * 3.4, -11)]), hex, l) }
            fill(poly([(-5.8, -5.6), (-3.4, -4.8), (-2.2, -6), (-0.6, -4.6), (1, -5.8), (2.6, -4.6), (3.8, -5.4), (5.8, -5.6), (3, -2), (-3, -2)]), hex, l)
        }
        face(pumpkin, 0x3A1903); face(lit, 0xFFE58A)
        pop(pumpkin, at: 0.2)
        move(pumpkin, "transform.scale", [1, 1.14, 0.96, 1], at: 6.1, for: 0.5)

        let g = group(-30, 24)
        let a = CAKeyframeAnimation(keyPath: "position"), stop = w - 74
        // Floats in, waits by the pumpkin, then hurries back the way it came.
        a.values = [at(-30, 26), at(46, 20), at(w * 0.36, 30), at(w * 0.6, 32), at(stop, 22), at(stop, 20), at(stop - 6, 19), at(w * 0.5, 34), at(-60, 14)]
        a.keyTimes = [0, 0.16, 0.28, 0.38, 0.46, 0.52, 0.6, 0.76, 1]; a.calculationMode = .cubic
        a.duration = 11.4; a.beginTime = start + 0.4; a.fillMode = .both; a.isRemovedOnCompletion = false
        g.add(a, forKey: "float")
        let body = group(in: g)
        move(body, "position.y", [0, -2, 0], at: 0.4, for: 1.3, repeats: 9)
        move(body, "transform.scale", [1, 1.32, 1.24, 1], at: 5.8, for: 0.9)
        move(body, "transform.rotation.z", [0.12, 0.12, 0, -0.2, -0.2], at: 0.4, for: 11.4, times: [0, 0.4, 0.5, 0.66, 1])
        func sheet(_ k: CGFloat) -> CGPath {
            path { p in
                p.move(to: P(x: -8.6, y: 8)); p.addLine(to: P(x: -8.6, y: -3)); p.addCurve(to: P(x: 8.6, y: -3), control1: P(x: -8.6, y: -14.6), control2: P(x: 8.6, y: -14.6)); p.addLine(to: P(x: 8.6, y: 8))
                let s: CGFloat = 17.2 / 6
                for i in 0..<6 { let x = 8.6 - CGFloat(i) * s; p.addQuadCurve(to: P(x: x - s, y: 8), control: P(x: x - s / 2, y: 8 + (i % 2 == 0 ? k : -k))) }
                p.closeSubpath()
            }
        }
        let cloth = fill(sheet(5), 0xF1F0FA, body, glow: 5); cloth.shadowOpacity = 0.35
        move(cloth, "path", [sheet(5), sheet(-5), sheet(5)], at: 0, for: 0.9, repeats: 14)
        fill(oval(-10, -0.6, 5, 3.6), 0xF1F0FA, body); fill(oval(10, -0.6, 5, 3.6), 0xF1F0FA, body)
        for x in [-2.8, 3.4] { fill(oval(x, -4, 2.8, 4), 0x2B2740, body); fill(oval(x + 0.5, -5, 0.9, 0.9), 0xFFFFFF, body) }
        let mouth = group(0.4, 1, in: body); fill(oval(0, 0, 2.6, 2.6), 0x2B2740, mouth)
        move(mouth, "transform.scale", [0.7, 1.8, 1.6, 0.8], at: 5.8, for: 0.9)

        for i in 0..<3 {
            let bat = group(-20, 10), s = CGFloat([1.35, 1, 1.15][i]); bat.zPosition = -1
            bat.transform = CATransform3DMakeScale(s, s, 1)
            for d in [-1.0, 1] {
                let wing = group(in: bat)
                fill(path { p in p.move(to: P(x: 0, y: -1.4)); p.addQuadCurve(to: P(x: d * 9, y: -3), control: P(x: d * 5, y: -6)); p.addQuadCurve(to: P(x: d * 6, y: 0.6), control: P(x: d * 6.6, y: -1.6)); p.addQuadCurve(to: P(x: 0, y: 2), control: P(x: d * 3, y: -0.4)); p.closeSubpath() }, 0x9A86D6, wing)
                move(wing, "transform.scale.y", [1.3, 0.35, 1.3], at: 0, for: 0.34, repeats: 36)
            }
            fill(oval(0, 0, 3.4, 4.6), 0x8672C2, bat)
            let y = CGFloat([9, 15, 7][i])
            move(bat, "position", [at(w + 20, y), at(w * 0.75, y + 6), at(w * 0.5, y + 28), at(w * 0.2, y + 3), at(-24, y - 2)], at: 7.6 + Double(i) * 0.45, for: 3.4, .linear)
        }
    }

    // MARK: Valentine's Day

    private func arrow() {
        let hx = w - 46, hy: CGFloat = 21, hit = 3.0
        let heart = group(hx, hy)
        fill(Shapes.heart(CGRect(x: -12.5, y: -11.5, width: 25, height: 23)), 0xF0435E, heart, glow: 5)
        fill(oval(-5.6, -5.6, 5, 3.6), 0xFF9DAE, heart, alpha: 0.8)
        pop(heart, at: 0.2)
        move(heart, "transform.scale", [1, 1.1, 1, 1.06, 1], at: 0.9, for: 1, repeats: 2)
        // The bow draws on the left and lets go.
        let bow = group(30, hy)
        stroke(path { p in p.move(to: P(x: -3, y: -13)); p.addQuadCurve(to: P(x: -3, y: 13), control: P(x: 13, y: 0)) }, 0xD9A45B, 2.4, bow)
        func string(_ x: CGFloat) -> CGPath { path { p in p.move(to: P(x: -3, y: -13)); p.addLine(to: P(x: x, y: 0)); p.addLine(to: P(x: -3, y: 13)) } }
        let s = stroke(string(-3), 0xF5E9D8, 0.9, bow)
        move(s, "path", [string(-3), string(-13), string(-13), string(0), string(-3)], at: 1.2, for: 1.6, times: [0, 0.5, 0.86, 0.9, 1])
        pop(bow, at: 0.4)
        move(bow, "opacity", [1, 0], at: 4, for: 0.6)
        let shaft = group(30, hy)
        line([P(x: -9, y: 0), P(x: 15, y: 0)], 0xF5E9D8, 1.5, shaft)
        fill(Shapes.heart(CGRect(x: -4, y: -4, width: 8, height: 7.6)), 0xFF7E93, group(in: shaft))
        shaft.sublayers?.last?.position = P(x: 17, y: 0); shaft.sublayers?.last?.transform = CATransform3DMakeRotation(-.pi / 2, 0, 0, 1)
        for d in [-1.0, 1] { for x in [-9.0, -6.4] { line([P(x: x, y: 0), P(x: x - 3, y: d * 3)], 0xFF9DAE, 1.3, shaft) } }
        move(shaft, "opacity", [0, 1], at: 0.4, for: 0.4)
        move(shaft, "position", [at(30, hy), at(20, hy), at(20, hy), at(w / 2, hy + 14), at(hx - 6, hy)], at: 1.2, for: 1.8, times: [0, 0.44, 0.78, 0.89, 1], .linear)
        move(shaft, "transform.rotation.z", [0, 0, 0.18, -0.18, 0], at: 1.2, for: 1.8, times: [0, 0.78, 0.84, 0.95, 1], .linear)
        move(heart, "position.x", [hx, hx + 9, hx - 4, hx + 2, hx], at: hit, for: 0.7, .out)
        move(shaft, "position.x", [hx - 6, hx + 3, hx - 10, hx - 4, hx - 6], at: hit, for: 0.7, .out)
        move(heart, "transform.scale", [1, 1.16, 1, 1.1, 1], at: 4.2, for: 1.1, repeats: 7)
        for i in 0..<16 {
            let k = CGFloat.random(in: 4...8), x = i % 3 == 0 ? CGFloat.random(in: 14...Self.wing - 10) : hx + .random(in: -34...30), t = 3.2 + Double(i) * 0.42
            let m = fill(Shapes.heart(CGRect(x: -k / 2, y: -k / 2, width: k, height: k * 0.93)), [0xF0435E, 0xFF9DAE, 0xFFC9D2][i % 3], stage)
            m.position = P(x: x, y: h + 8); m.zPosition = -1
            move(m, "position", [at(x, h + 8), at(x + 5, h * 0.55), at(x - 4, h * 0.2), at(x + 2, -8)], at: t, for: 3, .linear)
        }
    }

    // MARK: Ramadan and Eid

    private func city(celebrates: Bool) {
        stars(18, from: 0.2)
        // The crescent comes up behind the roofs.
        let moon = group(w - 30, h + 10)
        fill(Shapes.crescent(.zero, 8.6), 0xFFE3A1, moon, glow: 6)
        moon.transform = CATransform3DMakeRotation(-0.35, 0, 0, 1)
        move(moon, "position.y", [h + 10, 13], at: 0.8, for: 4.2, .out)
        move(moon, "position.x", [w - 18, w - 30], at: 0.8, for: 4.2, .out)

        func dome(_ p: CGMutablePath, _ x: CGFloat, _ base: CGFloat, _ r: CGFloat) {
            // Slightly onion-shaped, with a point.
            p.move(to: P(x: x - r, y: base)); p.addCurve(to: P(x: x, y: base - r * 1.55), control1: P(x: x - r * 1.25, y: base - r * 0.9), control2: P(x: x - r * 0.25, y: base - r * 1.05))
            p.addCurve(to: P(x: x + r, y: base), control1: P(x: x + r * 0.25, y: base - r * 1.05), control2: P(x: x + r * 1.25, y: base - r * 0.9)); p.closeSubpath()
            p.addRect(CGRect(x: x - 0.5, y: base - r * 1.55 - 3, width: 1, height: 4))
        }
        func minaret(_ p: CGMutablePath, _ x: CGFloat, _ top: CGFloat) {
            p.addRect(CGRect(x: x - 1.8, y: top, width: 3.6, height: h - top + 2)); p.addRect(CGRect(x: x - 3, y: top + 5, width: 6, height: 1.6))
            p.addLines(between: [P(x: x - 2.4, y: top + 0.4), P(x: x, y: top - 6.4), P(x: x + 2.4, y: top + 0.4)]); p.closeSubpath()
        }
        var windows: [(CGFloat, CGFloat)] = []
        for (hex, isBack) in [(UInt32(0x242B52), true), (UInt32(0x3C4684), false)] {
            let p = CGMutablePath()
            var x: CGFloat = isBack ? -4 : -10, i = isBack ? 2 : 0
            let tall: [CGFloat] = [11, 15, 9, 13, 10, 16, 12]
            while x < w {
                let bw: CGFloat = [15, 12, 18, 13][i % 4], under = x > Self.wing - 14 && x < w - Self.wing
                let top = h - (under ? 7 + (tall[i % 7] - 9) * 0.65 : tall[i % 7] + (isBack ? 7 : 0))
                p.addRect(CGRect(x: x, y: top, width: bw - (isBack ? 0 : 1.5), height: h - top + 2))
                if !isBack { for k in 0..<2 where (i + k) % 3 != 0 { windows.append((x + 3.4 + CGFloat(k) * 5, top + 3.4 + CGFloat((i + k) % 2) * 3)) } }
                x += bw; i += 1
            }
            if !isBack { dome(p, 44, h - 14, 9.5); p.addRect(CGRect(x: 33, y: h - 14.5, width: 22, height: 16)); minaret(p, 27, 12); minaret(p, 62, 16); dome(p, w - 72, h - 12, 7); p.addRect(CGRect(x: w - 81, y: h - 12.5, width: 18, height: 14)); minaret(p, w - 88, 13) }
            let s = fill(p, hex, stage)
            move(s, "transform.translation.y", [30, 0], at: isBack ? 0 : 0.1, for: 0.8, .out)
        }
        windows += [(41, h - 9.5), (45.6, h - 9.5), (27, 21), (62, 25), (w - 74, h - 8), (w - 70, h - 8), (w - 88, 22)]
        for (i, v) in windows.shuffled().enumerated() {
            let l = fill(box(v.0 - 0.9, v.1 - 1.2, 1.8, 2.6, 0.9), 0xFFCF73, stage, glow: 2)
            move(l, "opacity", [0, 1, 0.75, 1], at: 1.4 + Double(i) * (celebrates ? 0.04 : 0.11), for: 0.7)
        }
        guard celebrates else { return }
        let colors: [UInt32] = [0xFFD46B, 0x7CC7FF, 0xFF8A7A, 0xB8A5FF, 0x8FE0B0]
        for i in 0..<9 {
            let x = i % 2 == 0 ? CGFloat.random(in: 18...86) : w - .random(in: 44...90), y = CGFloat.random(in: 9...16), t = 3.4 + Double(i) * 0.95, hex = colors[i % 5]
            let rocket = fill(oval(0, 0, 1.6, 3), hex, stage); rocket.position = P(x: x, y: h); rocket.zPosition = -1
            move(rocket, "position.y", [h - 8, y], at: t - 0.5, for: 0.5, .out)
            move(rocket, "opacity", [0, 1, 1, 0], at: t - 0.5, for: 0.55, times: [0, 0.1, 0.9, 1])
            for k in 0..<12 {
                let a = CGFloat(k) * .pi / 6, r: CGFloat = k % 2 == 0 ? 11 : 7.5
                let ray = line([P(x: x + cos(a) * 1.5, y: y + sin(a) * 1.5), P(x: x + cos(a) * r, y: y + sin(a) * r)], hex, 1.2, stage)
                move(ray, "strokeEnd", [0, 1, 1], at: t, for: 1.1, times: [0, 0.4, 1], .out); move(ray, "strokeStart", [0, 0.2, 1], at: t, for: 1.1, times: [0, 0.4, 1], .out)
                move(ray, "opacity", [0, 1, 1, 0], at: t, for: 1.1, times: [0, 0.05, 0.5, 1])
            }
        }
    }

    private func sheep() {
        stars(12, from: 0.2)
        let moon = group(w - 26, 12); fill(Shapes.crescent(.zero, 7), 0xFFE3A1, moon, glow: 5); moon.transform = CATransform3DMakeRotation(-0.35, 0, 0, 1)
        move(moon, "opacity", [0, 1], at: 0.2, for: 1)
        for i in 0..<Int(w / 5) {
            let x = CGFloat(i) * 5 + .random(in: -2...2)
            line([P(x: x, y: h), P(x: x + .random(in: -1.6...1.6), y: h - .random(in: 2.5...5))], i % 3 == 0 ? 0x4E9F5B : 0x3B8449, 1.3, stage)
        }
        for (i, size) in [1.0, 0.94, 0.62].enumerated() {
            let begin = 0.5 + Double(i) * 1.35, time = 9.0, steps = Float(time / 0.6)
            let s = group(-30, floor)
            move(s, "position.x", [-30, w + 34], at: begin, for: time, .linear)
            let a = group(in: s); a.transform = CATransform3DMakeScale(size, size, 1)
            let b = group(in: a)
            move(b, "position.y", [0, -1.4, 0], at: begin, for: 0.3, repeats: steps * 2)
            for (k, x) in [-6.4, -3.4, 4, 7].enumerated() {
                let leg = group(x, -8, in: a)
                fill(box(-1.2, 0, 2.4, 8.4, 1.2), k % 2 == 0 ? 0x3A322C : 0x51463D, leg)
                move(leg, "transform.rotation.z", k % 3 == 0 ? [0.4, -0.4, 0.4] : [-0.4, 0.4, -0.4], at: begin, for: 0.6, repeats: steps)
            }
            let wool: UInt32 = 0xF7F1E8, shade: UInt32 = 0xE2D7C9
            fill(oval(-12.4, -13, 4.6, 4.6), wool, b)
            for (x, y, r) in [(-8.0, -11.0, 9.0), (-3, -9.6, 9), (3, -9.6, 9), (7.4, -11.4, 8.4)] { fill(oval(x, y, r, r), shade, b) }
            for (x, y, r) in [(-8.4, -14.6, 9.4), (-3.4, -17, 10), (2.6, -17, 10), (7.4, -15, 9), (-1, -13, 15)] { fill(oval(x, y, r, r), wool, b) }
            let head = group(11, -17, in: b)
            move(head, "transform.rotation.z", [0, 0.12, 0], at: begin, for: 1.2, repeats: steps / 2)
            fill(oval(2.4, 0.8, 9, 7.6), 0x4B4038, head); fill(oval(-1.6, 0.4, 5, 2.6), 0x3A322C, head)
            fill(oval(0.4, -3.4, 7.4, 5), wool, head)
            fill(oval(3.4, 0, 2.2, 2.4), 0xFFFFFF, head); fill(oval(3.9, 0.2, 1.1, 1.3), 0x17120F, head)
        }
    }
}
