// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import AppKit

/// What passes through a holiday's world. Everyone heads right; the world turns some of them around.
/// Each is drawn once, moves on its own in the window server, and is gone afterwards.
@MainActor
extension Sketch {
    private var far: CGFloat { Self.reach + 40 }

    /// Two pairs of legs or one, walking. The origin is the hip.
    private func legs(_ l: CALayer, _ xs: [CGFloat], _ y: CGFloat, _ length: CGFloat, _ hex: UInt32, _ width: CGFloat, step: Double, for time: Double, swing: Double = 0.45) {
        for (i, x) in xs.enumerated() {
            let g = group(x, y, in: l); line([(0, 0), (0, length)], hex, width, g)
            let s = (i % 2 == 0) == (i < 2) ? swing : -swing
            move(g, "transform.rotation.z", [s, -s, s], at: 0, for: step, repeats: time / step)
        }
    }
    /// Someone of 13 points, from the feet up. The arm is free to hold something.
    @discardableResult
    private func person(_ l: CALayer, coat: UInt32, trousers: UInt32 = 0x2D3550, hat: UInt32? = nil, robe: Bool = false, step: Double = 0.5, for time: Double) -> (body: CALayer, arm: CALayer) {
        legs(l, [-0.5, 0.9], -4.6, 4.4, trousers, 1.7, step: step, for: time)
        let b = group(in: l); move(b, "position.y", [0, -0.7, 0], at: 0, for: step / 2, repeats: time / step * 2)
        fill(robe ? poly([(-1.8, -9.4), (1.8, -9.4), (3, -1.6), (-3, -1.6)]) : box(-2.2, -9.4, 4.4, 5.6, 1.8), coat, b)
        fill(oval(0.3, -11.4, 4.2, 4.2), 0xF0C39E, b); fill(oval(1.5, -11.6, 0.7, 0.9), 0x2B1C16, b)
        if let hat { fill(path { p in p.move(to: P(x: -2.2, y: -11.6)); p.addQuadCurve(to: P(x: 2.4, y: -12.2), control: P(x: 0, y: -16.2)); p.closeSubpath() }, hat, b) }
        else { fill(path { p in p.addArc(center: P(x: 0, y: -11.8), radius: 2.3, startAngle: .pi * 0.95, endAngle: -.pi * 0.1, clockwise: false); p.closeSubpath() }, 0x4A3224, b) }
        let arm = group(0.2, -8.4, in: b); line([(0, 0), (3.6, 1)], coat, 1.7, arm)
        return (b, arm)
    }
    private func puff(_ x: CGFloat, _ y: CGFloat, _ hex: UInt32, in l: CALayer, at t: Double, times n: Double, to v: (CGFloat, CGFloat), for d: Double = 0.6, size: CGFloat = 3) {
        let p = fill(oval(0, 0, size, size), hex, l, alpha: 0.9); p.position = P(x: x, y: y)
        move(p, "position", [at(x, y), at(x + v.0 * 0.5, y + v.1), at(x + v.0, y + 1)], at: t, for: d, .linear, repeats: n); move(p, "opacity", [0, 1, 0], at: t, for: d, .linear, repeats: n)
    }
    private func burst(_ x: CGFloat, _ y: CGFloat, _ hex: UInt32, _ r: CGFloat, at t: Double) {
        let rocket = fill(oval(0, 0, 1.6, 3), hex, stage); rocket.position = P(x: x, y: -2)
        move(rocket, "position.y", [-2, y], at: max(0, t - 0.5), for: 0.5, .out); move(rocket, "opacity", [0, 1, 1, 0], at: max(0, t - 0.5), for: 0.55, times: [0, 0.1, 0.9, 1])
        let ray = rays(x, y, hex, r, in: stage)
        move(ray, "strokeEnd", [0, 1, 1], at: t, for: 1.2, times: [0, 0.4, 1], .out); move(ray, "strokeStart", [0, 0.2, 1], at: t, for: 1.2, times: [0, 0.4, 1], .out); move(ray, "opacity", [0, 1, 1, 0], at: t, for: 1.2, times: [0, 0.05, 0.5, 1])
    }
    /// The way through the sky: in from the left behind what is there, under the camera, and out again.
    private func fly(_ l: CALayer, for d: Double, at t: Double = 0, low: CGFloat = -8) {
        let route = [(-far, -44), (-170, -38), (-112, -30), (0, low), (112, -29), (170, -38), (far, -46)] as [(CGFloat, CGFloat)]
        move(l, "position", route.map { at($0.0, $0.1) }, at: t, for: d, times: [0, 0.24, 0.33, 0.5, 0.67, 0.76, 1], smooth: true)
        move(l, "transform.rotation.z", [0.03, 0.12, 0.22, 0, -0.22, -0.12, -0.03], at: t, for: d, times: [0, 0.24, 0.33, 0.5, 0.67, 0.76, 1])
    }

    // MARK: Christmas

    func snowmobile() -> Double {
        let time = 7.0, g = group()
        ride(g, for: time, jumps: [(-158, -98, 11), (-30, 24, 5), (94, 156, 12), (222, 276, 9)])
        let m = group(scale: 0.92, in: g)
        let beam = CAGradientLayer(), cone = CAShapeLayer()
        beam.frame = CGRect(x: 13, y: -17, width: 46, height: 22); beam.colors = [c(0xFFF0B8, 0.5), c(0xFFF0B8, 0)]; beam.startPoint = P(x: 0, y: 0.5); beam.endPoint = P(x: 1, y: 0.5)
        cone.path = poly([(0, 8), (0, 10.6), (46, 21), (46, 1)]); beam.mask = cone; m.addSublayer(beam)
        // Snow thrown up by the track.
        for i in 0..<9 { puff(-13, -2, 0xFFFFFF, in: m, at: Double(i) * 0.06, times: time / 0.55, to: (.random(in: -30 ... -14), .random(in: -15 ... -5)), for: 0.55, size: .random(in: 1.8...4)) }
        fill(box(-14, -5, 19, 5, 2.4), 0x252934, m); for x in stride(from: -11.4, through: 2, by: 3.2) { fill(oval(CGFloat(x), -2.4, 2.2, 2.2), 0x8D97A8, m) }
        stroke(path { p in p.move(to: P(x: 4, y: -0.4)); p.addLine(to: P(x: 14, y: -0.4)); p.addQuadCurve(to: P(x: 18, y: -4), control: P(x: 17.4, y: -0.6)) }, 0xD5DEE8, 1.6, m)
        line([(9, -6), (11.4, -0.8)], 0x8D97A8, 1.4, m)
        fill(poly([(-14, -8.4), (-12, -9.8), (-1, -9.6), (3.4, -12.6), (11.6, -9), (14.6, -5), (-12.6, -4.6)]), 0xE4352E, m); line([(-11, -7), (11.4, -6.8)], 0xFFFFFF, 1, m)
        fill(poly([(3.2, -12.4), (6, -17), (7.4, -16.4), (7, -11)]), 0xBFE6FA, m, alpha: 0.85); fill(oval(12.6, -7.8, 2.6, 2.6), 0xFFF6CF, m, glow: 3)
        // The rider, with a scarf in the wind.
        let r = group(in: m); move(r, "transform.rotation.z", [0, -0.1, 0.06, 0], at: 0, for: 0.8, repeats: time / 0.8)
        line([(-5, -10), (0.4, -9), (1, -5.4)], 0x23304E, 2.8, r); line([(-5, -10.4), (-2.6, -15.4)], 0x2C6FE0, 5.4, r); line([(-2.6, -15), (1, -13), (4.6, -13.4)], 0x2C6FE0, 2.4, r)
        func scarf(_ k: CGFloat) -> CGPath { path { p in p.move(to: P(x: -3, y: -17)); p.addCurve(to: P(x: -16, y: -17 - k), control1: P(x: -7, y: -17 - k * 1.6), control2: P(x: -11, y: -17 + k * 1.8)) } }
        let s = stroke(scarf(2), 0x39C46D, 2.2, r); move(s, "path", [scarf(2), scarf(-2), scarf(2)], at: 0, for: 0.3, repeats: time / 0.3)
        fill(oval(-1.4, -19.4, 6.4, 6.4), 0xFFC531, r); fill(box(-0.2, -20.6, 3.4, 2.4, 1.1), 0x22304A, r)
        return time
    }

    func plow() -> Double {
        let time = 8.6, truck0 = group(); ride(truck0, for: time)
        let truck = group(scale: 0.84, in: truck0), body = group(in: truck)
        move(body, "position.y", [0, -0.7, 0], at: 0, for: 0.22, repeats: time / 0.22)
        let beam = CAGradientLayer(), cone = CAShapeLayer()
        beam.frame = CGRect(x: 13, y: -20, width: 48, height: 24); beam.colors = [c(0xFFE9A8, 0.4), c(0xFFE9A8, 0)]; beam.startPoint = P(x: 0, y: 0.5); beam.endPoint = P(x: 1, y: 0.5)
        cone.path = poly([(0, 9), (0, 11), (48, 23), (48, 1)]); beam.mask = cone; truck.addSublayer(beam)
        let heap = group(19, 3, in: truck)
        fill(path { p in p.move(to: .zero); p.addCurve(to: P(x: 9, y: -11), control1: P(x: 0, y: -7), control2: P(x: 4, y: -12)); p.addCurve(to: P(x: 22, y: 0), control1: P(x: 15, y: -10), control2: P(x: 17, y: -2)); p.closeSubpath() }, 0xFFFFFF, heap)
        move(heap, "transform.scale", [0.5, 1, 1.15], at: 0, for: time, .linear)
        for i in 0..<9 { puff(24, -6, 0xFFFFFF, in: truck, at: Double(i) * 0.07, times: time / 0.63, to: (.random(in: 10...28), .random(in: -20 ... -9)), for: 0.63, size: .random(in: 1.8...3.6)) }
        fill(box(-18, -8, 32, 4, 1.5), 0x33363D, body); fill(poly([(-19, -18), (-3, -18), (-3, -7), (-16, -7)]), 0xF0B22E, body)
        for x in [-14, -10, -6] as [CGFloat] { line([(x, -16), (x + 0.5, -9)], 0xC98C1C, 1, body) }
        fill(path { p in p.move(to: P(x: -2, y: -7)); p.addLine(to: P(x: -2, y: -20)); p.addQuadCurve(to: P(x: 0, y: -22), control: P(x: -2, y: -22)); p.addLine(to: P(x: 7, y: -22)); p.addLine(to: P(x: 10, y: -14)); p.addLine(to: P(x: 14, y: -13)); p.addLine(to: P(x: 14, y: -7)); p.closeSubpath() }, 0xF27B2A, body)
        fill(poly([(0.6, -19.8), (5.8, -19.8), (8, -14), (0.6, -14)]), 0xCDEBFA, body); fill(oval(13.2, -10, 2.2, 2.4), 0xFFF1B8, body, glow: 3)
        let lamp = fill(oval(2.4, -23.2, 4.4, 2.8), 0xFFB52E, body, glow: 4); move(lamp, "opacity", [1, 0.2, 1], at: 0, for: 0.5, repeats: time / 0.5)
        for x in [-11, 7] as [CGFloat] { wheel(x, -3.6, 8.4, in: truck, turn: 0.4, for: time) }
        line([(13, -5.5), (18, -5)], 0x5A616C, 2, truck); stroke(path { p in p.move(to: P(x: 21, y: -13)); p.addQuadCurve(to: P(x: 20.5, y: 1.4), control: P(x: 14.5, y: -5)) }, 0xD6DEE8, 2.8, truck)
        return time
    }
    private func wheel(_ x: CGFloat, _ y: CGFloat, _ d: CGFloat, in l: CALayer, turn: Double, for time: Double) {
        let w = group(x, y, in: l); fill(oval(0, 0, d, d), 0x1D1F24, w); fill(oval(0, 0, d * 0.46, d * 0.46), 0xAEB6C2, w); line([(0, -1.5), (0, 1.5)], 0x5A616C, 0.9, w)
        move(w, "transform.rotation.z", [0, 2 * Double.pi], at: 0, for: turn, .linear, repeats: time / turn)
    }

    func santa() -> Double {
        let time = 8.0, g = group(); fly(g, for: time)
        let convoy = group(scale: 0.8, in: g)
        line([(9, -3), (24, -3.4), (62, -3.4)], 0xC9A24A, 0.8, convoy)
        for (i, x) in [27, 46, 65].enumerated() as EnumeratedSequence<[CGFloat]> {
            let d = group(x, 0, in: convoy); move(d, "position.y", [0, -1.8, 0], at: Double(i) * 0.08, for: 0.5, repeats: time / 0.5)
            for (k, lx) in [-4.4, -3, 3.4, 4.8].enumerated() as EnumeratedSequence<[CGFloat]> {
                let leg = group(lx, 2, in: d); line([(0, 0), (k < 2 ? -1 : 1, 6)], k % 2 == 0 ? 0x6E4630 : 0x8A5A3C, 1.5, leg)
                move(leg, "transform.rotation.z", k < 2 ? [0.7, -0.5, 0.7] : [-0.7, 0.5, -0.7], at: Double(i) * 0.08, for: 0.5, repeats: time / 0.5)
            }
            fill(oval(0, 0, 14, 6.8), 0x9A6643, d); fill(oval(-7, -2, 3, 2.2), 0xF1E3D0, d); line([(5, -1), (8.4, -6.6)], 0x9A6643, 3.4, d); fill(oval(10, -7.6, 6.4, 4), 0x9A6643, d)
            for s in [-1, 1] as [CGFloat] { line([(8, -9.4), (7 + s, -13.4), (7 + s * 2.6, -15)], 0xD8B88F, 0.9, d); line([(7 + s * 0.8, -12), (7 + s * 2.8, -12.4)], 0xD8B88F, 0.8, d) }
            line([(3.6, -3), (3.6, 3)], 0xE0453B, 1.4, d); fill(oval(9.4, -8.4, 1, 1), 0x20140E, d)
            fill(oval(13, -7.4, i == 2 ? 2.8 : 1.6, i == 2 ? 2.8 : 1.6), i == 2 ? 0xFF3B30 : 0x2C1B13, d, glow: i == 2 ? 5 : 0)
        }
        let s = group(in: convoy); move(s, "transform.rotation.z", [0, -0.05, 0, 0.04, 0], at: 0, for: 1, repeats: time)
        stroke(path { p in p.move(to: P(x: -12, y: 7)); p.addLine(to: P(x: 9, y: 7)); p.addQuadCurve(to: P(x: 14, y: 1.6), control: P(x: 14.4, y: 7)) }, 0xE6BE5C, 1.5, s)
        for x in [-7, 5] as [CGFloat] { line([(x, 4), (x, 7)], 0xE6BE5C, 1.2, s) }
        fill(oval(-6.4, -6.6, 11.6, 11.6), 0x9C7748, s); line([(-8.4, -12), (-4.6, -12)], 0xE6BE5C, 1.2, s); fill(oval(3.4, -5, 9, 10), 0xD53A33, s)
        fill(oval(4, -11, 6, 6), 0xF4CDAA, s); fill(oval(4.6, -8.6, 6.8, 5.4), 0xFFFFFF, s); fill(oval(6, -11.4, 0.9, 1.1), 0x2A1A12, s); fill(oval(7.4, -10.4, 1.5, 1.3), 0xEFA58B, s)
        fill(poly([(0.6, -12.6), (7.4, -12.6), (4.4, -17.4), (-1.4, -17.8)]), 0xD53A33, s); fill(box(0, -13.6, 8, 2.4, 1.2), 0xFFFFFF, s); fill(oval(-1.6, -17.6, 3, 3), 0xFFFFFF, s)
        let arm = group(5.6, -6.6, in: s); line([(0, 0), (4.4, -4.4)], 0xD53A33, 2.8, arm); fill(oval(5, -5, 2.8, 2.8), 0xFFFFFF, arm); move(arm, "transform.rotation.z", [0, -0.6, 0], at: 0, for: 0.7, repeats: time / 0.7)
        fill(path { p in
            p.move(to: P(x: -14, y: -6)); p.addQuadCurve(to: P(x: -9, y: 4.6), control: P(x: -13.6, y: 4.6)); p.addLine(to: P(x: 7, y: 4.6)); p.addQuadCurve(to: P(x: 12.6, y: -5), control: P(x: 13, y: 4))
            p.addQuadCurve(to: P(x: 6, y: -1.6), control: P(x: 9.6, y: -1.4)); p.addLine(to: P(x: -7, y: -1.6)); p.addQuadCurve(to: P(x: -14, y: -6), control: P(x: -11.6, y: -2)); p.closeSubpath()
        }, 0xB3261E, s)
        line([(-8.6, 1.8), (8, 1.8)], 0xE6BE5C, 1.1, s)
        // Glitter where they have been, and presents that land in the snow.
        trail(0xFFDF8A, for: time, low: -8)
        for (x, t, hex) in [(-122, 3.0, 0x2F9E5B), (-52, 3.9, 0xE0453B), (118, 5.6, 0x4A8FE0)] as [(CGFloat, Double, UInt32)] {
            let gift = group(x, -26); gift.opacity = 0; let b = -ground(x)
            fill(box(-4.4, -8, 8.8, 8.4, 1), hex, gift); fill(box(-0.9, -8, 1.8, 8.4), 0xFFF1CF, gift); fill(oval(-2, -9.2, 3.8, 2.4), 0xFFF1CF, gift); fill(oval(2, -9.2, 3.8, 2.4), 0xFFF1CF, gift)
            move(gift, "opacity", [0, 1], at: t, for: 0.1); move(gift, "position.y", [-26, b, b - 6, b, b - 2, b], at: t, for: 1.1, times: [0, 0.42, 0.62, 0.8, 0.9, 1], .into); move(gift, "transform.rotation.z", [-0.5, 0.1, -0.06, 0], at: t, for: 1.1)
        }
        return time + 5
    }
    private func trail(_ hex: UInt32, for time: Double, low: CGFloat) {
        for i in 0..<26 {
            let k = CGFloat(i) / 25, x = -165 + k * 330, dip = 1 - abs(x) / 165
            let s = fill(Shapes.star(.zero, .random(in: 1...2.2)), i % 3 == 0 ? 0xFFFFFF : hex, stage, glow: 1.5); s.position = P(x: x, y: -37 + (37 + low) * dip * dip * (3 - 2 * dip) + .random(in: -4...4)); s.opacity = 0
            move(s, "opacity", [0, 1, 0.4, 0], at: time * (0.27 + 0.5 * Double(k)), for: 1.8)
        }
    }

    func penguins() -> Double {
        let time = 6.4
        for i in 0..<3 {
            let g = group(); g.opacity = 1; let late = Double(i) * 0.62
            ride(g, at: late, for: time, jumps: [(-134, -92, CGFloat(7 - i)), (100, 146, CGFloat(8 - i))])
            let p = group(scale: i == 2 ? 0.74 : 1.02, in: g)
            // On their bellies, flippers out.
            fill(oval(0, -4, 17, 8), 0x4F6BA3, p); fill(oval(1.4, -2.6, 13, 4.6), 0xF7F9FC, p); fill(oval(8, -6.6, 7.4, 6.8), 0x4F6BA3, p); fill(oval(9.6, -6, 4, 4), 0xF7F9FC, p)
            fill(poly([(11, -6.8), (14.8, -5.6), (11, -4.8)]), 0xF6A02D, p); fill(oval(9.4, -7.6, 1.2, 1.3), 0x141A26, p)
            let w = group(1, -6.6, in: p); fill(oval(-3.6, -1.6, 8, 2.8), 0x6B87BE, w); move(w, "transform.rotation.z", [0.2, 0.75, 0.2], at: late, for: 0.4, repeats: time / 0.4)
            for y in [-4.6, -2.8] as [CGFloat] { line([(-8, y), (-11, y - 0.6)], 0xF6A02D, 1.6, p) }
            for _ in 0..<4 { puff(-8, -1, 0xFFFFFF, in: p, at: late + .random(in: 0...0.4), times: time / 0.5, to: (.random(in: -16 ... -7), .random(in: -7 ... -2)), for: 0.5, size: 2.2) }
        }
        return time + 1.3
    }

    // MARK: New Year

    /// The digits of the new year run through the city, with sparklers.
    func digits() -> Double {
        let time = 8.4, now = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: Date()), year = String(now.year! + (now.month! == 12 ? 1 : 0))
        for (i, ch) in year.enumerated() {
            let g = group(); ride(g, at: Double(year.count - 1 - i) * 0.28, for: time, tilts: 0)
            let b = group(in: g), hex: UInt32 = [0xFFD46B, 0xFF8A7A, 0x7CC7FF, 0x8FE0B0][i % 4], hop = 0.42
            legs(g, [-1.8, 1.8], -4, 3.8, 0xFFFFFF, 1.4, step: hop, for: time, swing: 0.7)
            move(b, "position.y", [0, -2.6, 0], at: Double(i) * 0.07, for: hop / 2 * 2, repeats: time / hop); move(b, "transform.rotation.z", [-0.08, 0.08, -0.08], at: 0, for: hop * 2, repeats: time / hop / 2)
            let t = text(String(ch), 17, hex, in: b); t.position = P(x: 0, y: -10.6)
            line([(4.4, -8), (8, -12.4)], 0xFFFFFF, 0.9, b)
            let s = group(8.6, -13.4, in: b); fill(oval(0, 0, 2, 2), 0xFFF6CF, s, glow: 3)
            for k in 0..<7 { let a = CGFloat(k) * 2 * .pi / 7; line([(cos(a) * 1.6, sin(a) * 1.6), (cos(a) * 4, sin(a) * 4)], 0xFFE9A8, 0.7, s) }
            move(s, "transform", [NSValue(caTransform3D: CATransform3DMakeScale(0.7, 0.7, 1)), NSValue(caTransform3D: CATransform3DRotate(CATransform3DMakeScale(1.2, 1.2, 1), 0.5, 0, 0, 1)), NSValue(caTransform3D: CATransform3DMakeScale(0.7, 0.7, 1))], at: 0, for: 0.24, repeats: time / 0.24)
        }
        return time + 1
    }
    func plane() -> Double {
        let time = 9.4, g = group(); fly(g, for: time, low: -9.5)
        let year = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: Date()), n = year.year! + (year.month! == 12 ? 1 : 0)
        let b = group(-12, 0, in: g), words = text("HAPPY \(n)", 8, 0x2A2F55, in: b); let w = words.bounds.width + 9
        words.position = P(x: -w / 2 - 6, y: 0); words.removeFromSuperlayer()
        line([(0, 0), (-6, 0)], 0xFFFFFF, 0.6, b)
        func flag(_ k: CGFloat) -> CGPath { path { p in p.move(to: P(x: -6, y: -5)); p.addCurve(to: P(x: -6 - w, y: -5), control1: P(x: -6 - w * 0.33, y: -5 - k), control2: P(x: -6 - w * 0.66, y: -5 + k)); p.addLine(to: P(x: -3 - w, y: 0)); p.addLine(to: P(x: -6 - w, y: 5)); p.addCurve(to: P(x: -6, y: 5), control1: P(x: -6 - w * 0.66, y: 5 + k), control2: P(x: -6 - w * 0.33, y: 5 - k)); p.closeSubpath() } }
        let f = fill(flag(1.6), 0xFFF3CF, b); move(f, "path", [flag(1.6), flag(-1.6), flag(1.6)], at: 0, for: 0.8, repeats: time / 0.8); b.addSublayer(words)
        // A little red propeller plane.
        fill(poly([(-11, -1), (-13.4, -6), (-10, -6), (-6.4, -1.6)]), 0xC92F2A, g); fill(oval(0, 0, 22, 6.6), 0xE4433B, g); fill(box(-4, 0.4, 9, 2, 1), 0xFFFFFF, g); fill(path { p in p.addArc(center: P(x: 1, y: -2.4), radius: 2.8, startAngle: .pi, endAngle: 0, clockwise: false); p.closeSubpath() }, 0xBFE6FA, g)
        let prop = fill(box(-0.6, -5, 1.2, 10, 0.6), 0xF0E3C4, group(11.4, 0, in: g)); move(prop, "transform.scale.y", [1, 0.1, 1], at: 0, for: 0.12, .linear, repeats: time / 0.12)
        return time
    }
    func volley(_ n: Int) -> Double {
        let colors: [UInt32] = [0xFFD46B, 0x7CC7FF, 0xFF8A7A, 0xB8A5FF, 0x8FE0B0, 0xFF9DC2]
        for i in 0..<n {
            // High beside the notch, low under it.
            let isLow = i % 4 == 3, side: CGFloat = i % 2 == 0 ? -1 : 1
            burst(isLow ? .random(in: -70...70) : side * .random(in: 108...150), isLow ? -10 : .random(in: -38 ... -22), colors[i % 6], isLow ? 7 : .random(in: 10...14), at: 0.5 + Double(i) * 0.42)
        }
        return Double(n) * 0.42 + 2
    }
    func champagne() -> Double {
        let g = group(-128, 24), y = 0.6 - ground(-128)
        move(g, "position.y", [26, y - 2, y], at: 0, for: 0.7, times: [0, 0.7, 1], .out); move(g, "transform.rotation.z", [0, 0.5, 0.42, 0.55, 0.38, 0.45], at: 0.7, for: 1.2)
        fill(path { p in p.move(to: P(x: -4, y: 0)); p.addLine(to: P(x: -4, y: -10)); p.addCurve(to: P(x: -1.7, y: -16), control1: P(x: -4, y: -13), control2: P(x: -1.7, y: -13)); p.addLine(to: P(x: -1.7, y: -21)); p.addLine(to: P(x: 1.7, y: -21)); p.addLine(to: P(x: 1.7, y: -16)); p.addCurve(to: P(x: 4, y: -10), control1: P(x: 1.7, y: -13), control2: P(x: 4, y: -13)); p.addLine(to: P(x: 4, y: 0)); p.closeSubpath() }, 0x2F8F58, g)
        fill(box(-2, -21.6, 4, 5.4, 0.8), 0xF2CE7A, g); fill(box(-4, -8.6, 8, 5.4), 0xFFF3CF, g); fill(Shapes.star(P(x: 0, y: -5.9), 2), 0xE9A93C, g)
        let from = P(x: -118, y: y - 19), pop = 2.0
        let cork = fill(box(-1.6, -2, 3.2, 4, 0.8), 0xD9B07A, stage); cork.opacity = 0
        move(cork, "opacity", [0, 1], at: pop, for: 0.02); move(cork, "position", [NSValue(point: from), at(-40, -12), at(40, -8), at(126, -32), at(150, -5), at(158, -9), at(164, -4)], at: pop, for: 1.7, times: [0, 0.18, 0.34, 0.55, 0.8, 0.9, 1], .linear); move(cork, "transform.rotation.z", [0, 14.0], at: pop, for: 1.7, .out)
        for i in 0..<34 {
            let r = CGFloat.random(in: 1.4...3), b = fill(oval(0, 0, r, r), i % 3 == 0 ? 0xFFFFFF : 0xFFE29A, stage); b.position = from; b.opacity = 0; let t = pop + Double(i) * 0.05, x = from.x + .random(in: 8...74)
            move(b, "opacity", [0, 1, 0.9, 0], at: t, for: 0.95, times: [0, 0.05, 0.7, 1]); move(b, "position", [NSValue(point: from), at((from.x + x) / 2, from.y - .random(in: 5...14)), at(x, -3)], at: t, for: 0.95, .linear)
        }
        let colors: [UInt32] = [0xFFD46B, 0xFFFFFF, 0x7CC7FF, 0xFF8A7A, 0xB8A5FF]
        for i in 0..<46 {
            let s = fill(i % 5 == 0 ? oval(0, 0, 2.4, 2.4) : box(-1, -1.6, 2, 3.2, 0.5), colors[i % 5], stage), x0 = i % 2 == 0 ? CGFloat(-104) : 124, x = x0 + .random(in: -52...44), t = pop + 0.35 + .random(in: 0...0.4), d = Double.random(in: 2.6...4.4)
            s.position = P(x: x0, y: 6); move(s, "position", [at(x0, 6), at(x, .random(in: -46 ... -22)), at(x + .random(in: -8...8), 5)], at: t, for: d, times: [0, 0.16, 1], .out); move(s, "transform.rotation.z", [0, Double.random(in: -9...9)], at: t, for: d, .linear)
        }
        move(g, "position.y", [y, 30], at: 6.4, for: 0.6, .into)
        return 7
    }

    // MARK: Valentine's Day

    func cupid() -> Double {
        let hx: CGFloat = 126, hy: CGFloat = -26, hit = 3.7
        let heart = group(hx, hy), h = fill(Shapes.heart(CGRect(x: -10, y: -9.4, width: 20, height: 18.6)), 0xF0435E, heart, glow: 5); fill(oval(-4.4, -4.4, 4, 2.8), 0xFFB3C0, heart); _ = h
        pop(heart, at: 0.4); move(heart, "transform.scale", [1, 1.1, 1, 1.07, 1], at: 1, for: 1, repeats: 2.6)
        let g = group(); move(g, "position", [at(-220, -50), at(-150, -34), at(-128, -24), at(-126, -27), at(-126, -24), at(-150, -34), at(-230, -56)], at: 0, for: 8, times: [0, 0.12, 0.22, 0.34, 0.6, 0.78, 1], smooth: true)
        let b = group(in: g); move(b, "position.y", [0, -1.8, 0], at: 0, for: 1, repeats: 8)
        for (far, k) in [(true, 0.8), (false, 1.0)] as [(Bool, CGFloat)] { let w = group(-1.6, -3, in: b); fill(oval(-4.6 * k, -2.6, 9 * k, 4.4), far ? 0xD9D2E8 : 0xFFFFFF, w); fill(oval(-4 * k, 0, 6.6 * k, 3), far ? 0xD9D2E8 : 0xFFFFFF, w); move(w, "transform.rotation.z", [0.4, -0.5, 0.4], at: 0, for: 0.34, repeats: 24) }
        line([(-0.6, 3), (-3.6, 6), (-6, 5.4)], 0xF3C09C, 2.2, b); fill(oval(0, 0, 6, 7.6), 0xF3C09C, b); fill(path { p in p.addArc(center: P(x: -0.4, y: 2), radius: 3.6, startAngle: 0, endAngle: .pi, clockwise: false); p.closeSubpath() }, 0xFFFFFF, b)
        fill(oval(1.2, -6, 6, 6), 0xF7CDAC, b); for (x, y) in [(-1.4, -7), (0, -9), (2.2, -9.2)] as [(CGFloat, CGFloat)] { fill(oval(x, y, 3, 3), 0xE9A93C, b) }; fill(oval(2.8, -6.2, 0.9, 1), 0x3A2318, b); fill(oval(2, -4.6, 1.6, 1), 0xF59A9A, b)
        let bow = group(6, -1, in: b); line([(-5, 0), (0, 0)], 0xF3C09C, 1.9, bow); stroke(path { p in p.move(to: P(x: 0, y: -7)); p.addQuadCurve(to: P(x: 0, y: 7), control: P(x: 8, y: 0)) }, 0xE9BE5A, 1.6, bow)
        func string(_ x: CGFloat) -> CGPath { path { p in p.move(to: P(x: 0, y: -7)); p.addLine(to: P(x: x, y: 0)); p.addLine(to: P(x: 0, y: 7)) } }
        let s = stroke(string(0), 0xFFFFFF, 0.7, bow); move(s, "path", [string(0), string(-6), string(-6), string(1), string(0)], at: 2.0, for: 1.3, times: [0, 0.5, 0.88, 0.92, 1])
        let shaft = group(-118, -26); shaft.opacity = 0; line([(-7, 0), (9, 0)], 0xFFF1DC, 1.2, shaft); let tip = fill(Shapes.heart(CGRect(x: -2.6, y: -2.6, width: 5.2, height: 5)), 0xFF7E93, group(10, 0, in: shaft)); tip.transform = CATransform3DMakeRotation(-.pi / 2, 0, 0, 1)
        for d in [-1, 1] as [CGFloat] { line([(-6, 0), (-8.4, d * 2.2)], 0xFF9DAE, 1.1, shaft) }
        move(shaft, "opacity", [0, 1], at: 2.1, for: 0.2); move(shaft, "position", [at(-119, -26), at(-125, -26), at(-125, -26), at(0, -8), at(hx - 5, hy)], at: 2.1, for: hit - 2.1, times: [0, 0.4, 0.64, 0.82, 1], .linear); move(shaft, "transform.rotation.z", [0, 0, 0.2, 0, -0.2], at: 2.1, for: hit - 2.1, times: [0, 0.62, 0.68, 0.82, 0.95], .linear)
        move(heart, "transform.scale", [1, 1.45, 0], at: hit, for: 0.42, times: [0, 0.55, 1]); move(shaft, "opacity", [1, 0], at: hit + 0.1, for: 0.2)
        for i in 0..<22 {
            let k = CGFloat.random(in: 3.4...7), m = fill(Shapes.heart(CGRect(x: -k / 2, y: -k / 2, width: k, height: k * 0.93)), [0xF0435E, 0xFF9DAE, 0xFFC9D2][i % 3], stage), a = CGFloat(i) * 2 * .pi / 22, r = CGFloat.random(in: 14...34); m.position = P(x: hx, y: hy); m.opacity = 0
            move(m, "opacity", [0, 1, 1, 0], at: hit + 0.15, for: 2.4, times: [0, 0.03, 0.6, 1]); move(m, "position", [at(hx, hy), at(hx + cos(a) * r, hy + sin(a) * r * 0.7), at(hx + cos(a) * r * 1.2, hy + sin(a) * r * 0.7 + 14)], at: hit + 0.15, for: 2.4, times: [0, 0.3, 1], .out)
        }
        return 8
    }
    func letter() -> Double {
        let time = 8.0, g = group()
        let route = [(-far, -20), (-150, -26), (-118, -12), (-100, -24), (-60, -9), (0, -10), (60, -9), (104, -20), (128, -30), (140, -17), (170, -25), (far, -22)] as [(CGFloat, CGFloat)]
        move(g, "position", route.map { at($0.0, $0.1) }, at: 0, for: time, smooth: true); move(g, "transform.rotation.z", [0.1, -0.12, 0.12, -0.1, 0.1], at: 0, for: 1.6, repeats: time / 1.6)
        for d in [-1, 1] as [CGFloat] { let w = group(d * 6, -2, in: g); fill(oval(d * 4, -2, 8, 4), 0xFFFFFF, w); fill(oval(d * 3, 0.6, 5.6, 2.8), 0xE8DDF0, w); move(w, "transform.rotation.z", [d * -0.5, d * 0.5, d * -0.5], at: 0, for: 0.4, repeats: time / 0.4) }
        fill(box(-7, -5, 14, 10, 1.2), 0xFFF1E4, g); line([(-6.6, -4.6), (0, 0.6), (6.6, -4.6)], 0xE3B7A8, 1, g); fill(Shapes.heart(CGRect(x: -2.4, y: -2, width: 4.8, height: 4.5)), 0xF0435E, g)
        for i in 0..<18 {
            let n = 1 + CGFloat(i) / 17 * 9, a = route[Int(n)], b = route[min(11, Int(n) + 1)], f = n - floor(n), k = CGFloat.random(in: 2.6...4.4)
            let m = fill(Shapes.heart(CGRect(x: -k / 2, y: -k / 2, width: k, height: k * 0.93)), i % 2 == 0 ? 0xFF7E93 : 0xFFC9D2, stage); m.position = P(x: a.0 + (b.0 - a.0) * f, y: a.1 + (b.1 - a.1) * f); m.opacity = 0; move(m, "opacity", [0, 1, 0], at: time * Double(n) / 11 + 0.15, for: 1.7)
        }
        return time
    }
    func tandem() -> Double {
        let time = 9.6, g = group(); ride(g, for: time); let b = group(scale: 0.92, in: g), turn = 0.8
        for x in [-9.4, 9.4] as [CGFloat] { let w = group(x, -4.2, in: b); stroke(oval(0, 0, 8.2, 8.2), 0xF6E7DE, 1.2, w); for i in 0..<3 { let a = CGFloat(i) * .pi / 3; line([(-cos(a) * 3.6, -sin(a) * 3.6), (cos(a) * 3.6, sin(a) * 3.6)], 0xC8AFA6, 0.5, w) }; move(w, "transform.rotation.z", [0, 2 * Double.pi], at: 0, for: turn, .linear, repeats: time / turn) }
        line([(-9.4, -4.2), (-5.4, -9), (3.4, -9), (0, -4), (-9.4, -4.2)], 0x39B8A8, 1.3, b); line([(-5.4, -9), (0, -4)], 0x39B8A8, 1.3, b); line([(3.4, -9), (7.2, -9.4), (9.4, -4.2)], 0x39B8A8, 1.3, b); line([(7, -9.4), (6.6, -12), (8, -12.2)], 0xF6E7DE, 1, b)
        for (x, coat, hair) in [(-5.6, 0x4A8FE0, 0x4A3224), (3, 0xF0567A, 0xB8602E)] as [(CGFloat, UInt32, UInt32)] {
            let r = group(x, 0, in: b); move(r, "position.y", [0, -0.6, 0], at: 0, for: turn / 2, repeats: time / turn * 2)
            for s in [0, 0.5] { let l = group(0, -9.4, in: r); line([(0, 0), (2.6, 2.4), (1.4, 5.6)], 0x2D3550, 1.6, l); move(l, "transform.rotation.z", s == 0 ? [0.35, -0.3, 0.35] : [-0.3, 0.35, -0.3], at: 0, for: turn, repeats: time / turn) }
            line([(0, -10), (0.8, -14.4)], coat, 4, r); line([(0.8, -14), (4, -12.4)], coat, 1.5, r); fill(oval(1.4, -17.6, 4.4, 4.4), 0xF0C39E, r); fill(path { p in p.addArc(center: P(x: 1.2, y: -18), radius: 2.5, startAngle: .pi * 0.8, endAngle: -.pi * 0.1, clockwise: false); p.closeSubpath() }, hair, r)
        }
        let balloon = group(-8, -9, in: b); move(balloon, "transform.rotation.z", [-0.5, -0.8, -0.5], at: 0, for: 1.4, repeats: time / 1.4); line([(0, 0), (0, -11)], 0xFFFFFF, 0.5, balloon); fill(Shapes.heart(CGRect(x: -4.4, y: -19, width: 8.8, height: 8.2)), 0xFF5C7C, balloon, glow: 2)
        return time
    }

    // MARK: Ramadan and Eid

    private func camel(_ l: CALayer, _ blanket: UInt32, load: Bool, for time: Double) {
        let hide: UInt32 = 0xD0A060; legs(l, [-4.6, -3.2, 4, 5.4], -8.4, 8.2, 0xA97C45, 1.5, step: 0.9, for: time, swing: 0.34)
        let b = group(in: l); move(b, "transform.rotation.z", [-0.03, 0.03, -0.03], at: 0, for: 0.9, repeats: time / 0.9)
        fill(oval(0, -10, 15, 6.4), hide, b); fill(path { p in p.move(to: P(x: -5.4, y: -11)); p.addQuadCurve(to: P(x: 4.4, y: -11), control: P(x: -0.6, y: -22)); p.closeSubpath() }, hide, b)
        stroke(path { p in p.move(to: P(x: 6, y: -10)); p.addCurve(to: P(x: 11.4, y: -17), control1: P(x: 11.6, y: -7), control2: P(x: 10, y: -12)) }, hide, 2.7, b); fill(oval(13.2, -17.4, 5.8, 3.3), hide, b); fill(oval(12.8, -18, 0.8, 0.8), 0x2B1C10, b); line([(11, -18.6), (10.4, -20)], hide, 1, b); line([(-7.2, -11), (-8.8, -7.4)], 0xA97C45, 0.9, b)
        fill(path { p in p.move(to: P(x: -4.4, y: -13)); p.addQuadCurve(to: P(x: 3.4, y: -13), control: P(x: -0.6, y: -19.4)); p.addLine(to: P(x: 4, y: -7.6)); p.addLine(to: P(x: -4.8, y: -7.6)); p.closeSubpath() }, blanket, b); line([(-4.6, -9), (3.8, -9)], 0xFFE08F, 0.9, b)
        if load { fill(box(-6, -13, 4.4, 4.6, 1.4), 0x8A5836, b); fill(box(1.4, -13, 4.4, 4.6, 1.4), 0x8A5836, b) }
    }
    func caravan() -> Double {
        let time = 15.0
        for (i, hex) in ([0xC2493D, 0x2F8F93, 0x7A4FC0] as [UInt32]).enumerated() { let g = group(); ride(g, at: 0.5 + Double(i) * 0.62, for: time, tilts: 0.5); camel(group(scale: 1.04, in: g), hex, load: i == 1, for: time + 2) }
        let lead = group(); ride(lead, for: time, tilts: 0); let p = person(group(scale: 1.15, in: lead), coat: 0xF1E8DC, trousers: 0x6B442C, hat: 0xC2493D, robe: true, step: 0.6, for: time)
        let lamp = group(3.6, 1, in: p.arm); fill(box(-1.2, 0, 2.4, 3.4, 0.8), 0xFFD27A, lamp, glow: 5)
        return time + 1.8
    }
    /// The drummer who wakes everyone before dawn.
    func drummer() -> Double {
        let time = 12.0, g = group(); ride(g, for: time, tilts: 0); let m = group(scale: 1.3, in: g)
        let p = person(m, coat: 0x39A79B, trousers: 0xF1E8DC, hat: 0xE0453B, robe: true, step: 0.56, for: time)
        fill(oval(3.6, -6.2, 4.6, 5.4), 0xB3632E, p.body); fill(oval(4.7, -6.2, 2.4, 5), 0xFFF1DC, p.body)
        line([(3.4, 1), (4.6, 2.4)], 0xD9B07A, 1, p.arm); move(p.arm, "transform.rotation.z", [-0.9, 0.05, -0.9], at: 0, for: 0.28, .into, repeats: time / 0.28)
        line([(-1.6, -8.6), (-4.4, -11), (-4.4, -16)], 0xD9B07A, 0.9, p.body); let lamp = group(-4.4, -16, scale: 0.6, in: p.body); lantern(lamp, 0xF2A33C); move(lamp, "transform.rotation.z", [0.2, -0.2, 0.2], at: 0, for: 1.1, repeats: time / 1.1)
        // Rings of sound, and children behind him.
        for i in 0..<3 { let r = stroke(path { $0.addArc(center: P(x: 6, y: -6), radius: 5, startAngle: -0.7, endAngle: 0.7, clockwise: false) }, 0xFFE08F, 0.9, m); move(r, "opacity", [0, 1, 0], at: Double(i) * 0.28, for: 0.84, repeats: time / 0.84); move(r, "transform.translation.x", [0, 7], at: Double(i) * 0.28, for: 0.84, .linear, repeats: time / 0.84) }
        for (i, hex) in ([0xE8597B, 0x7A6BE0] as [UInt32]).enumerated() { let k = group(); ride(k, at: 0.42 + Double(i) * 0.3, for: time, tilts: 0); person(group(scale: 0.88, in: k), coat: hex, step: 0.42, for: time) }
        return time + 0.8
    }
    /// Sky lanterns on a night in Ramadan, balloons on a feast day.
    func float(lanterns: Bool) -> Double {
        let colors: [UInt32] = lanterns ? [0xFFB04D, 0xFFC36B, 0xFF9A4D] : [0xF0567A, 0xFFD46B, 0x4AB8E8, 0x8FD67A, 0xB08BE8]
        for i in 0..<13 {
            let side: CGFloat = i % 2 == 0 ? -1 : 1, x = i % 3 == 2 ? CGFloat.random(in: -84...84) : side * CGFloat.random(in: 100...156), g = group(x, 20), t = Double(i) * 0.42, d = Double.random(in: 5.4...7.4), b = group(scale: .random(in: 0.7...1.05), in: g)
            move(g, "position", [at(x, 18), at(x + 7, -8), at(x - 5, -36), at(x + 5, -72)], at: t, for: d, .linear); move(b, "transform.rotation.z", [-0.1, 0.1, -0.1], at: t, for: 1.8, repeats: d / 1.8)
            if lanterns { fill(path { p in p.move(to: P(x: -3, y: 0)); p.addLine(to: P(x: -4.4, y: -8)); p.addQuadCurve(to: P(x: 4.4, y: -8), control: P(x: 0, y: -13)); p.addLine(to: P(x: 3, y: 0)); p.closeSubpath() }, colors[i % 3], b, glow: 5); fill(oval(0, -2.4, 3.4, 4), 0xFFF3C4, b) }
            else { stroke(path { p in p.move(to: P(x: 0, y: -1)); p.addQuadCurve(to: P(x: 0.6, y: 9), control: P(x: -2, y: 4)) }, 0xFFFFFF, 0.5, b); fill(oval(0, -6, 8.6, 10), colors[i % 5], b); fill(poly([(-1.2, -0.2), (1.2, -0.2), (0, -1.6)]), colors[i % 5], b); fill(oval(-1.8, -8, 2, 2.8), 0xFFFFFF, b, alpha: 0.6) }
        }
        return 12
    }
    func kite() -> Double {
        let time = 9.0
        for (i, hex) in ([0xFFD46B, 0xFF7E93] as [UInt32]).enumerated() {
            let g = group(); ride(g, at: Double(i) * 0.8, for: time, tilts: 0); let k = group(scale: 1.1, in: g), p = person(k, coat: [0xE8597B, 0x4A8FE0][i], step: 0.36, for: time)
            p.arm.transform = CATransform3DMakeRotation(-2.5, 0, 0, 1)
            let kx: CGFloat = -21, ky: CGFloat = -21 + CGFloat(i) * 3; let s = group(in: k); line([(-2.6, -10.6), (kx + 1, ky)], 0xFFFFFF, 0.5, s)
            let f = group(kx, ky, in: s); move(s, "transform.rotation.z", [0.06, -0.06, 0.06], at: 0, for: 1.2, repeats: time / 1.2)
            fill(poly([(0, -6), (4.4, 0), (0, 6), (-4.4, 0)]), hex, f); fill(poly([(0, -6), (4.4, 0), (0, 0)]), 0xFFFFFF, f, alpha: 0.45); line([(0, -6), (0, 6)], 0xFFFFFF, 0.5, f)
            func tail(_ d: CGFloat) -> CGPath { path { p in p.move(to: P(x: 0, y: 6)); p.addCurve(to: P(x: -13, y: 9), control1: P(x: -4, y: 6 + d), control2: P(x: -8, y: 11 - d)) } }
            let t = stroke(tail(4), hex, 1.1, f); move(t, "path", [tail(4), tail(-3), tail(4)], at: 0, for: 0.5, repeats: time / 0.5)
        }
        return time + 0.8
    }

    // MARK: Easter

    func bunny(_ colors: [UInt32], band: UInt32) -> Double {
        let hop = 0.5, count = 17, stride = 2 * far / CGFloat(count), time = hop * Double(count)
        func when(_ x: CGFloat) -> Double { Double((x + far) / stride) * hop }
        for (i, x) in ([-138, -106, 104, 134] as [CGFloat]).enumerated() {
            let e = stand(x), s = group(scale: 0.86, in: e); pop(e, at: when(x) + 0.25)
            guard i == 3 else { egg(s, colors[i], band); continue }
            // The last one hatches.
            let t = when(x) + 2.4, zig = path { p in p.move(to: P(x: -10, y: 4)); p.addLine(to: P(x: -10, y: -6)); for i in 0...6 { p.addLine(to: P(x: -6 + CGFloat(i) * 2, y: i % 2 == 0 ? -5 : -7.6)) }; p.addLine(to: P(x: 10, y: -6)); p.addLine(to: P(x: 10, y: 4)); p.closeSubpath() }
            let chick = group(0, 1.5, in: s); self.chick(chick); move(chick, "position.y", [1.5, -7.5, -5.4, -6.2], at: t + 0.7, for: 0.7, times: [0, 0.5, 0.78, 1], .out); move(chick, "transform.rotation.z", [0, 0.16, -0.16, 0.12, 0], at: t + 1.6, for: 1.6, repeats: 2)
            let bottom = group(in: s), top = group(in: s); egg(bottom, colors[3], band, clip: eggShape.intersection(zig)); egg(top, colors[3], band, clip: eggShape.subtracting(zig))
            move(s, "transform.rotation.z", [0, 0.2, -0.2, 0.16, -0.16, 0], at: t - 0.8, for: 0.7, repeats: 2); move(top, "position", [at(0, 0), at(6, -12), at(15, 5)], at: t + 0.65, for: 0.7, .linear); move(top, "transform.rotation.z", [0, 2.4], at: t + 0.65, for: 0.7, .out)
        }
        let b = group(); var pts = [at(-far, 0)], times = [0.0]
        for i in 0..<count { let x = -far + CGFloat(i) * stride, t = Double(i), n = Double(count); func y(_ x: CGFloat) -> CGFloat { 0.6 - ground(x) }; pts += [at(x + stride * 0.12, y(x)), at(x + stride * 0.56, y(x) - 9), at(x + stride, y(x + stride))]; times += [(t + 0.3) / n, (t + 0.65) / n, (t + 1) / n] }
        move(b, "position", pts, at: 0, for: time, times: times, .linear)
        let body = group(scale: 0.84, in: b), k = group(in: body); move(k, "transform.scale.y", [0.88, 1.1, 1, 0.88], at: 0, for: hop, times: [0, 0.5, 0.8, 1], repeats: Double(count)); move(k, "transform.rotation.z", [0, -0.2, 0.16, 0], at: 0, for: hop, repeats: Double(count))
        let fur: UInt32 = 0xF6EFE7, dim: UInt32 = 0xDDD0C4
        for (x, isFar) in [(4.4, true), (6.6, false)] as [(CGFloat, Bool)] { let ear = group(x, -20, in: k); fill(oval(0, -6, 4.2, 13), isFar ? dim : fur, ear); if !isFar { fill(oval(0.2, -5.6, 1.9, 9), 0xF2A9A6, ear) }; move(ear, "transform.rotation.z", [-0.15, -0.65, -0.3, -0.15], at: 0, for: hop, repeats: Double(count)) }
        fill(oval(-10.4, -8.6, 6, 6), 0xFFFFFF, k); fill(oval(-1.4, -8.6, 18, 13.6), fur, k); fill(oval(-4, -6.4, 11, 9.6), dim, k, alpha: 0.55); fill(box(-9, -3, 11, 3.6, 1.8), fur, k); fill(box(4.4, -6.4, 3.6, 6.8, 1.8), fur, k)
        fill(oval(7.6, -16, 11.6, 10.2), fur, k); fill(oval(9.6, -16.8, 1.9, 2.4), 0x2B1C16, k); fill(oval(10, -17.4, 0.7, 0.7), 0xFFFFFF, k); fill(oval(13.2, -15.4, 1.9, 1.5), 0xE98B88, k); fill(oval(8.6, -13.6, 2.6, 1.6), 0xF7C3BE, k)
        return time + 5
    }
    private func chick(_ l: CALayer) {
        fill(oval(0, -4.6, 8.6, 9), 0xFFD84F, l); for x in [-1.7, 1.9] as [CGFloat] { fill(oval(x, -6, 1.3, 1.5), 0x2A1D10, l) }
        fill(poly([(-1.1, -4.6), (1.3, -4.6), (0.1, -3)]), 0xF08A2E, l); line([(0, -9), (-1, -11)], 0xFFD84F, 1.1, l); line([(0, -9), (1.2, -10.8)], 0xFFD84F, 1.1, l)
    }
    func hen() -> Double {
        let time = 12.0, h = group(); ride(h, for: time, tilts: 0); let b = group(in: h)
        legs(b, [-1.4, 1.6], -4, 4, 0xF08A2E, 1.2, step: 0.44, for: time)
        let k = group(in: b); move(k, "transform.rotation.z", [-0.05, 0.05, -0.05], at: 0, for: 0.44, repeats: time / 0.44)
        fill(path { p in p.move(to: P(x: -10, y: -14)); p.addCurve(to: P(x: 2, y: -3), control1: P(x: -10, y: -5), control2: P(x: -4, y: -3)); p.addCurve(to: P(x: 6.6, y: -15), control1: P(x: 8.6, y: -3), control2: P(x: 9, y: -11)); p.addQuadCurve(to: P(x: 1, y: -10.6), control: P(x: 4, y: -10)); p.addQuadCurve(to: P(x: -10, y: -14), control: P(x: -6, y: -10)); p.closeSubpath() }, 0xFFF7EC, k)
        fill(oval(-0.6, -7.6, 7, 4.6), 0xE8D6C0, k); let head = group(5.4, -14, in: k); move(head, "position.x", [5.4, 7.2, 5.4], at: 0, for: 0.44, repeats: time / 0.44)
        for x in [-1.8, 0, 1.6] as [CGFloat] { fill(oval(x, -3.6, 2.4, 3), 0xE0453B, head) }; fill(oval(0, 0, 6, 6.6), 0xFFF7EC, head); fill(poly([(2.6, -1), (6, 0.2), (2.6, 1.2)]), 0xF6A02D, head); fill(oval(1.2, -0.8, 1.1, 1.2), 0x2A1D10, head); fill(oval(2.6, 2.6, 1.8, 2.6), 0xE0453B, head)
        for i in 0..<4 { let g = group(); ride(g, at: 0.42 + Double(i) * 0.24, for: time, tilts: 0); let c = group(scale: i == 3 ? 0.5 : 0.62, in: g); chick(c); move(c, "position.y", [0, -3, 0], at: Double(i) * 0.1, for: 0.32, repeats: time / 0.32) }
        return time + 1.6
    }
    func bee() -> Double {
        let time = 9.0, g = group()
        let route = [(-far, -14), (-160, -16), (-132, -8), (-118, -20), (-134, -26), (-140, -14), (-96, -9), (-30, -12), (20, -8), (80, -12), (112, -9), (134, -20), (118, -27), (106, -17), (150, -13), (far, -20)] as [(CGFloat, CGFloat)]
        move(g, "position", route.map { at($0.0, $0.1) }, at: 0, for: time, smooth: true)
        let b = group(in: g); move(b, "position.y", [0, -1.4, 0], at: 0, for: 0.4, repeats: time / 0.4)
        for (x, a) in [(-1.4, -0.35), (1.2, 0.2)] as [(CGFloat, CGFloat)] { let w = group(x, -2.6, in: b); w.setAffineTransform(.init(rotationAngle: a)); let v = fill(oval(0, -3.4, 4, 7), 0xDFF3FF, w, alpha: 0.85); move(v, "transform.scale.y", [1, 0.35, 1], at: 0, for: 0.1, .linear, repeats: time / 0.1) }
        fill(oval(0, 0, 11, 7.6), 0xFFC93C, b); for x in [-2.4, 0.8] as [CGFloat] { fill(box(x - 0.9, -3.4, 1.8, 6.8, 0.9), 0x33261A, b) }; fill(oval(5, -0.6, 5, 5), 0x33261A, b); fill(oval(6, -1.2, 1.4, 1.6), 0xFFFFFF, b); line([(5.4, -3), (7.4, -5.4)], 0x8A7560, 0.7, b)
        for i in 0..<40 {
            let n = 1 + CGFloat(i) / 39 * 13, a = route[Int(n)], z = route[min(15, Int(n) + 1)], f = n - floor(n), d = fill(oval(0, 0, 1.2, 1.2), 0xFFF1C9, stage); d.position = P(x: a.0 + (z.0 - a.0) * f, y: a.1 + (z.1 - a.1) * f); d.opacity = 0
            move(d, "opacity", [0, 0.9, 0], at: time * Double(n) / 15 + 0.2, for: 1.5)
        }
        return time
    }
    /// Two red eggs meet, and one cracks: the Easter game.
    func eggTap() -> Double {
        let x: CGFloat = 120, y = 0.6 - ground(x), hit = 3.6
        for (i, from) in ([-far, far] as [CGFloat]).enumerated() {
            let isWinner = i == 0, side: CGFloat = isWinner ? -1 : 1, d = isWinner ? hit : 1.9, stop = x + side * 6.6, g = group(from, y - 6), r = group(in: g), e = group(0, 6, in: r)
            egg(e, isWinner ? 0xD9402F : 0xC43A32, isWinner ? 0xF2CE7A : 0xFFF1D0)
            let begin = hit - d, turns = Double((stop - from) / 36) * 2 * Double.pi
            move(g, "position", stride(from: CGFloat(0), through: 1, by: 0.05).map { let p = from + (stop - from) * $0; return at(p, 0.6 - ground(p) - 6) }, at: begin, for: d, .linear); move(r, "transform.rotation.z", [-turns, 0], at: begin, for: d, .linear)
            move(g, "position", [at(stop, y - 6), at(stop + side * 7, y - 11), at(stop + side * 9, y - 6), at(stop + side * 4, y - 6)], at: hit, for: 0.9, times: [0, 0.3, 0.6, 1], .out)
            if isWinner { move(g, "position.y", [y - 6, y - 15, y - 6], at: hit + 1.3, for: 0.6, repeats: 3); move(r, "transform.rotation.z", [0, 2 * Double.pi], at: hit + 1.3, for: 0.6, repeats: 1) }
            else { let crack = line([(-4.6, -8), (-2.4, -6.4), (-1, -8.6), (0.8, -5.8), (2.4, -7.4), (4.4, -5)], 0xFFF7EC, 1.4, e); move(crack, "strokeEnd", [0, 1], at: hit, for: 0.35, .out); move(r, "transform.rotation.z", [0, 0.4, 0.3], at: hit, for: 0.6, .out) }
        }
        for i in 0..<10 { let a = CGFloat(i) * .pi / 5, s = line([(cos(a) * 3, sin(a) * 3), (cos(a) * 7, sin(a) * 7)], 0xFFE08F, 1.2, group(x, y - 8)); move(s, "opacity", [0, 1, 0], at: hit, for: 0.45); move(s, "transform.scale", [0.6, 1.8], at: hit, for: 0.45, .out) }
        return hit + 5
    }

    // MARK: Eid al-Adha

    func flock() -> Double {
        let time = 11.5
        for (i, size) in ([0.9, 0.86, 0.9, 0.56] as [CGFloat]).enumerated() {
            let g = group(), late = Double(i) * 0.86; ride(g, at: late, for: time, jumps: i == 1 || i == 3 ? [(-134, -98, 9), (-20, 16, 4), (100, 138, 9)] : [], tilts: 0.7)
            let a = group(scale: size, in: g), step = 0.56
            legs(a, [-6.4, -4, 4.4, 7], -8, 8, 0x51463D, 2.2, step: step, for: time + late)
            let b = group(in: a); move(b, "position.y", [0, -1.2, 0], at: 0, for: step / 2, repeats: (time + late) / step * 2)
            fill(oval(-12.4, -13, 4.6, 4.6), 0xF7F1E8, b); for (x, y, r) in [(-8, -11, 9), (-3, -9.6, 9), (3, -9.6, 9), (7.4, -11.4, 8.4)] as [(CGFloat, CGFloat, CGFloat)] { fill(oval(x, y, r, r), 0xE2D7C9, b) }
            for (x, y, r) in [(-8.4, -14.6, 9.4), (-3.4, -17, 10), (2.6, -17, 10), (7.4, -15, 9), (-1, -13, 15)] as [(CGFloat, CGFloat, CGFloat)] { fill(oval(x, y, r, r), 0xF7F1E8, b) }
            let head = group(11, -17, in: b); move(head, "transform.rotation.z", [0, 0.14, 0], at: 0, for: 1.1, repeats: (time + late) / 1.1)
            fill(oval(2.4, 0.8, 9, 7.6), 0x4B4038, head); fill(oval(-1.6, 0.4, 5, 2.6), 0x3A322C, head); fill(oval(0.4, -3.4, 7.4, 5), 0xF7F1E8, head); fill(oval(3.4, 0, 2.2, 2.4), 0xFFFFFF, head); fill(oval(3.9, 0.2, 1.1, 1.3), 0x17120F, head)
        }
        return time + 2.8
    }

    // MARK: Halloween

    func ghost() -> Double {
        let time = 11.0, g = group()
        move(g, "position", [at(-far, -12), at(-160, -14), at(-124, -18), at(-118, -17), at(-60, -8), at(0, -7), at(60, -8), at(116, -18), at(122, -17), at(170, -14), at(far, -14)], at: 0, for: time, times: [0, 0.16, 0.24, 0.36, 0.46, 0.52, 0.58, 0.68, 0.8, 0.88, 1], smooth: true)
        let b = group(scale: 0.86, in: g); move(b, "position.y", [0, -2, 0], at: 0, for: 1.3, repeats: time / 1.3)
        func sheet(_ k: CGFloat) -> CGPath { path { p in p.move(to: P(x: -8.6, y: 8)); p.addLine(to: P(x: -8.6, y: -3)); p.addCurve(to: P(x: 8.6, y: -3), control1: P(x: -8.6, y: -14.6), control2: P(x: 8.6, y: -14.6)); p.addLine(to: P(x: 8.6, y: 8)); let s: CGFloat = 17.2 / 6; for i in 0..<6 { let x = 8.6 - CGFloat(i) * s; p.addQuadCurve(to: P(x: x - s, y: 8), control: P(x: x - s / 2, y: 8 + (i % 2 == 0 ? k : -k))) }; p.closeSubpath() } }
        let cloth = fill(sheet(5), 0xF1F0FA, b, glow: 5); cloth.shadowOpacity = 0.4; move(cloth, "path", [sheet(5), sheet(-5), sheet(5)], at: 0, for: 0.9, repeats: time / 0.9)
        let arms = [-1, 1].map { (d: CGFloat) -> CALayer in let a = group(d * 8, -0.6, in: b); fill(oval(d * 2, 0, 5.6, 3.6), 0xF1F0FA, a); return a }
        for x in [-2.8, 3.4] as [CGFloat] { fill(oval(x, -4, 2.8, 4), 0x2B2740, b); fill(oval(x + 0.5, -5, 0.9, 0.9), 0xFFFFFF, b) }
        let mouth = group(0.4, 1, in: b); fill(oval(0, 0, 2.6, 2.6), 0x2B2740, mouth)
        // Twice it stops to say boo.
        for t in [0.28, 0.72] { let s = time * t; move(b, "transform.scale", [0.86, 1.2, 1.14, 0.86], at: s, for: 0.9); move(mouth, "transform.scale", [1, 2, 1.8, 1], at: s, for: 0.9); for (i, a) in arms.enumerated() { move(a, "transform.rotation.z", i == 0 ? [0, 0.9, 0.8, 0] : [0, -0.9, -0.8, 0], at: s, for: 0.9) } }
        return time
    }
    func witch() -> Double {
        let time = 7.6, g = group(); fly(g, for: time); let b = group(scale: 0.9, in: g); move(b, "position.y", [0, -1.6, 0], at: 0, for: 0.8, repeats: time / 0.8)
        line([(-15, 3), (15, 1)], 0xB07A45, 1.5, b); fill(poly([(-13, 3), (-23, -0.6), (-24, 3.6), (-23, 7.4)]), 0xE0A95A, b); line([(-15, 1.4), (-15, 4.6)], 0x7A4A24, 1.2, b)
        func cape(_ k: CGFloat) -> CGPath { path { p in p.move(to: P(x: 0.6, y: -8)); p.addQuadCurve(to: P(x: -13, y: -3 + k), control: P(x: -6, y: -8 - k)); p.addQuadCurve(to: P(x: -2, y: 1), control: P(x: -7, y: 1 + k)); p.closeSubpath() } }
        let cp = fill(cape(2), 0x6B43B8, b); move(cp, "path", [cape(2), cape(-2), cape(2)], at: 0, for: 0.4, repeats: time / 0.4)
        fill(poly([(-3, 3), (-1, -8), (2.4, -8), (5, 2.4)]), 0x8A5FDB, b); line([(3, 1), (6, 5.4), (8, 5)], 0x8A5FDB, 1.8, b); line([(1.4, -6), (7, 0.6)], 0x8A5FDB, 1.8, b)
        fill(poly([(-3.6, -11), (-6, -5), (0, -8)]), 0xF07F1C, b); fill(oval(1.6, -10.6, 5.4, 5.4), 0x9BD37A, b); fill(poly([(4, -11), (7, -9.8), (4, -9.4)]), 0x9BD37A, b); fill(oval(2.8, -11.2, 0.9, 1), 0x201530, b)
        fill(oval(1, -13, 11, 2.4), 0x4B2F8F, b); fill(poly([(-2.4, -13), (4.2, -13), (-1.6, -20.6)]), 0x4B2F8F, b); line([(-2.2, -13.8), (3.8, -13.8)], 0xF7A33C, 1.1, b)
        trail(0xB6F08A, for: time, low: -8)
        return time
    }
    func bats() -> Double {
        for i in 0..<9 {
            let g = group(-far, -30), s = CGFloat.random(in: 0.7...1.3), b = group(scale: s, in: g), t = Double(i) * 0.24, d = Double.random(in: 4.6...5.6), y = CGFloat.random(in: -40 ... -24)
            for w in [-1, 1] as [CGFloat] { let k = group(in: b); fill(path { p in p.move(to: P(x: 0, y: -1.4)); p.addQuadCurve(to: P(x: w * 9, y: -3), control: P(x: w * 5, y: -6)); p.addQuadCurve(to: P(x: w * 6, y: 0.6), control: P(x: w * 6.6, y: -1.6)); p.addQuadCurve(to: P(x: 0, y: 2), control: P(x: w * 3, y: -0.4)); p.closeSubpath() }, 0x9A7FE0, k); move(k, "transform.scale.y", [1.3, 0.3, 1.3], at: 0, for: 0.3, repeats: 26) }
            fill(oval(0, 0, 3.4, 4.6), 0x7E63C4, b); for x in [-0.8, 0.8] as [CGFloat] { fill(oval(x, -1, 0.8, 0.8), 0xFFE58A, b) }
            move(g, "position", [at(-far, y), at(-130, y + 5), at(-60, -10), at(0, -7), at(60, -11), at(130, y + 4), at(far, y - 8)], at: t, for: d, smooth: true)
        }
        return 7.8
    }
    /// Something wakes up by the graves.
    func hand() -> Double {
        for (i, x) in ([-122, 114] as [CGFloat]).enumerated() {
            let t = Double(i) * 1.1, g = group(x, 26), skin: UInt32 = 0x9BD37A, y = -ground(x) + 5; line([(0, 6), (0, -10)], skin, 3.6, g); fill(poly([(-4, 0), (4, 0), (3.4, 9), (-3.4, 9)]), 0x5A3A8C, g)
            let h = group(0, -10, in: g); fill(oval(0, -2, 7, 6.4), skin, h); line([(3, -1), (6.4, -3.4)], skin, 1.9, h)
            for (k, a) in [-0.5, -0.17, 0.17, 0.46].enumerated() as EnumeratedSequence<[CGFloat]> { let f = group(CGFloat(k) * 1.9 - 2.8, -4, in: h); f.setAffineTransform(.init(rotationAngle: a)); let j = group(in: f); line([(0, 0), (0, -5)], skin, 1.7, j); move(j, "transform.rotation.z", [0, 0.5, 0], at: t + 1 + Double(k) * 0.12, for: 0.7, repeats: 5) }
            move(g, "position.y", [26, y + 5, y + 7, y], at: t, for: 1.5, times: [0, 0.4, 0.6, 1], .out); move(h, "transform.rotation.z", [0, 0.35, -0.35, 0], at: t + 1.6, for: 1.1, repeats: 3); move(g, "position.y", [y, 28], at: t + 5.2, for: 0.5, .into)
            for _ in 0..<6 { puff(x, -ground(x), 0x4A3468, in: stage, at: t + .random(in: 0.2...0.5), times: 1, to: (.random(in: -14...14), .random(in: -12 ... -5)), for: 0.7, size: 2.6) }
        }
        return 7
    }
}
