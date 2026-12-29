// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import AppKit

enum PetKind: String, CaseIterable, Identifiable {
    case leo, putchy
    var id: String { rawValue }
    var defaultName: String { self == .leo ? "Leo" : "Putchy" }
    /// The name you gave it.
    @MainActor var name: String {
        let own = Settings.shared.petNames[rawValue]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return own.isEmpty ? defaultName : own
    }
    var isCat: Bool { self == .leo }
}

/// A pet as a set of jointed shape layers. Its origin is the middle of the floor it stands on and it is about
/// 50 units tall, facing right. All motion is Core Animation, so it runs in the window server. That still redraws
/// the screen on every frame, so what can last for hours (sitting, sleeping, waving) moves in bursts and then holds still.
@MainActor
final class PetRig {
    enum Pose { case stand, sit, lie }
    enum Eyes { case open, closed, happy }

    let kind: PetKind
    /// Placed by the scene. Turning around flips `turn`, never this.
    let root = CALayer()
    private let turn = CALayer(), hop = CALayer()
    private let head = CALayer(), nod = CALayer()
    private var ears: [CALayer] = []
    private var bodies: [Pose: CALayer] = [:]
    private var tails: [Pose: CALayer] = [:]
    private var legs: [CALayer] = []
    private let arm = CALayer()
    private var restingArm: CALayer?
    private let openEyes = CALayer(), closedEyes = CALayer(), happyEyes = CALayer(), pupils = CALayer(), tongue = CALayer()
    private(set) var pose = Pose.sit
    private let scale: CGFloat
    private var feeling = PetFeeling.content, eyesNow = Eyes.open
    private let smile = CALayer(), frown = CALayer(), brows = CALayer(), tear = CALayer(), drool = CALayer(), blush = CALayer(), halfLids = CALayer(), heavyLids = CALayer()

    init(_ kind: PetKind, scale: CGFloat) {
        self.kind = kind
        self.scale = scale
        root.sublayerTransform = CATransform3DMakeScale(scale, scale, 1)
        root.addSublayer(turn); turn.addSublayer(hop)
        kind.isCat ? buildCat() : buildDog()
        buildFeelings()
        head.addSublayer(nod)
        hop.addSublayer(head)
        // In front of the head, or the raised paw would disappear behind it.
        _ = joint(arm, at: P(x: 11, y: -14), in: hop)
        sharpen(root)
        set(.sit, animated: false)
        eyes(.open)
    }

    // MARK: Building blocks

    private typealias P = CGPoint
    private func c(_ hex: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    private func sharpen(_ l: CALayer) { l.contentsScale = 2 * max(1, scale) * 1.5; l.sublayers?.forEach(sharpen) }

    @discardableResult
    private func fill(_ path: CGPath, _ color: UInt32, in parent: CALayer, round: CGFloat = 0) -> CAShapeLayer {
        let l = CAShapeLayer()
        l.path = path; l.fillColor = c(color)
        if round > 0 { l.strokeColor = c(color); l.lineWidth = round; l.lineJoin = .round }
        parent.addSublayer(l)
        return l
    }
    @discardableResult
    private func line(_ path: CGPath, _ color: UInt32, _ width: CGFloat, in parent: CALayer) -> CAShapeLayer {
        let l = CAShapeLayer()
        l.path = path; l.fillColor = nil; l.strokeColor = c(color); l.lineWidth = width; l.lineCap = .round; l.lineJoin = .round
        parent.addSublayer(l)
        return l
    }
    private func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath { CGPath(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h), transform: nil) }
    private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: min(r, w / 2), cornerHeight: min(r, h / 2), transform: nil)
    }
    private func poly(_ pts: [P]) -> CGPath { let p = CGMutablePath(); p.addLines(between: pts); p.closeSubpath(); return p }
    private func curve(_ a: P, _ b: P, _ c1: P, _ c2: P) -> CGPath { let p = CGMutablePath(); p.move(to: a); p.addCurve(to: b, control1: c1, control2: c2); return p }
    private func arc(_ a: P, _ b: P, _ bend: P) -> CGPath { let p = CGMutablePath(); p.move(to: a); p.addQuadCurve(to: b, control: bend); return p }
    /// A soft, tufted outline for fluffy fur.
    private func fluff(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ n: Int, _ puff: CGFloat, from: CGFloat = 0) -> CGPath {
        let p = CGMutablePath()
        func at(_ i: CGFloat, _ grow: CGFloat) -> P {
            let a = from + i / CGFloat(n) * 2 * .pi
            return P(x: x + cos(a) * (w / 2 + grow), y: y + sin(a) * (h / 2 + grow))
        }
        p.move(to: at(0, 0))
        for i in 0..<n { p.addQuadCurve(to: at(CGFloat(i) + 1, 0), control: at(CGFloat(i) + 0.5, puff * (i % 2 == 0 ? 1 : 1.35))) }
        p.closeSubpath()
        return p
    }
    /// Markings that stay inside the shape they are on.
    private func marks(on base: CGPath, _ paths: [(CGPath, UInt32)], in parent: CALayer) {
        let l = CALayer(), m = CAShapeLayer()
        m.path = base; l.mask = m
        for (p, color) in paths { fill(p, color, in: l) }
        parent.addSublayer(l)
    }
    /// A part that turns around `at`.
    private func joint(_ l: CALayer = CALayer(), at: P, in parent: CALayer) -> CALayer {
        // Zero-sized layers rotate around their position, so children are drawn relative to the joint.
        l.position = at
        parent.addSublayer(l)
        return l
    }

    // MARK: Leo

    private func buildCat() {
        let white: UInt32 = 0xFBF5EC, shade: UInt32 = 0xE4D9CC, orange: UInt32 = 0xE28A41, dark: UInt32 = 0xC4662A, pink: UInt32 = 0xF0A79C

        func tail(_ path: CGPath, _ at: P, _ parent: CALayer) -> CALayer {
            let t = joint(at: at, in: parent)
            line(path, orange, 6, in: t)
            let rings = line(path, dark, 6, in: t); rings.lineDashPattern = [1.6, 5]; rings.lineCap = .butt
            return t
        }

        // Standing
        let stand = CALayer(); hop.addSublayer(stand); bodies[.stand] = stand
        tails[.stand] = tail(curve(.zero, P(x: -9, y: -17), P(x: -10, y: 1), P(x: -14, y: -10)), P(x: -16, y: -19), stand)
        for (x, far) in [(-10.0, true), (10.0, true), (-14.5, false), (6.0, false)] {
            let leg = joint(at: P(x: x + 2.8, y: -13), in: stand)
            fill(box(-2.9, -2, 5.8, 15, 2.9), far ? shade : white, in: leg)
            if !far, x > 0 { marks(on: box(-2.9, -2, 5.8, 15, 2.9), [(oval(0, 1, 9, 8), orange)], in: leg) }
            legs.append(leg)
        }
        let torso = box(-19, -26, 35, 17, 8.5)
        // Far legs go behind the torso, near ones in front.
        let t = CALayer(); stand.insertSublayer(t, above: legs[1])
        fill(torso, white, in: t)
        marks(on: torso, [(oval(-13, -23, 21, 17), orange), (oval(5, -27, 14, 10), orange), (oval(-13, -26, 12, 3), dark)], in: t)

        // Sitting
        let sit = CALayer(); hop.addSublayer(sit); bodies[.sit] = sit
        tails[.sit] = tail(curve(.zero, P(x: -13, y: -8), P(x: -7, y: 3), P(x: -15, y: 2)), P(x: -9, y: -3.4), sit)
        let p = CGMutablePath()
        p.move(to: P(x: 10, y: -24)); p.addCurve(to: P(x: 11, y: 0), control1: P(x: 14, y: -14), control2: P(x: 13, y: -4))
        p.addLine(to: P(x: -9, y: 0)); p.addCurve(to: P(x: -2, y: -25), control1: P(x: -19, y: -3), control2: P(x: -12, y: -20)); p.closeSubpath()
        fill(p, white, in: sit)
        marks(on: p, [(oval(-11, -14, 14, 20), orange), (oval(-12, -17, 8, 3), dark)], in: sit)
        fill(oval(-5.5, -5.5, 14, 11.5), white, in: sit)
        marks(on: oval(-5.5, -5.5, 14, 11.5), [(oval(-10, -8, 11, 10), orange)], in: sit)
        fill(box(2, -14, 5.4, 14, 2.7), shade, in: sit)
        let rest = CALayer(); sit.addSublayer(rest); restingArm = rest
        fill(box(6.6, -15, 5.8, 15, 2.9), white, in: rest)
        marks(on: box(6.6, -15, 5.8, 15, 2.9), [(oval(11, -11, 6, 7), orange)], in: rest)
        fill(oval(-1.5, -1.4, 9, 3.4), white, in: sit)
        // The paw he waves with.
        fill(box(-2.9, -2, 5.8, 15, 2.9), white, in: arm)
        marks(on: box(-2.9, -2, 5.8, 15, 2.9), [(oval(0, 3, 9, 7), orange)], in: arm)
        for (x, y) in [(-1.5, 9.6), (1.5, 9.6), (0, 11.3)] { fill(oval(x, y, x == 0 ? 2.4 : 1.5, x == 0 ? 1.9 : 1.5), pink, in: arm) }

        // Lying
        let lie = CALayer(); hop.addSublayer(lie); bodies[.lie] = lie
        let loaf = CGMutablePath()
        loaf.move(to: P(x: -21, y: 0)); loaf.addCurve(to: P(x: -4, y: -16), control1: P(x: -25, y: -11), control2: P(x: -14, y: -17))
        loaf.addCurve(to: P(x: 16, y: 0), control1: P(x: 8, y: -15), control2: P(x: 18, y: -9)); loaf.closeSubpath()
        fill(loaf, white, in: lie)
        marks(on: loaf, [(oval(-14, -10, 19, 17), orange), (oval(2, -16, 13, 8), orange), (oval(-13, -13.5, 10, 2.6), dark)], in: lie)
        tails[.lie] = tail(curve(.zero, P(x: 19, y: 0), P(x: 4, y: 4), P(x: 13, y: 3)), P(x: -18, y: -3.4), lie)

        // Head
        for d in [-1.0, 1.0] {
            let ear = joint(at: P(x: d * 8, y: -7), in: nod)
            fill(poly([P(x: d * -5.5, y: -2.5), P(x: d * 3.4, y: -11), P(x: d * 5.4, y: 3)]), orange, in: ear, round: 2.4)
            fill(poly([P(x: d * -2, y: -2.5), P(x: d * 2.7, y: -7.8), P(x: d * 3.7, y: 1)]), pink, in: ear, round: 1.2)
            ears.append(ear)
        }
        let face = CGMutablePath()
        face.move(to: P(x: 0, y: -11.5))
        for d in [1.0, -1.0] {
            let pts = [P(x: d * 14.6, y: 1), P(x: d * 15.4, y: 4.8), P(x: d * 13.2, y: 6), P(x: d * 11.6, y: 8.6), P(x: d * 8.8, y: 10.2)]
            if d > 0 {
                face.addCurve(to: pts[0], control1: P(x: 9, y: -11.8), control2: P(x: 14.4, y: -6))
                for i in 1..<5 { face.addLine(to: pts[i]) }
                face.addQuadCurve(to: P(x: 0, y: 12.6), control: P(x: 5, y: 12.6))
            } else {
                face.addQuadCurve(to: pts[4], control: P(x: -5, y: 12.6))
                for i in (0..<4).reversed() { face.addLine(to: pts[i]) }
                face.addCurve(to: P(x: 0, y: -11.5), control1: P(x: -14.4, y: -6), control2: P(x: -9, y: -11.8))
            }
        }
        face.closeSubpath()
        fill(face, white, in: nod, round: 1.2)
        marks(on: face, [
            (oval(-10.6, -5.5, 17.6, 15), orange), (oval(10.8, -5.5, 17.6, 15), orange),
            (oval(-15.5, 3, 5, 8), orange), (oval(15.5, 3, 5, 8), orange),
        ], in: nod)
        for d in [-1.0, 1.0] {
            line(arc(P(x: d * 4.4, y: -10), P(x: d * 5, y: -6.8), P(x: d * 5.2, y: -8.6)), dark, 1.1, in: nod)
            line(arc(P(x: d * 7.6, y: -9), P(x: d * 7.6, y: -6.4), P(x: d * 8.2, y: -7.8)), dark, 1.1, in: nod)
        }
        // The orange moustache and chin that make him Leo.
        fill(fluff(-4.6, 6.2, 8.4, 6.6, 9, 0.6), orange, in: nod)
        fill(fluff(4.8, 5.8, 8.8, 7, 9, 0.6), orange, in: nod)
        fill(oval(0.4, 10.2, 6.6, 4), orange, in: nod)
        for (x, y) in [(-6.4, 5.4), (-5, 7.2), (6.2, 5), (5, 7)] { fill(oval(x, y, 0.8, 0.8), dark, in: nod) }
        fill(oval(0, 2.6, 4.4, 5), white, in: nod)

        nod.addSublayer(openEyes); nod.addSublayer(closedEyes); nod.addSublayer(happyEyes)
        for d in [-1.0, 1.0] {
            fill(oval(d * 6.2, -0.9, 7.6, 7.8), 0x4A3322, in: openEyes)
            fill(oval(d * 6.2, -0.9, 6.5, 6.8), 0xB5A955, in: openEyes)
            fill(oval(d * 6.2, 0.6, 5, 3.4), 0xCFC476, in: openEyes)
        }
        openEyes.addSublayer(pupils)
        for d in [-1.0, 1.0] {
            fill(oval(d * 6.2, -0.9, 3.7, 5.6), 0x14100C, in: pupils)
            fill(oval(d * 6.2 + 0.9, -2.5, 1.6, 1.6), 0xFFFFFF, in: pupils)
            line(arc(P(x: d * 3.4, y: 0), P(x: d * 9, y: 0), P(x: d * 6.2, y: 2.8)), 0x4A3322, 1.2, in: closedEyes)
            line(arc(P(x: d * 3.4, y: 0.4), P(x: d * 9, y: 0.4), P(x: d * 6.2, y: -3.6)), 0x4A3322, 1.3, in: happyEyes)
        }
        fill(poly([P(x: -1.6, y: 3.2), P(x: 1.6, y: 3.2), P(x: 0, y: 5)]), 0xE77F72, in: nod, round: 1.1)
        nod.addSublayer(tongue)
        fill(oval(0, 8.4, 3, 3.4), 0xF08A8A, in: tongue)
        line(arc(P(x: 0, y: 5.2), P(x: -3.2, y: 7), P(x: -0.6, y: 7.8)), 0x7A3F22, 0.9, in: smile)
        line(arc(P(x: 0, y: 5.2), P(x: 3.2, y: 7), P(x: 0.6, y: 7.8)), 0x7A3F22, 0.9, in: smile)
        nod.addSublayer(smile)
        for d in [-1.0, 1.0] { for (y, e) in [(4.6, 2.4), (6.2, 6.4)] { line(arc(P(x: d * 9, y: y), P(x: d * 20, y: e), P(x: d * 15, y: y - 1)), 0xFFFFFF, 0.45, in: nod).opacity = 0.75 } }
    }

    // MARK: Putchy

    private func buildDog() {
        let cream: UInt32 = 0xF7F0E4, shade: UInt32 = 0xDCCDB8, sand: UInt32 = 0xE9DBC5, tan: UInt32 = 0xCFA47C, brown: UInt32 = 0x9C6443

        func plume(_ at: P, _ parent: CALayer, _ turn: CGFloat) -> CALayer {
            let t = joint(at: at, in: parent), inner = CALayer()
            inner.setAffineTransform(CGAffineTransform(rotationAngle: turn)); t.addSublayer(inner)
            fill(fluff(-1, -8, 10, 17, 11, 1.8), sand, in: inner)
            fill(fluff(0.6, -8, 6.6, 13, 9, 1.4), cream, in: inner)
            return t
        }

        let stand = CALayer(); hop.addSublayer(stand); bodies[.stand] = stand
        tails[.stand] = plume(P(x: -16, y: -21), stand, -0.35)
        for (x, far) in [(-10.0, true), (10.0, true), (-14.5, false), (6.0, false)] {
            let leg = joint(at: P(x: x + 2.8, y: -12), in: stand)
            fill(box(-3.2, -2, 6.4, 13, 3), far ? shade : cream, in: leg)
            fill(fluff(0.3, 9.6, 7, 4.6, 8, 0.8), far ? shade : cream, in: leg)
            legs.append(leg)
        }
        let t = CALayer(); stand.insertSublayer(t, above: legs[1])
        fill(fluff(-1.5, -17.5, 34, 17, 18, 2), cream, in: t)
        for x in [-12.0, -5, 2, 9] { line(arc(P(x: x, y: -15), P(x: x + 4, y: -11.5), P(x: x + 0.5, y: -12)), shade, 0.9, in: t) }

        let sit = CALayer(); hop.addSublayer(sit); bodies[.sit] = sit
        tails[.sit] = plume(P(x: -12, y: -5), sit, -1.0)
        fill(fluff(0, -13, 22, 25, 16, 1.9), cream, in: sit)
        fill(fluff(-5.5, -5.8, 14, 11, 11, 1.2), cream, in: sit)
        line(arc(P(x: -10, y: -11.5), P(x: 0.5, y: -8), P(x: -4, y: -13)), shade, 0.9, in: sit)
        fill(box(1.6, -14, 5.8, 14, 2.9), shade, in: sit)
        let rest = CALayer(); sit.addSublayer(rest); restingArm = rest
        fill(box(6.2, -15, 6.4, 14, 3), cream, in: rest)
        fill(fluff(9.6, -2.6, 7.4, 4.8, 8, 0.8), cream, in: rest)
        fill(fluff(-1.4, -2, 9, 3.6, 8, 0.6), cream, in: sit)
        fill(box(-3.2, -2, 6.4, 13, 3), cream, in: arm)
        fill(fluff(0, 10.4, 7.4, 6, 8, 0.8), cream, in: arm)
        for (x, y) in [(-1.7, 9.4), (1.7, 9.4), (0, 11.4)] { fill(oval(x, y, x == 0 ? 2.6 : 1.5, x == 0 ? 2 : 1.5), 0x6B5044, in: arm) }

        let lie = CALayer(); hop.addSublayer(lie); bodies[.lie] = lie
        fill(fluff(-3, -7.8, 35, 14, 17, 1.8), cream, in: lie)
        for x in [-14.0, -7, 0] { line(arc(P(x: x, y: -9), P(x: x + 4, y: -5.5), P(x: x + 0.5, y: -6)), shade, 0.9, in: lie) }
        tails[.lie] = plume(P(x: -17, y: -5), lie, -1.35)
        fill(fluff(9, -2.4, 13, 4.6, 9, 0.7), cream, in: lie)

        // Head: fluffy, with a wind-blown top knot, a tan beard and long ears.
        fill(fluff(0, -0.6, 25, 23, 15, 1.6), cream, in: nod)
        // Pointed locks blown to one side, wide where they grow.
        for (x, w, tx, ty) in [(-6.0, 5.0, -8.5, -14.6), (-2.5, 6.0, -1.0, -16.8), (2.0, 6.0, 5.6, -16.2), (6.0, 5.0, 10.6, -13.6)] {
            let lock = CGMutablePath()
            lock.move(to: P(x: x - w / 2, y: -9.6))
            lock.addQuadCurve(to: P(x: tx, y: ty), control: P(x: x - w / 3, y: -14))
            lock.addQuadCurve(to: P(x: x + w / 2, y: -9.6), control: P(x: x + w / 2, y: -12.4))
            lock.closeSubpath()
            fill(lock, cream, in: nod, round: 0.8)
        }
        fill(fluff(0, 7, 18, 12.4, 12, 1.5), tan, in: nod)
        fill(fluff(0, 9.4, 12, 8, 10, 1.3), brown, in: nod)
        fill(fluff(0, 2.4, 11, 7, 10, 1), cream, in: nod)
        fill(fluff(-3.4, 4.6, 7, 4.8, 8, 0.7), 0xE3C8A6, in: nod); fill(fluff(3.4, 4.6, 7, 4.8, 8, 0.7), 0xE3C8A6, in: nod)

        nod.addSublayer(tongue)
        fill(box(-1.9, 6, 3.8, 6.2, 1.9), 0xF08A93, in: tongue)
        line(arc(P(x: 0, y: 4), P(x: -3.4, y: 6.6), P(x: -0.8, y: 7.4)), 0x4B2B1C, 0.9, in: smile)
        line(arc(P(x: 0, y: 4), P(x: 3.4, y: 6.6), P(x: 0.8, y: 7.4)), 0x4B2B1C, 0.9, in: smile)
        nod.addSublayer(smile)

        nod.addSublayer(openEyes); nod.addSublayer(closedEyes); nod.addSublayer(happyEyes)
        openEyes.addSublayer(pupils)
        for d in [-1.0, 1.0] {
            fill(oval(d * 5.2, -2.2, 5.8, 6.2), 0x1A120D, in: pupils)
            fill(oval(d * 5.2 + 1.1, -3.7, 1.8, 1.8), 0xFFFFFF, in: pupils)
            fill(oval(d * 5.2 - 1, -0.8, 1, 1), 0x8A6A55, in: pupils)
            line(arc(P(x: d * 2.6, y: -1.6), P(x: d * 7.8, y: -1.6), P(x: d * 5.2, y: 1.2)), 0x3A271C, 1.3, in: closedEyes)
            line(arc(P(x: d * 2.6, y: -1.2), P(x: d * 7.8, y: -1.2), P(x: d * 5.2, y: -5)), 0x3A271C, 1.4, in: happyEyes)
            // Hair falling towards the eyes.
            line(arc(P(x: d * 1.6, y: -8.4), P(x: d * 7, y: -5), P(x: d * 5, y: -8)), sand, 1.5, in: nod)
        }
        fill(oval(0, 2.6, 5.6, 4.2), 0x1B1310, in: nod)
        fill(oval(-0.9, 1.6, 1.7, 0.9), 0x7C6A62, in: nod)

        for d in [-1.0, 1.0] {
            let ear = joint(at: P(x: d * 9.6, y: -7.6), in: nod)
            let e = CGMutablePath()
            e.move(to: P(x: d * -2.6, y: -2.6))
            e.addCurve(to: P(x: d * 6.4, y: 6), control1: P(x: d * 3, y: -4.6), control2: P(x: d * 6.6, y: 0))
            e.addCurve(to: P(x: d * 7.4, y: 17), control1: P(x: d * 6.4, y: 10), control2: P(x: d * 8.4, y: 13))
            e.addQuadCurve(to: P(x: d * 4.4, y: 14.8), control: P(x: d * 5.4, y: 16.6))
            e.addQuadCurve(to: P(x: d * 3, y: 18), control: P(x: d * 4.4, y: 17))
            e.addQuadCurve(to: P(x: d * 0.8, y: 14.4), control: P(x: d * 1, y: 16.8))
            e.addCurve(to: P(x: d * -2.6, y: -2.6), control1: P(x: d * -0.4, y: 8), control2: P(x: d * -0.6, y: 2))
            fill(e, 0xE2D0B6, in: ear, round: 1)
            for (x, y) in [(2.0, 13.0), (4.4, 12.4)] { line(arc(P(x: d * (x - 0.4), y: 1.5), P(x: d * x, y: y), P(x: d * (x + 1.6), y: 6)), 0xC9B293, 0.8, in: ear) }
            ears.append(ear)
        }
    }

    // MARK: Feelings

    private func buildFeelings() {
        let cat = kind.isCat, ex: CGFloat = cat ? 6.2 : 5.2, ey: CGFloat = cat ? -0.9 : -2.2
        let ew: CGFloat = cat ? 8.6 : 8.2, eh: CGFloat = cat ? 8.8 : 7.8, ink: UInt32 = cat ? 0x4A3322 : 0x3A271C
        for (lids, cover) in [(halfLids, 0.42), (heavyLids, 0.64)] as [(CALayer, CGFloat)] {
            for d in [-1.0, 1.0] {
                let edge = ey - eh / 2 + eh * cover
                marks(on: oval(d * ex, ey, ew, eh), [(CGPath(rect: CGRect(x: d * ex - ew / 2, y: ey - eh / 2, width: ew, height: eh * cover), transform: nil), cat ? 0xD98440 : 0xE6D7C0)], in: lids)
                let half = ew / 2 * sqrt(max(0, 1 - pow((edge - ey) / (eh / 2), 2)))
                line(arc(P(x: d * ex - half, y: edge), P(x: d * ex + half, y: edge), P(x: d * ex, y: edge + 0.7)), ink, 1.1, in: lids)
            }
            openEyes.addSublayer(lids)
        }
        for d in [-1.0, 1.0] {
            // Raised in the middle.
            line(arc(P(x: d * (ex - 3), y: ey - 7.6), P(x: d * (ex + 3.2), y: ey - 5), P(x: d * (ex + 0.8), y: ey - 7.2)), cat ? 0x7A3F22 : 0x8A5A3C, 1.4, in: brows)
            fill(oval(d * (cat ? 11 : 9.4), cat ? 3.7 : 2.6, 4.6, 2.6), 0xFF7F86, in: blush).opacity = 0.6
        }
        let my: CGFloat = cat ? 8.6 : 9
        line(arc(P(x: -3, y: my), P(x: 3, y: my), P(x: 0, y: my - 3.6)), cat ? 0x5E2E17 : 0x2E190F, 1.1, in: frown)
        func drop(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat, in l: CALayer) {
            let p = CGMutablePath()
            p.move(to: P(x: x, y: y - 2.6 * s)); p.addQuadCurve(to: P(x: x + 1.7 * s, y: y + 0.6 * s), control: P(x: x + 0.5 * s, y: y - 1 * s))
            p.addArc(center: P(x: x, y: y + 0.6 * s), radius: 1.7 * s, startAngle: 0, endAngle: .pi, clockwise: false)
            p.addQuadCurve(to: P(x: x, y: y - 2.6 * s), control: P(x: x - 0.5 * s, y: y - 1 * s)); p.closeSubpath()
            fill(p, 0x6FC3FF, in: l)
            fill(oval(x - 0.5 * s, y + 0.7 * s, 0.9 * s, 1.1 * s), 0xE3F5FF, in: l)
        }
        drop(ex + 1.6, ey + 6.4, 1.15, in: tear)
        drop(3.6, my + 1.6, 0.8, in: drool)
        for l in [blush, brows, frown, drool, tear] { nod.addSublayer(l) }
    }

    /// Changes face and posture. Nothing here moves on its own, so a feeling can show all day for free.
    func feel(_ new: PetFeeling) {
        guard new != feeling else { return }
        feeling = new
        let low = droop
        CATransaction.begin(); CATransaction.setAnimationDuration(0.35)
        for (i, e) in ears.enumerated() {
            let side: CGFloat = i == 0 ? -1 : 1
            // A cat's ears tip outwards; a dog's hang closer to the face, and lift a little when it is happy.
            let a: CGFloat = kind.isCat ? low * 0.62 : new == .happy ? -0.16 : low * 0.14
            e.transform = CATransform3DMakeRotation(side * a, 0, 0, 1)
        }
        for (p, t) in tails { t.transform = CATransform3DMakeRotation(low * (p == .stand ? -1.2 : p == .sit && !kind.isCat ? -0.45 : 0), 0, 0, 1) }
        nod.transform = CATransform3DMakeRotation(low * 0.13, 0, 0, 1)
        head.position = headPlace
        CATransaction.commit()
        showFace()
    }
    /// How far everything hangs.
    private var droop: CGFloat { switch feeling { case .happy, .content: 0; case .hungry: 0.45; case .bored: 0.6; case .sleepy: 0.8; case .sad: 1 } }
    private var headPlace: CGPoint {
        let low = droop * 2
        return switch pose { case .stand: P(x: 17, y: -28 + low * 1.5); case .sit: P(x: 5.5 + low * 0.4, y: -30 + low); case .lie: P(x: 13 + low, y: -11.5) }
    }

    private func showFace() {
        // Playing or being petted, it forgets about the rest for a moment.
        let f = eyesNow == .happy ? .happy : feeling, isOpen = eyesNow == .open
        CATransaction.begin(); CATransaction.setDisableActions(true)
        func show(_ l: CALayer, _ on: Bool) { l.opacity = on ? 1 : 0 }
        show(blush, f == .happy)
        show(brows, isOpen && (f == .hungry || f == .sad))
        show(frown, f == .bored || f == .sad); show(smile, !(f == .bored || f == .sad))
        show(tear, f == .sad); show(drool, f == .hungry)
        show(halfLids, f == .bored); show(heavyLids, f == .sleepy)
        show(tongue, eyesNow == .happy || isOpen && f == .happy && !kind.isCat)
        CATransaction.commit()
    }

    // MARK: Pose

    func set(_ new: Pose, animated: Bool = true) {
        pose = new
        CATransaction.begin()
        CATransaction.setDisableActions(!animated); CATransaction.setAnimationDuration(0.2)
        for (p, l) in bodies { l.opacity = p == new ? 1 : 0 }
        head.position = headPlace
        CATransaction.commit()
        raiseArm(false)
    }

    func eyes(_ e: Eyes) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        openEyes.opacity = e == .open ? 1 : 0; closedEyes.opacity = e == .closed ? 1 : 0; happyEyes.opacity = e == .happy ? 1 : 0
        CATransaction.commit()
        eyesNow = e
        showFace()
    }

    var isFacingLeft: Bool { turn.transform.m11 < 0 }
    func face(left: Bool) {
        let now: CGFloat = left ? -1 : 1
        guard turn.transform.m11 != now else { return }
        CATransaction.begin(); CATransaction.setAnimationDuration(0.18)
        turn.transform = CATransform3DMakeScale(now, 1, 1)
        CATransaction.commit()
    }

    private func raiseArm(_ on: Bool) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        arm.opacity = on ? 1 : 0; restingArm?.opacity = on ? 0 : 1
        CATransaction.commit()
    }

    /// Looks towards a point in the pet's own units, or ahead.
    func look(_ dx: CGFloat, _ dy: CGFloat) {
        CATransaction.begin(); CATransaction.setAnimationDuration(0.25)
        let flip = turn.transform.m11
        pupils.position = P(x: max(-1.3, min(1.3, dx * flip)), y: max(-1, min(1, dy)))
        nod.position = P(x: max(-1.2, min(1.2, dx * flip)), y: max(-0.8, min(0.8, dy)))
        CATransaction.commit()
    }

    // MARK: Motion

    private func loop(_ l: CALayer, _ key: String, _ values: [CGFloat], _ duration: Double, times: [Double]? = nil, repeats: Float = .infinity, delay: Double = 0) {
        let a = CAKeyframeAnimation(keyPath: key)
        a.values = values; a.duration = duration; a.repeatCount = repeats
        a.keyTimes = times?.map { NSNumber(value: $0) }
        a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: max(0, values.count - 1))
        a.beginTime = delay > 0 ? CACurrentMediaTime() + delay : 0
        a.isAdditive = !key.hasPrefix("transform.scale")
        a.isRemovedOnCompletion = repeats != .infinity
        a.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        l.add(a, forKey: "move." + key)
    }

    private func blink() {
        let a = CAKeyframeAnimation(keyPath: "transform.scale.y")
        a.values = [1, 0.06, 1]; a.duration = 0.22
        openEyes.add(a, forKey: "blink")
    }

    func rest() {
        for l in [turn, hop, head, nod, arm, tear] + legs + ears + Array(tails.values) + Array(bodies.values) {
            for k in l.animationKeys() ?? [] where k.hasPrefix("move.") { l.removeAnimation(forKey: k) }
        }
    }

    private func wag(_ angle: CGFloat, _ duration: Double, _ times: Float = .infinity) { for t in tails.values { loop(t, "transform.rotation.z", [0, angle, 0, -angle * 0.6, 0], duration, repeats: times) } }
    private func flick() { if let e = ears.randomElement() { loop(e, "transform.rotation.z", [0, 0.24, 0, 0.16, 0], 0.5, repeats: 1) } }

    /// One small movement, then stillness until the next call. `isLively` also breathes, for as long as it is watched.
    func idle(isLively: Bool = false) {
        rest(); set(.sit); eyes(.open)
        blink()
        if isLively { loop(bodies[.sit]!, "transform.scale.y", [1, 1.035, 1], 2.2); loop(head, "position.y", [0, -0.8, 0], 2.2) }
        switch Int.random(in: 0..<4) {
        case 0: flick()
        case 1: loop(nod, "transform.rotation.z", [0, 0.15, 0.15, 0], 2.2, times: [0, 0.2, 0.8, 1], repeats: 1)
        case 2: wag(kind.isCat ? 0.22 : 0.32, kind.isCat ? 1.8 : 0.5, kind.isCat ? 1 : 4)
        default: break
        }
    }

    /// A gallop: both front legs reach while both back legs push, and the body rocks with them.
    func run() {
        rest(); set(.stand); eyes(.open)
        for (i, l) in legs.enumerated() { let a: CGFloat = i == 0 || i == 2 ? 0.85 : -0.85; loop(l, "transform.rotation.z", [a, -a, a], 0.34) }
        loop(hop, "position.y", [0, -4.5, 0], 0.34)
        loop(hop, "transform.rotation.z", [0.1, -0.1, 0.1], 0.34)
        for (i, e) in ears.enumerated() { loop(e, "transform.rotation.z", [i == 0 ? 0.1 : -0.1, i == 0 ? 0.4 : -0.4, i == 0 ? 0.1 : -0.1], 0.34) }
        wag(kind.isCat ? 0.3 : 0.5, 0.34)
    }

    /// Front down, back up, the way they do after a nap.
    func stretch() {
        rest(); set(.stand); eyes(.closed)
        loop(hop, "transform.rotation.z", [0, 0.26, 0.28, 0], 1.9, times: [0, 0.3, 0.75, 1], repeats: 1)
        loop(hop, "position.y", [0, 2.5, 2.5, 0], 1.9, times: [0, 0.3, 0.75, 1], repeats: 1)
        for i in legs.indices where i == 1 || i == 3 { loop(legs[i], "transform.rotation.z", [0, -0.75, -0.8, 0], 1.9, times: [0, 0.3, 0.75, 1], repeats: 1) }
        loop(nod, "transform.rotation.z", [0, -0.4, -0.45, 0], 1.9, times: [0, 0.3, 0.75, 1], repeats: 1)
        for t in tails.values { loop(t, "transform.rotation.z", [0, 0.5, 0.35, 0.5, 0], 1.9, repeats: 1) }
    }

    func yawn() {
        rest(); set(.sit); eyes(.closed)
        CATransaction.begin(); CATransaction.setDisableActions(true); tongue.opacity = 1; CATransaction.commit()
        loop(nod, "transform.rotation.z", [0, -0.3, -0.32, 0], 1.6, times: [0, 0.35, 0.7, 1], repeats: 1)
        loop(tongue, "transform.scale", [1, 1.7, 1.7, 1], 1.6, times: [0, 0.35, 0.7, 1], repeats: 1)
    }

    /// Leo washes his face, Putchy scratches.
    func groom() {
        rest(); set(.sit); eyes(kind.isCat || droop > 0 ? .closed : .happy)
        if kind.isCat {
            raiseArm(true)
            CATransaction.begin(); CATransaction.setDisableActions(true); arm.transform = CATransform3DMakeRotation(-2.5, 0, 0, 1); CATransaction.commit()
            loop(arm, "transform.rotation.z", [0, 0.35, 0], 0.42, repeats: 6)
            loop(nod, "transform.rotation.z", [0.12, 0.24, 0.12], 0.42, repeats: 6)
        } else {
            loop(hop, "transform.rotation.z", [0, 0.05, -0.02, 0], 0.15, repeats: 14)
            loop(nod, "transform.rotation.z", [-0.24, -0.3, -0.24], 0.15, repeats: 14)
            loop(ears[0], "transform.rotation.z", [0, 0.5, 0], 0.15, repeats: 14)
        }
    }

    /// Round and round after its own tail.
    func spin() {
        rest(); set(.stand); eyes(.happy)
        let now = turn.transform.m11
        loop(turn, "transform.scale.x", [now, -now, now], 0.62, repeats: 5)
        loop(hop, "position.y", [0, -2.5, 0], 0.31, repeats: 10)
        for (i, l) in legs.enumerated() { let a: CGFloat = i % 2 == 0 ? 0.5 : -0.5; loop(l, "transform.rotation.z", [a, -a, a], 0.31, repeats: 10) }
        wag(0.6, 0.31, 10)
    }

    /// Low, with a wiggle, before it leaps.
    func crouch() {
        rest(); set(.stand); eyes(.open)
        loop(hop, "transform.scale.y", [1, 0.8, 0.8, 0.8], 1, times: [0, 0.2, 0.6, 1], repeats: 1)
        loop(hop, "transform.rotation.z", [0, 0.05, -0.05, 0.05, -0.05, 0], 1, repeats: 1)
        wag(0.5, 0.25, 4)
    }
    func leap(_ time: Double) {
        rest(); set(.stand); eyes(.happy)
        loop(hop, "position.y", [0, -17, 0], time, repeats: 1)
        loop(hop, "transform.rotation.z", [-0.35, 0, 0.3, 0], time, repeats: 1)
        for (i, l) in legs.enumerated() { let a: CGFloat = i == 0 || i == 2 ? 0.9 : -0.9; loop(l, "transform.rotation.z", [a, a, 0], time, repeats: 1) }
    }

    func walk() {
        rest(); set(.stand); eyes(.open)
        for (i, l) in legs.enumerated() { let a: CGFloat = i == 0 || i == 3 ? 0.42 : -0.42; loop(l, "transform.rotation.z", [0, a, 0, -a, 0], 0.52) }
        loop(hop, "position.y", [0, -1.4, 0], 0.26)
        loop(nod, "position.y", [0, 0.9, 0], 0.26)
        if !kind.isCat { for (i, e) in ears.enumerated() { loop(e, "transform.rotation.z", [0, i == 0 ? 0.24 : -0.24, 0], 0.26) } }
        wag(kind.isCat ? 0.16 : 0.4, kind.isCat ? 1.1 : 0.4)
    }

    func sleep() {
        rest(); set(.lie); eyes(.closed)
        loop(bodies[.lie]!, "transform.scale.y", [1, 1.07, 1], 3.4, repeats: 1)
        loop(head, "position.y", [0, -0.9, 0], 3.4, repeats: 1)
    }

    /// Lies there with its chin on the floor and sighs.
    func mope() {
        rest(); set(.lie); eyes(.open); blink()
        loop(bodies[.lie]!, "transform.scale.y", [1, 1.1, 0.97, 1], 2.6, repeats: 1)
        loop(head, "position.y", [0, -1.6, 0.6, 0], 2.6, repeats: 1)
        if feeling == .sad { loop(tear, "position.y", [0, 0, 5], 2.4, times: [0, 0.5, 1], repeats: 1) } else { wag(0.12, 1.6, 1) }
    }

    /// Nods off while sitting, and catches itself.
    func doze() {
        rest(); set(.sit); eyes(.closed)
        loop(nod, "transform.rotation.z", [0, 0.2, 0.42, 0.44, -0.06, 0], 3.4, times: [0, 0.35, 0.7, 0.82, 0.9, 1], repeats: 1)
        loop(nod, "position.y", [0, 1, 2.6, 2.6, -1, 0], 3.4, times: [0, 0.35, 0.7, 0.82, 0.9, 1], repeats: 1)
    }

    /// Looks into its bowl, up at you, and back.
    func beg() {
        rest(); set(.sit); eyes(.open); blink()
        loop(nod, "transform.rotation.z", [0, 0.34, 0.34, -0.12, -0.12, 0], 3.2, times: [0, 0.15, 0.45, 0.6, 0.9, 1], repeats: 1)
        wag(kind.isCat ? 0.2 : 0.3, 0.6, 3)
    }

    /// Lies down and keeps still, for when there is nothing to spare for moving.
    func lieDown(asleep: Bool) { rest(); set(.lie); eyes(asleep ? .closed : .open) }

    func eat() {
        rest(); set(.stand); eyes(.open)
        CATransaction.begin(); CATransaction.setAnimationDuration(0.3); head.position = P(x: 21, y: -14); CATransaction.commit()
        loop(nod, "position.y", [0, 3.4, 0.6, 3.4, 0], 0.7)
        loop(nod, "transform.rotation.z", [0.3, 0.38, 0.3], 0.7)
        wag(kind.isCat ? 0.14 : 0.45, kind.isCat ? 1.8 : 0.34)
    }

    /// Hops after a ball.
    func play() {
        rest(); set(.stand); eyes(.happy)
        loop(hop, "position.y", [0, 1, -9, 0, 0], 0.9, times: [0, 0.15, 0.45, 0.75, 1])
        loop(hop, "transform.rotation.z", [0, 0.08, -0.16, 0.05, 0], 0.9, times: [0, 0.15, 0.45, 0.75, 1])
        for (i, l) in legs.enumerated() { let a: CGFloat = i % 2 == 0 ? 0.7 : -0.7; loop(l, "transform.rotation.z", [0, 0, a, 0, 0], 0.9, times: [0, 0.15, 0.45, 0.75, 1]) }
        wag(0.5, 0.36)
    }

    /// Asks for attention with a raised paw.
    func wave() {
        rest(); set(.sit); eyes(.open); raiseArm(true); blink()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        arm.transform = CATransform3DMakeRotation(-1.75, 0, 0, 1)
        CATransaction.commit()
        loop(arm, "transform.rotation.z", [0, -0.6, 0, -0.6, 0], 1.1, repeats: 2)
        loop(nod, "transform.rotation.z", [0, 0.12, 0, 0.12, 0], 1.1, repeats: 2)
        wag(0.4, 0.55, 4)
    }

    func cheer() {
        rest(); set(.sit); eyes(.happy)
        loop(hop, "position.y", [0, 1.2, -10, 0, 0], 0.62, times: [0, 0.18, 0.5, 0.84, 1])
        wag(0.6, 0.3)
        for (i, e) in ears.enumerated() { loop(e, "transform.rotation.z", [0, i == 0 ? 0.35 : -0.35, 0], 0.62) }
    }

    /// Two hops to get noticed, without the happy face.
    func call() {
        rest(); set(.sit); eyes(.open)
        loop(hop, "position.y", [0, 1.2, -8, 0, 0], 0.62, times: [0, 0.18, 0.5, 0.84, 1], repeats: 2)
        wag(0.4, 0.31, 4)
    }

    /// Nods along to music.
    func groove() {
        rest(); set(.sit); eyes(.happy); tongue.opacity = 0
        loop(nod, "position.y", [0, 1.8, 0], 0.5)
        loop(nod, "transform.rotation.z", [-0.13, 0.13, -0.13], 1)
        loop(hop, "transform.rotation.z", [-0.03, 0.03, -0.03], 1)
        wag(0.35, 1)
    }
}
