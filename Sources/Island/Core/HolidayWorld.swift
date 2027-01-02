// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

/// Draws with plain layers and hands every movement to Core Animation in one go, so it costs this app nothing per frame.
/// The origin is the middle of the island's lower edge: up is negative, and the ground is a few points above zero.
@MainActor
final class Sketch {
    typealias P = CGPoint
    /// How far the world goes to each side. The open island shows nearly all of it, the closed one its middle.
    static let reach: CGFloat = 330

    let stage = CALayer()
    var start = CACurrentMediaTime()
    /// How high the ground is at a place.
    let ground: (CGFloat) -> CGFloat
    init(ground: @escaping (CGFloat) -> CGFloat) { self.ground = ground }

    // MARK: Drawing

    func c(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a) }
    @discardableResult
    func fill(_ p: CGPath, _ hex: UInt32, _ l: CALayer, alpha: CGFloat = 1, glow: CGFloat = 0) -> CAShapeLayer {
        let s = CAShapeLayer(); s.path = p; s.fillColor = c(hex, alpha); s.contentsScale = 2
        if glow > 0 { s.shadowColor = c(hex); s.shadowRadius = glow; s.shadowOpacity = 0.9; s.shadowOffset = .zero }
        l.addSublayer(s); return s
    }
    @discardableResult
    func stroke(_ p: CGPath, _ hex: UInt32, _ width: CGFloat, _ l: CALayer) -> CAShapeLayer {
        let s = CAShapeLayer(); s.path = p; s.fillColor = nil; s.strokeColor = c(hex); s.lineWidth = width; s.lineCap = .round; s.lineJoin = .round; s.contentsScale = 2
        l.addSublayer(s); return s
    }
    @discardableResult
    func line(_ v: [(CGFloat, CGFloat)], _ hex: UInt32, _ width: CGFloat, _ l: CALayer) -> CAShapeLayer {
        stroke(path { $0.addLines(between: v.map { P(x: $0.0, y: $0.1) }) }, hex, width, l)
    }
    func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath { CGPath(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h), transform: nil) }
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat = 0) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: min(r, w / 2), cornerHeight: min(r, h / 2), transform: nil)
    }
    func poly(_ v: [(CGFloat, CGFloat)]) -> CGPath { path { $0.addLines(between: v.map { P(x: $0.0, y: $0.1) }); $0.closeSubpath() } }
    func path(_ draw: (CGMutablePath) -> Void) -> CGPath { let p = CGMutablePath(); draw(p); return p }
    func group(_ x: CGFloat = 0, _ y: CGFloat = 0, scale: CGFloat = 1, in l: CALayer? = nil) -> CALayer {
        let g = CALayer(); g.position = P(x: x, y: y)
        if scale != 1 { g.transform = CATransform3DMakeScale(scale, scale, 1) }
        (l ?? stage).addSublayer(g); return g
    }
    /// Standing on the ground.
    func stand(_ x: CGFloat, scale: CGFloat = 1, in l: CALayer? = nil) -> CALayer { group(x, 0.6 - ground(x), scale: scale, in: l) }
    func text(_ s: String, _ size: CGFloat, _ hex: UInt32, in l: CALayer) -> CATextLayer {
        let t = CATextLayer(), base = NSFont.systemFont(ofSize: size, weight: .heavy)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        let a = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: NSColor(cgColor: c(hex))!])
        t.string = a; t.contentsScale = 3; t.alignmentMode = .center
        t.bounds = CGRect(origin: .zero, size: CGSize(width: ceil(a.size().width) + 1, height: ceil(a.size().height)))
        l.addSublayer(t); return t
    }

    // MARK: Moving

    enum Ease { case linear, out, into, both
        var function: CAMediaTimingFunction {
            let name: CAMediaTimingFunctionName = switch self { case .linear: .linear; case .out: .easeOut; case .into: .easeIn; case .both: .easeInEaseOut }
            return .init(name: name)
        }
        func at(_ t: Double) -> Double {
            switch self { case .linear: t; case .out: 1 - (1 - t) * (1 - t); case .into: t * t; case .both: t * t * (3 - 2 * t) }
        }
    }
    /// Once, from `at` on. A layer holds its first value before that and its last one afterwards.
    /// Add movements of the same property in order: only the first one may hold its value beforehand.
    func move(_ l: CALayer, _ key: String, _ v: [Any], at: Double, for d: Double, times: [Double]? = nil, _ ease: Ease = .both, repeats: Double = 1, smooth: Bool = false) {
        let a = CAKeyframeAnimation(keyPath: key)
        a.values = v; a.keyTimes = times?.map { NSNumber(value: $0) }
        a.duration = d; a.repeatCount = Float(repeats)
        let isFirst = !(l.animationKeys() ?? []).contains { k in
            let other = k.split(separator: "@")[0]
            return other == key || other.hasPrefix(key + ".") || key.hasPrefix(other + ".")
        }
        a.beginTime = start + at; a.fillMode = isFirst ? .both : .forwards; a.isRemovedOnCompletion = false
        if smooth { a.calculationMode = .cubic } else { a.timingFunctions = Array(repeating: ease.function, count: v.count - 1) }
        a.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        l.add(a, forKey: key + "@" + String(at))
    }
    /// Steps a second for the scenery.
    static let rate = 15.0
    /// Over and over, for the scenery. This goes on all day, so it moves in steps, and every layer steps at the same moment: the display
    /// then rests in between. A smooth animation makes the window server draw 60 times a second, whatever frame rate it asks for:
    /// measured, that is 15% of a core instead of 1%.
    func loop(_ l: CALayer, _ key: String, _ v: [Any], every d: Double, times: [Double]? = nil, _ ease: Ease = .both, phase: Double = .random(in: 0...1)) {
        let n = max(2, Int((d * Self.rate).rounded())), last = v.count - 1
        let t = times ?? v.indices.map { Double($0) / Double(last) }
        let points = v.map { x -> P in (x as? NSValue).flatMap { $0 is NSNumber ? nil : $0.pointValue } ?? P(x: (x as? NSNumber)?.doubleValue ?? 0, y: 0) }
        let isPoint = v[0] is NSValue && !(v[0] is NSNumber)
        let a = CAKeyframeAnimation(keyPath: key)
        a.calculationMode = .discrete
        a.values = (0..<n).map { step -> NSValue in
            let now = (Double(step) / Double(n) + phase).truncatingRemainder(dividingBy: 1)
            let k = min(last, max(1, t.firstIndex { $0 > now } ?? last)), span = t[k] - t[k - 1]
            let u = ease.at(span > 0 ? (now - t[k - 1]) / span : 1), p = points[k - 1], q = points[k]
            let x = p.x + (q.x - p.x) * u
            return isPoint ? at(x, p.y + (q.y - p.y) * u) : NSNumber(value: Double(x))
        }
        a.duration = Double(n) / Self.rate; a.repeatCount = .infinity; a.beginTime = 1; a.isRemovedOnCompletion = false
        l.add(a, forKey: key)
    }
    func at(_ x: CGFloat, _ y: CGFloat) -> NSValue { NSValue(point: P(x: x, y: y)) }
    func pop(_ l: CALayer, at t: Double, to k: CGFloat = 1) { move(l, "transform.scale", [0, 1.25 * k, 0.92 * k, k], at: t, for: 0.45, times: [0, 0.5, 0.78, 1], .out) }

    /// Across the whole world on its hills, with jumps: from where, to where and how high.
    func ride(_ l: CALayer, at t: Double = 0, for d: Double, jumps: [(from: CGFloat, to: CGFloat, height: CGFloat)] = [], tilts: CGFloat = 1) {
        let far = Self.reach + 40, step: CGFloat = 5
        func y(_ x: CGFloat) -> CGFloat {
            var y = -ground(x)
            for j in jumps where x > j.from && x < j.to { let k = (x - j.from) / (j.to - j.from); y = -(ground(j.from) * (1 - k) + ground(j.to) * k) - 4 * j.height * k * (1 - k) }
            return y + 0.6
        }
        let xs = Array(stride(from: -far, through: far, by: step))
        move(l, "position", xs.map { at($0, y($0)) }, at: t, for: d, .linear)
        if tilts > 0 { move(l, "transform.rotation.z", xs.map { atan2(y($0 + 5) - y($0 - 5), 10) * tilts }, at: t, for: d, .linear) }
    }
}

/// Something that passes by. It returns how long it takes.
struct Act {
    /// It comes through the sky, which only the closed island shows.
    var flies = false
    /// It may come from the other side too. Not with words on it.
    var turns = true
    /// It walks through a busy street, which steps back for it.
    var walks = false
    let play: @MainActor (Sketch) -> Double
}

/// The little world the island looks out on during a holiday. It is there all day: beside the notch and never lower than it, with scenery
/// that lives, and every now and then something passes by. The open island has it along its lower edge. When the Mac should do less, it stands still like a picture.
@MainActor
final class HolidayWorld {
    /// How much taller it makes the open island. The closed one stays as high as the notch.
    static let drop: CGFloat = 18

    /// All that is left of the world under something to read, and how high it may be where a page or a message is above it.
    /// Nothing of it is ever behind words, icons or pictures: `WingsView` and `AlertView` keep out of the strip, the world out of the rest.
    static let strip: CGFloat = 6, sill: CGFloat = 27

    let layer = CALayer()

    private var holiday: Holiday?
    private var parts: [CALayer] = [], scenery: [CALayer] = [], sky = CALayer(), body = CALayer(), left = CALayer(), right = CALayer(), acts = CALayer()
    /// Each side has its own half of the world, which becomes small by itself: what is behind the visitors, and what is before them.
    private var halves: [(side: CGFloat, zoom: CALayer)] = []
    private var small: CGFloat = 1
    private var sketch = Sketch { _ in 4 }
    private var life: Task<Void, Never>?
    private var key: (holiday: Holiday?, moves: Bool, rests: Bool, again: Int) = (nil, false, false, 0)
    private var place = Place.closed, sides = (left: Side.free, right: Side.free)
    /// Black above the strip on the left and the right, and above the sill.
    private let covers = [CAGradientLayer(), CAGradientLayer(), CAGradientLayer()]

    init() {
        layer.zPosition = -1
        for (i, s) in covers.enumerated() {
            let low = i == 2 ? Self.sill : Self.strip, wide = i == 2 ? 2 * Sketch.reach : Sketch.reach
            s.frame = CGRect(x: i == 1 ? 0 : -Sketch.reach, y: -80, width: wide, height: 80 - low)
            s.colors = [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)]; s.locations = [0, NSNumber(value: 1 - 1.5 / Double(80 - low)), 1]
            s.zPosition = 1; s.opacity = 0
            layer.addSublayer(s)
        }
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.midnight() } }
    }

    /// `rests`: it also stands still while nobody is at the Mac.
    func show(_ new: Holiday?, moves: Bool, rests: Bool, again: Int) {
        let moves = moves && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard key != (new, moves, rests, again) else { return }
        key = (new, moves, rests, again)
        if new != holiday { build(new, moves: moves) }
        life?.cancel()
        guard let new else { return }
        run(moves)
        guard moves else { return }
        life = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            var bag: [Int] = []
            while !Task.isCancelled {
                if rests, Self.isAlone { self?.run(false); try? await Task.sleep(for: .seconds(4)); continue }
                guard let self else { return }
                self.run(true)
                // Every one has its turn, in another order each time.
                if bag.isEmpty { bag = Array(new.acts.indices).shuffled() }
                let time = self.play(new.acts[bag.removeLast()])
                try? await Task.sleep(for: .seconds(time + (new == .ramadan ? .random(in: 50...100) : .random(in: 14...30))))
            }
        }
    }

    /// Nobody touched the Mac for three minutes.
    private static var isAlone: Bool { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) > 180 }

    /// Follows the island's lower edge, on the same spring.
    func place(_ y: CGFloat, spring: (duration: Double, bounce: Double)?) {
        let old = layer.position
        layer.position = CGPoint(x: 0, y: y)
        if let spring, old.y != y { layer.addAdditive("position", from: NSValue(point: CGPoint(x: 0, y: old.y - y)), duration: spring.duration, bounce: spring.bounce) }
    }

    /// What there is beside the notch: nothing, so the whole world shows, or anything at all, a pet too, which the world makes room for.
    enum Side { case free, taken }
    enum Place { case closed, message, open }
    /// `notch` and `edge` are how far the notch and the closed island reach from the middle.
    func arrange(_ l: Side, _ r: Side, in place: Place, notch: CGFloat, edge: CGFloat) {
        self.place = place; sides = (l, r)
        let isClosed = place == .closed, isSmall = [isClosed && l == .taken, isClosed && r == .taken]
        // Out of the way before the words are there, and back only after they have gone.
        func change(_ makesRoom: Bool, isStill: Bool = false, _ set: () -> Void) {
            CATransaction.begin(); CATransaction.setDisableActions(isStill)
            CATransaction.setAnimationDuration(makesRoom ? 0.16 : 0.5)
            CATransaction.setAnimationTimingFunction(makesRoom ? CAMediaTimingFunction(name: .easeOut) : CAMediaTimingFunction(controlPoints: 0.75, 0, 0.3, 1))
            set(); CATransaction.commit()
        }
        for (i, c) in covers.enumerated() { let on = i == 2 ? !isClosed : isSmall[i]; change(on) { c.opacity = on ? 1 : 0 } }
        for h in halves {
            guard isSmall[h.side < 0 ? 0 : 1] else { change(false) { h.zoom.transform = CATransform3DIdentity }; continue }
            // Wide enough for the longest message, from the notch outwards.
            var t = CATransform3DMakeScale(max(small, (edge - notch + 8) / Sketch.reach), small, 1)
            t.m41 = h.side * (notch - 2)
            change(true) { h.zoom.transform = t }
        }
        for (s, side) in [(left, l), (right, r)] { let on = isClosed && side == .free; change(!on, isStill: sky.speed == 0) { s.opacity = on ? 1 : 0 } }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        body.position.x = notch + 17
        letIn()
        CATransaction.commit()
    }
    /// Visitors only come where nothing else is.
    private var hasRoom: Bool { place == .open || place == .closed && (sides.left == .free || sides.right == .free) }
    private func letIn() {
        acts.isHidden = !hasRoom
        guard place == .closed, hasRoom, sides.left != sides.right else { acts.mask = nil; return }
        let m = CALayer(); m.backgroundColor = .black
        m.frame = CGRect(x: sides.left == .taken ? 0 : -Sketch.reach, y: -80, width: Sketch.reach, height: 90)
        acts.mask = m
    }

    private func build(_ new: Holiday?, moves: Bool) {
        holiday = new
        let old = (layer.sublayers ?? []).filter { l in !covers.contains { $0 === l } }
        // Nothing fades in a layer that stands still.
        for l in old where l.speed == 0 { l.removeFromSuperlayer() }
        CATransaction.begin(); CATransaction.setAnimationDuration(0.35)
        old.forEach { $0.opacity = 0 }
        CATransaction.commit()
        Task { try? await Task.sleep(for: .seconds(0.4)); old.forEach { $0.removeFromSuperlayer() } }
        parts = []; halves = []; scenery = []
        guard let new else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let k = Sketch(ground: new.ground)
        sketch = k
        let glow = CAGradientLayer()
        sky = CALayer(); body = CALayer(); left = CALayer(); right = CALayer(); acts = CALayer()
        // Night to black well before the notch, which has to stay one with the island.
        glow.frame = CGRect(x: -Sketch.reach, y: -25, width: 2 * Sketch.reach, height: 25)
        glow.colors = [k.c(new.dusk, 0), k.c(new.dusk, 0.5), k.c(new.dusk, 0.95)]
        layer.addSublayer(glow); layer.addSublayer(sky)
        sky.addSublayer(left); sky.addSublayer(right); right.addSublayer(body)
        left.opacity = 0; right.opacity = 0
        body.position.y = -21; body.transform = CATransform3DMakeScale(0.82, 0.82, 1)
        parts = [sky]
        var fronts: [CALayer] = [], top: CGFloat = 1
        for side in [-1, 1] as [CGFloat] {
            let back = CALayer(), front = CALayer(), air = CALayer(), isFirst = side < 0
            // The sky is there once, and the ground twice, so that each half can be drawn over its edge in the middle.
            new.draw(k, back: back, front: front, air: air, left: isFirst ? left : CALayer(), right: isFirst ? right : CALayer(), body: isFirst ? body : CALayer())
            for l in [back, front, air] { Self.keep(side, of: l) }
            top = max(top, -min(Self.extent(back).minY, Self.extent(front).minY))
            for l in [back, front] { Self.settle(l); if moves { rise(l) } }
            layer.addSublayer(half(side, [back])); fronts.append(half(side, [front, air]))
            parts += [back, front, air]; scenery += [back, front]
        }
        layer.addSublayer(acts); fronts.forEach(layer.addSublayer)
        small = min(1, Self.strip / top)
        for l in [left, right] { Self.settle(l) }
        CATransaction.commit()
    }
    private func half(_ side: CGFloat, _ l: [CALayer]) -> CALayer {
        let clip = CALayer(), zoom = CALayer()
        clip.masksToBounds = true; clip.anchorPoint = .zero
        clip.bounds = CGRect(x: side < 0 ? -Sketch.reach : 0, y: -80, width: Sketch.reach, height: 90); clip.position = clip.bounds.origin
        clip.addSublayer(zoom); l.forEach(zoom.addSublayer)
        halves.append((side, zoom))
        return clip
    }
    /// Without what never comes to this side.
    private static func keep(_ side: CGFloat, of l: CALayer) {
        for s in l.sublayers ?? [] {
            var xs = [s.position.x]
            for a in (s.animationKeys() ?? []).compactMap({ s.animation(forKey: $0) as? CAKeyframeAnimation }) {
                if a.keyPath == "position" { xs = (a.values ?? []).compactMap { ($0 as? NSValue)?.pointValue.x } } else if a.keyPath == "position.x" { xs = (a.values ?? []).compactMap { ($0 as? NSNumber)?.doubleValue }.map { CGFloat($0) } }
            }
            if !xs.isEmpty, xs.allSatisfy({ $0 * side < -70 }) { s.removeFromSuperlayer() }
        }
    }
    /// The space that a drawing takes, seen from its own origin. Not what moves, such as smoke.
    private static func extent(_ l: CALayer) -> CGRect {
        var r = (l as? CAShapeLayer)?.path?.boundingBoxOfPath ?? .null
        for s in l.sublayers ?? [] where s.opacity > 0 && s.animationKeys()?.isEmpty != false { r = r.union(extent(s).applying(s.affineTransform().concatenating(.init(translationX: s.position.x, y: s.position.y)))) }
        return r
    }
    /// The window server draws every layer again whenever a snowflake moves in front of it, so what never moves becomes one picture.
    private static func settle(_ l: CALayer) {
        func isStill(_ s: CALayer) -> Bool { s.animationKeys()?.isEmpty != false && (s.sublayers ?? []).allSatisfy(isStill) }
        var run: [CALayer] = []
        func merge() {
            defer { run = [] }
            guard run.count > 1, let first = run.first, let at = l.sublayers?.firstIndex(of: first) else { return }
            let one = CALayer(); one.shouldRasterize = true; one.rasterizationScale = 2
            l.insertSublayer(one, at: UInt32(at))
            for s in run { one.addSublayer(s) }
        }
        for s in l.sublayers ?? [] {
            if isStill(s) { run.append(s) } else { merge(); settle(s) }
        }
        merge()
    }
    private func rise(_ l: CALayer) {
        l.addAdditive("transform.translation.y", from: 26, duration: 0.7, bounce: 0.2)
    }

    /// Stands still, or goes on from there.
    private func run(_ on: Bool) {
        for l in parts where (l.speed == 0) == on {
            if on {
                let t = l.timeOffset
                l.speed = 1; l.timeOffset = 0; l.beginTime = 0
                // Whole steps, so that all of them keep stepping together.
                l.beginTime = ((l.convertTime(CACurrentMediaTime(), from: nil) - t) * Sketch.rate).rounded(.up) / Sketch.rate
            } else {
                let t = l.convertTime(CACurrentMediaTime(), from: nil)
                l.speed = 0; l.timeOffset = t
            }
        }
    }

    /// Steps back while something passes.
    static func aside(_ time: Double, to low: Double, edge: Double = 0.18) -> CAAnimation {
        let a = CAKeyframeAnimation(keyPath: "opacity")
        a.values = [1, 1, low, low, 1, 1]; a.duration = min(time, 9.6)
        a.keyTimes = [0, NSNumber(value: edge), NSNumber(value: edge + 0.07), NSNumber(value: 0.93 - edge * 0.6), NSNumber(value: 1 - edge * 0.6), 1]
        if time > 9.6 && edge < 0.1 { a.duration = time }
        return a
    }

    @discardableResult
    func play(_ act: Act) -> Double {
        // The pages of the open island are where the sky was.
        guard hasRoom, !(act.flies && place == .open) else { return 0 }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let turned = act.turns && Bool.random(), ground = sketch.ground
        let k = Sketch(ground: turned ? { ground(-$0) } : ground)
        if turned { k.stage.transform = CATransform3DMakeScale(-1, 1, 1) }
        k.start = CACurrentMediaTime() + 0.1
        acts.addSublayer(k.stage)
        let time = act.play(k)
        CATransaction.commit()
        if act.walks { for l in scenery { l.add(Self.aside(time, to: 0.42, edge: 0.06), forKey: "aside") } }
        let stage = k.stage
        Task {
            try? await Task.sleep(for: .seconds(time))
            CATransaction.begin(); CATransaction.setAnimationDuration(0.6); CATransaction.setCompletionBlock { stage.removeFromSuperlayer() }
            stage.opacity = 0
            CATransaction.commit()
        }
        return time
    }

    /// The new year begins: a minute of fireworks.
    private func midnight() {
        guard holiday == .newYear, key.moves, Calendar(identifier: .gregorian).component(.month, from: Date()) == 1 else { return }
        Task { [weak self] in
            for i in 0..<9 { self?.play(i % 4 == 1 ? Act(turns: false) { $0.digits() } : Act { $0.volley(10) }); try? await Task.sleep(for: .seconds(6.5)) }
        }
    }
}

// MARK: The worlds

extension Holiday {
    /// The colour of the sky low over the ground.
    var dusk: UInt32 {
        switch self {
        case .newYear: 0x1C2A6B
        case .valentine: 0x7A2250
        case .ramadan: 0x2B2470
        case .eidFitr: 0x0F5A62
        case .easter: 0x9A5A3E
        case .orthodoxEaster: 0x2F5C8F
        case .eidAdha: 0x8A4A22
        case .halloween: 0x4B2170
        case .christmas: 0x1D437F
        }
    }
    /// How high the ground is, in gentle hills.
    var ground: (CGFloat) -> CGFloat {
        switch self {
        case .christmas: { 5 + 1.5 * sin($0 * 0.045 + 0.6) + 0.8 * sin($0 * 0.11) }
        case .eidAdha: { 4.6 + 1.7 * sin($0 * 0.036) + 0.6 * sin($0 * 0.09 + 1) }
        case .valentine: { 4 + 1.3 * sin($0 * 0.04 + 1) }
        case .easter, .orthodoxEaster: { 4 + 1.1 * sin($0 * 0.05) }
        case .halloween: { 3.8 + 1 * sin($0 * 0.055 + 2) }
        case .newYear, .ramadan, .eidFitr: { _ in 3 }
        }
    }
    var acts: [Act] {
        switch self {
        case .christmas: [Act(flies: true) { $0.santa() }, Act { $0.snowmobile() }, Act { $0.plow() }, Act { $0.penguins() }]
        case .newYear: [Act(turns: false) { $0.digits() }, Act(flies: true, turns: false) { $0.plane() }, Act { $0.volley(12) }, Act { $0.champagne() }]
        case .valentine: [Act(flies: true) { $0.cupid() }, Act { $0.tandem() }, Act { $0.letter() }]
        case .ramadan: [Act(walks: true) { $0.caravan() }, Act(walks: true) { $0.drummer() }, Act { $0.float(lanterns: true) }]
        case .eidFitr: [Act { $0.volley(9) }, Act(walks: true) { $0.kite() }, Act { $0.float(lanterns: false) }]
        case .easter: [Act { $0.bunny([0xF6B8CC, 0xA9DCCB, 0xF9E08B, 0xBDB9F2], band: 0xFFFFFF) }, Act { $0.hen() }, Act { $0.bee() }]
        case .orthodoxEaster: [Act { $0.eggTap() }, Act { $0.bunny([0xD9402F, 0xC43A32, 0xE0574A, 0xC43A32], band: 0xF2CE7A) }, Act { $0.hen() }]
        case .eidAdha: [Act { $0.flock() }, Act { $0.caravan() }, Act { $0.float(lanterns: false) }]
        case .halloween: [Act { $0.ghost() }, Act(flies: true) { $0.witch() }, Act(flies: true) { $0.bats() }, Act { $0.hand() }]
        }
    }

    @MainActor func draw(_ k: Sketch, back: CALayer, front: CALayer, air: CALayer, left: CALayer, right: CALayer, body: CALayer) {
        switch self {
        case .christmas:
            k.stars(left, right); k.disc(body, 0xF3F0DC, craters: true)
            k.hills(back, 0x3E5F96, high: 5.5)
            for (x, h) in [(-296, 20), (-276, 14), (-232, 18), (-186, 21), (-112, 15), (-60, 9), (28, 8), (84, 12), (103, 17), (196, 16), (212, 21), (268, 14), (300, 19)] as [(CGFloat, CGFloat)] { k.pine(x, h, in: back) }
            k.pine(-139, 21, isLit: true, in: back); k.pine(246, 22, isLit: true, in: back)
            k.cabin(133, in: back); k.cabin(-254, in: back)
            k.snowman(62, in: back); k.snowman(172, in: back)
            for (x, hex) in [(-124, 0xE0453B), (-117, 0x37A869), (232, 0x4A8FE0), (225, 0xE0453B)] as [(CGFloat, UInt32)] { k.gift(x, hex, in: back) }
            k.hills(front, 0xF4F8FF); k.snow(air, 64)
        case .newYear:
            k.stars(left, right)
            k.skyline(back, 0x27356F, windows: 0, low: 5); k.skyline(back, 0x40529F, windows: 0xFFD98A, low: 0)
            k.clockTower(131, in: back)
            for (i, s) in [(-130, 21), (-52, 13), (22, 13), (102, 20), (153, 22), (-240, 21), (232, 21)].enumerated() as EnumeratedSequence<[(CGFloat, CGFloat)]> {
                k.firework(s.0, -s.1, [0xFFD46B, 0x7CC7FF, 0xFF8A7A, 0xB8A5FF, 0x8FE0B0, 0xFF9DC2, 0xFFD46B][i], i == 1 || i == 2 ? 7 : 9.5, every: 5.5 + Double(i) * 0.9, in: air)
            }
            front.addSublayer(k.fill(k.box(-Sketch.reach, -3, 2 * Sketch.reach, 4), 0x141B3E, front))
        case .valentine:
            k.stars(left, right)
            let big = k.fill(Shapes.heart(CGRect(x: -9, y: -8.5, width: 18, height: 17)), 0xFF5C7C, body, glow: 6)
            k.loop(big, "transform.scale", [1, 1.12, 1, 1.07, 1], every: 1.9, times: [0, 0.14, 0.3, 0.42, 1])
            k.hills(back, 0x8E3560, high: 4.5)
            for (x, h) in [(-290, 19), (-238, 22), (-190, 17), (-141, 22), (-112, 16), (-44, 10), (40, 11), (107, 17), (140, 22), (196, 18), (250, 22), (296, 17)] as [(CGFloat, CGFloat)] { k.heartTree(x, h, in: back) }
            k.hills(front, 0x4F1C3D)
            for i in 0..<34 { let x = CGFloat(i) * 19.4 - 320; k.tulip(x + CGFloat(i * 7 % 5), [0xFF6F8E, 0xFFC2CE, 0xF0435E][i % 3], in: front) }
            k.hearts(air, 15)
        case .ramadan, .eidFitr:
            let isEid = self == .eidFitr
            k.stars(left, right); k.moon(body)
            k.city(back, far: isEid ? 0x14636B : 0x322C78, near: isEid ? 0x2A8F93 : 0x4C46A6)
            k.palm(-164, 20, in: back); k.palm(168, 19, in: back); k.palm(-286, 21, in: back); k.palm(288, 20, in: back)
            if isEid {
                k.wheel(-122, in: back); k.bunting(front)
                k.firework(-60, -13, 0xFFD46B, 6.5, every: 6.4, in: air); k.firework(34, -13, 0xFF9DC2, 6.5, every: 7.7, in: air); k.firework(148, -21, 0x8FE0FF, 9, every: 8.3, in: air); k.firework(-236, -21, 0xFFD46B, 9, every: 7.1, in: air)
            } else { k.lanterns(front) }
            k.fill(k.box(-Sketch.reach, -3, 2 * Sketch.reach, 4), isEid ? 0x0B3438 : 0x17133F, front)
        case .easter, .orthodoxEaster:
            let isRed = self == .orthodoxEaster
            k.clouds(left, right); k.sun(body)
            k.hills(back, isRed ? 0x3E7F6A : 0x5D8F4E, high: 5)
            if isRed { k.church(132, in: back); k.church(-250, in: back); for x in [-150, -141, 104, 220] as [CGFloat] { k.candle(x, in: back) } } else { k.windmill(136, in: back); k.windmill(-246, in: back) }
            k.fence(-160, -104, in: back); k.fence(196, 292, in: back)
            let eggs: [UInt32] = isRed ? [0xD9402F, 0xC43A32] : [0xF6B8CC, 0xA9DCCB, 0xF9E08B, 0xBDB9F2]
            for (i, x) in ([-128, -84, -30, 52, 88, 158, -196, -290, 208, 270] as [CGFloat]).enumerated() { let e = k.stand(x, scale: 0.68, in: back); e.position.y -= 1.4; k.egg(e, eggs[i % eggs.count], isRed ? 0xF2CE7A : 0xFFFFFF) }
            k.grass(front, 0x3B8449, 0x57A85E)
            for i in 0..<26 { let x = CGFloat(i) * 25.6 - 320 + CGFloat(i * 5 % 9); k.daisy(x, isRed ? [0xE0453B, 0xFFFFFF, 0xF2CE7A][i % 3] : [0xFFFFFF, 0xFFD46B, 0xF49AB6][i % 3], in: front) }
            k.butterfly(from: -150, 0xF9A65A, in: air); k.butterfly(from: 92, 0x8FC7FF, in: air); k.butterfly(from: 214, 0xF49AB6, in: air)
        case .eidAdha:
            k.stars(left, right); k.moon(body)
            k.hills(back, 0x7C4A25, high: 7); k.hills(back, 0xA5683A, high: 3.5, shift: 60)
            for (x, h) in [(-150, 22), (-138, 17), (112, 19), (200, 21), (-226, 20), (-292, 18), (286, 22), (274, 16)] as [(CGFloat, CGFloat)] { k.palm(x, h, in: back) }
            k.tent(139, in: back); k.tent(-258, in: back); k.fire(116 - 12, in: back)
            for x in [-70, -58, 38, 50, 62, 232] as [CGFloat] { k.bush(x, in: back) }
            k.hills(front, 0xD99B5C)
        case .halloween:
            k.stars(left, right); k.disc(body, 0xFFC861, craters: true)
            k.hills(back, 0x33204F, high: 5)
            k.deadTree(-146, in: back); k.deadTree(196, in: back); k.deadTree(-272, in: back)
            k.haunted(136, in: back); k.haunted(-226, in: back)
            for (i, x) in ([-118, -103, -40, 26, 70, 240, 256, -190] as [CGFloat]).enumerated() { k.grave(x, isCross: i % 3 == 1, in: back) }
            for (x, s) in [(-129, 0.62), (-70, 0.5), (50, 0.52), (106, 0.66), (166, 0.6), (278, 0.7), (-300, 0.66)] as [(CGFloat, CGFloat)] { k.pumpkin(x, s, in: back) }
            k.hills(front, 0x1E1430); k.fog(air)
        }
    }
}

@MainActor
extension Sketch {
    // MARK: Sky

    func stars(_ left: CALayer, _ right: CALayer) {
        for (l, side) in [(left, -1), (right, 1)] as [(CALayer, CGFloat)] {
            for i in 0..<9 {
                let r = CGFloat([1.6, 1, 1.3][i % 3])
                let s = fill(oval(0, 0, r, r), 0xFFFFFF, l); s.position = P(x: side * .random(in: 98...156), y: .random(in: -30 ... -17)); s.opacity = 0.8
                loop(s, "opacity", [0.9, 0.25, 0.9], every: .random(in: 2.6...5))
            }
        }
    }
    func disc(_ l: CALayer, _ hex: UInt32, craters: Bool) {
        fill(oval(0, 0, 17, 17), hex, l, glow: 6)
        if craters { for (x, y, r) in [(-3, -2.4, 4), (3.4, 1.6, 3), (-1.4, 4.4, 2.2), (3, -4.6, 1.8)] as [(CGFloat, CGFloat, CGFloat)] { fill(oval(x, y, r, r), 0x000000, l, alpha: 0.13) } }
    }
    func moon(_ l: CALayer) {
        let m = fill(Shapes.crescent(.zero, 8.6), 0xFFE3A1, l, glow: 6); m.transform = CATransform3DMakeRotation(-0.35, 0, 0, 1)
        let s = fill(Shapes.star(P(x: 7.6, y: -1.4), 2.9), 0xFFE3A1, l, glow: 2); loop(s, "opacity", [1, 0.5, 1], every: 3)
    }
    func sun(_ l: CALayer) {
        let rays = group(in: l)
        for i in 0..<10 { let a = CGFloat(i) * .pi / 5; line([(cos(a) * 9.4, sin(a) * 9.4), (cos(a) * 12, sin(a) * 12)], 0xFFC94D, 1.7, rays) }
        loop(rays, "transform.rotation.z", [0, 2 * Double.pi / 10], every: 5, .linear)
        fill(oval(0, 0, 14.5, 14.5), 0xFFD45C, l, glow: 6)
    }
    func clouds(_ left: CALayer, _ right: CALayer) {
        for (l, x, y, s) in [(left, -140, -24, 0.9), (left, -108, -19, 0.65)] as [(CALayer, CGFloat, CGFloat, CGFloat)] {
            let g = group(x, y, scale: s, in: l)
            fill(box(-11, -1, 22, 6, 3), 0xF6EDE4, g); fill(oval(-3, -2, 10, 9), 0xF6EDE4, g); fill(oval(4.4, -0.6, 8, 7), 0xF6EDE4, g)
            loop(g, "position.x", [x - 5, x + 5, x - 5], every: 14)
        }
    }

    // MARK: Ground and weather

    func hills(_ l: CALayer, _ hex: UInt32, high: CGFloat = 0, shift: CGFloat = 0) {
        fill(path { p in
            p.move(to: P(x: -Self.reach, y: 2))
            for x in stride(from: -Self.reach, through: Self.reach, by: 6) { p.addLine(to: P(x: x, y: high == 0 ? -ground(x) : -ground(x + 90 + shift) * 0.7 - high + 1.6 * sin(x * 0.021 + shift))) }
            p.addLine(to: P(x: Self.reach, y: 2)); p.closeSubpath()
        }, hex, l)
    }
    func grass(_ l: CALayer, _ dark: UInt32, _ light: UInt32) {
        hills(l, dark)
        for (n, hex) in [dark, light].enumerated() {
            stroke(path { p in
                for i in 0..<Int(Self.reach / 2.6) {
                    let x = -Self.reach + CGFloat(i) * 5.2 + CGFloat(n) * 2.6 + .random(in: -1.4...1.4)
                    p.move(to: P(x: x, y: 0)); p.addLine(to: P(x: x + .random(in: -1.8...1.8), y: -ground(x) - .random(in: 0.6...2.8)))
                }
            }, hex, 1.2, l)
        }
    }
    func snow(_ l: CALayer, _ n: Int) {
        for i in 0..<n {
            let r = CGFloat([2.6, 1.5, 1.9, 1.2][i % 4]), f = CALayer()
            f.backgroundColor = c(0xFFFFFF, r > 2 ? 0.95 : 0.7); f.bounds = CGRect(x: 0, y: 0, width: r, height: r); f.cornerRadius = r / 2
            l.addSublayer(f)
            let x = -Self.reach + (CGFloat(i) + 0.5) * 2 * Self.reach / CGFloat(n) + .random(in: -4...4), s = CGFloat.random(in: 4...9)
            loop(f, "position", [at(x, -40), at(x + s, -26), at(x - s * 0.3, -12), at(x + s * 0.6, 2)], every: Double(9.5 - r * 1.6) + .random(in: 0...1.5), .linear)
        }
    }
    func hearts(_ l: CALayer, _ n: Int) {
        for i in 0..<n {
            let k = CGFloat.random(in: 3.4...6.4), f = fill(Shapes.heart(CGRect(x: -k / 2, y: -k / 2, width: k, height: k * 0.93)), [0xFF5C7C, 0xFF9DAE, 0xFFC9D2][i % 3], l)
            let x = -300 + CGFloat(i) * 600 / CGFloat(n - 1) + .random(in: -10...10), d = Double.random(in: 7...11), p = Double.random(in: 0...1)
            loop(f, "position", [at(x, 4), at(x + 6, -10), at(x - 5, -24), at(x + 3, -38)], every: d, .linear, phase: p)
            loop(f, "opacity", [0, 0.95, 0.8, 0], every: d, times: [0, 0.2, 0.7, 1], .linear, phase: p)
        }
    }
    func fog(_ l: CALayer) {
        for i in 0..<7 {
            let g = CAGradientLayer(), x = CGFloat(i) * 100 - 300
            g.type = .radial; g.colors = [c(0xB9A5E0, 0.34), c(0xB9A5E0, 0)]; g.startPoint = P(x: 0.5, y: 0.5); g.endPoint = P(x: 1, y: 1)
            g.bounds = CGRect(x: 0, y: 0, width: 130, height: 15); g.position = P(x: x, y: -5); l.addSublayer(g)
            loop(g, "position.x", [x - 26, x + 26, x - 26], every: .random(in: 11...17))
        }
    }

    // MARK: Christmas

    func pine(_ x: CGFloat, _ h: CGFloat, isLit: Bool = false, in l: CALayer) {
        let g = stand(x, in: l), w = h * 0.62
        fill(box(-1, -h * 0.16, 2, h * 0.16 + 1), 0x6B442C, g)
        for (i, f) in ([(0.12, 1), (0.36, 0.78), (0.6, 0.54)] as [(CGFloat, CGFloat)]).enumerated() {
            let y = -h * f.0, t = -h * min(1, f.0 + 0.42), s = w / 2 * f.1
            fill(poly([(-s, y), (s, y), (0, t)]), [0x1F6B41, 0x27804E, 0x31965C][i], g)
            // Snow on the branches.
            fill(poly([(0, t), (s * 0.5, (y + t) / 2 + 0.4), (s * 0.16, (y + t) / 2 - 0.6), (-s * 0.2, (y + t) / 2 + 1), (-s * 0.5, (y + t) / 2)]), 0xEAF2FF, g)
        }
        guard isLit else { return }
        let star = fill(Shapes.star(P(x: 0, y: -h - 0.6), 3), 0xFFD84F, g, glow: 3); loop(star, "opacity", [1, 0.6, 1], every: 2.2)
        for (i, v) in ([(-0.36, 0.17), (0.02, 0.2), (0.34, 0.16), (-0.18, 0.4), (0.2, 0.42), (-0.03, 0.62)] as [(CGFloat, CGFloat)]).enumerated() {
            let hex: UInt32 = [0xFF4B3E, 0xFFC93C, 0x4AA8FF, 0xFFC93C, 0xFF4B3E, 0x7CF0A0][i]
            let b = fill(oval(v.0 * w, -h * v.1, 1.9, 1.9), hex, g, glow: 2); loop(b, "opacity", [1, 1, 0.2, 1], every: 1.8, times: [0, 0.4, 0.6, 1], phase: Double(i % 3) / 3)
        }
    }
    func cabin(_ x: CGFloat, in l: CALayer) {
        let g = stand(x, in: l)
        for i in 0..<3 {
            let s = fill(oval(0, 0, 4, 4), 0xC9D6EA, g); s.opacity = 0
            loop(s, "position", [at(6.2, -18), at(8.6, -24), at(7.4, -33)], every: 4.5, .linear, phase: Double(i) / 3); loop(s, "opacity", [0, 0.6, 0], every: 4.5, .linear, phase: Double(i) / 3); loop(s, "transform.scale", [0.4, 1, 1.7], every: 4.5, .linear, phase: Double(i) / 3)
        }
        fill(box(4.6, -18.5, 3.4, 7), 0x8C4A38, g); fill(box(4, -19.4, 4.6, 1.8, 0.8), 0xF4F8FF, g)
        fill(box(-10.5, -9.6, 21, 10.6), 0x8A5836, g)
        for y in [-7, -4.4, -1.8] as [CGFloat] { line([(-10, y), (10, y)], 0x6E4328, 0.7, g) }
        fill(poly([(-13.4, -8.8), (0, -18.4), (13.4, -8.8)]), 0xF4F8FF, g); fill(poly([(-9, -8.8), (0, -15), (9, -8.8)]), 0x754628, g)
        fill(box(-2.2, -7, 4.6, 8, 0.8), 0xB8372F, g); fill(oval(1.2, -3, 0.9, 0.9), 0xFFD46B, g)
        for wx in [-8, 4.6] as [CGFloat] { let w = fill(box(wx, -7, 3.8, 3.8, 0.6), 0xFFD27A, g, glow: 3); loop(w, "opacity", [1, 0.78, 1, 0.9, 1], every: 3.4); line([(wx + 1.9, -7), (wx + 1.9, -3.2)], 0x754628, 0.6, g) }
    }
    func snowman(_ x: CGFloat, in l: CALayer) {
        let g = stand(x, scale: 0.92, in: l)
        line([(-3, -6.4), (-6.8, -9)], 0x7A5238, 1, g); let arm = group(3, -6.4, in: g); line([(0, 0), (4, -3)], 0x7A5238, 1, arm)
        loop(arm, "transform.rotation.z", [0, -0.7, 0.1, -0.7, 0, 0], every: 6, times: [0, 0.06, 0.12, 0.18, 0.24, 1])
        fill(oval(0, -3, 8.4, 7.6), 0xFFFFFF, g); fill(oval(0, -8.6, 6, 5.6), 0xFFFFFF, g)
        line([(-2.6, -6.4), (2.6, -6.4), (3.4, -3.8)], 0xE0453B, 1.5, g)
        for d in [-1, 1.2] as [CGFloat] { fill(oval(d, -9.4, 0.9, 0.9), 0x20242C, g) }
        fill(poly([(0, -8.8), (3.8, -8), (0, -7.6)]), 0xF58A2C, g)
        fill(box(-3.2, -11.8, 6.4, 1.2, 0.4), 0x2A2E38, g); fill(box(-2, -14.6, 4, 3.2, 0.4), 0x2A2E38, g)
    }
    func gift(_ x: CGFloat, _ hex: UInt32, in l: CALayer) {
        let g = stand(x, in: l)
        fill(box(-2.8, -5, 5.6, 5.4, 0.6), hex, g); fill(box(-0.6, -5, 1.2, 5.4), 0xFFF1CF, g)
        fill(oval(-1.3, -5.7, 2.4, 1.6), 0xFFF1CF, g); fill(oval(1.3, -5.7, 2.4, 1.6), 0xFFF1CF, g)
    }

    // MARK: Cities

    func skyline(_ l: CALayer, _ hex: UInt32, windows: UInt32, low: CGFloat) {
        let p = CGMutablePath(); var x = -Self.reach, i = low > 0 ? 3 : 0, spots: [(CGFloat, CGFloat)] = []
        while x < Self.reach {
            let w: CGFloat = [13, 10, 16, 9, 12][i % 5], under = abs(x + w / 2) < 92
            let h: CGFloat = [13, 19, 10, 22, 15, 11, 18][i % 7] * (under ? 0.6 : 1) + (low > 0 ? (under ? 2 : low) : 0)
            p.addRect(CGRect(x: x, y: -h, width: w - (low > 0 ? 0 : 1.4), height: h + 2))
            if i % 4 == 1 { p.addRect(CGRect(x: x + w / 2 - 1, y: -h - 3, width: 0.9, height: 3)) }
            var y = -h + 2.6
            while y < -4 { for k in 0..<Int((w - 3) / 3.1) where (i * 3 + k * 5 + Int(-y)) % 3 != 0 { spots.append((x + 1.6 + CGFloat(k) * 3.1, y)) }; y += 3.4 }
            x += w; i += 1
        }
        fill(p, hex, l)
        guard windows != 0 else { return }
        // Four groups of windows that light up and go dark in turn.
        for n in 0..<4 {
            let q = CGMutablePath(); for (j, s) in spots.enumerated() where j % 4 == n { q.addRect(CGRect(x: s.0, y: s.1, width: 1.5, height: 1.8)) }
            let w = fill(q, n == 3 ? 0x9FD0FF : windows, l); if n > 0 { loop(w, "opacity", [1, 1, 0.25, 0.25, 1], every: 9 + Double(n) * 3, times: [0, 0.5, 0.54, 0.96, 1]) }
        }
    }
    func clockTower(_ x: CGFloat, in l: CALayer) {
        let g = group(x, -3, in: l)
        fill(box(-5, -17, 10, 18), 0x5B6CC4, g); fill(poly([(-6, -17), (0, -23.4), (6, -17)]), 0x7C8CE0, g)
        fill(oval(0, -12, 7.6, 7.6), 0xFFF3CF, g, glow: 2.5)
        // It shows the real time, near enough.
        let now = Calendar.current.dateComponents([.hour, .minute], from: Date()), m = Double(now.minute!) / 60
        for (turn, r) in [((Double(now.hour! % 12) + m) / 12, 1.9), (m, 2.9)] as [(Double, CGFloat)] {
            let a = CGFloat(turn) * 2 * .pi, x = r * sin(a), y = r * cos(a)
            line([(0, -12), (x, -12 - y)], 0x2A3266, 0.9, g)
        }
        for y in [-6, -2.6] as [CGFloat] { fill(box(-1.2, y, 2.4, 2.4, 1), 0xFFD98A, g) }
    }
    /// One that goes off over and over.
    func firework(_ x: CGFloat, _ y: CGFloat, _ hex: UInt32, _ r: CGFloat, every d: Double, in l: CALayer) {
        let phase = Double.random(in: 0...1), up = 0.10, open = 0.13, end = 0.30
        let rocket = fill(oval(0, 0, 1.5, 3), hex, l); rocket.position = P(x: x, y: 0); rocket.opacity = 0
        loop(rocket, "position.y", [-4, y, y], every: d, times: [0, up, 1], .out, phase: phase); loop(rocket, "opacity", [0, 1, 1, 0, 0], every: d, times: [0, 0.01, up, up + 0.005, 1], .linear, phase: phase)
        let ray = rays(x, y, hex, r, in: l)
        loop(ray, "strokeEnd", [0, 0, 1, 1, 1], every: d, times: [0, up, open + 0.07, end, 1], .out, phase: phase); loop(ray, "strokeStart", [0, 0, 0.15, 1, 1], every: d, times: [0, up, open + 0.05, end, 1], .out, phase: phase)
        loop(ray, "opacity", [0, 0, 1, 1, 0, 0], every: d, times: [0, up, up + 0.01, open + 0.08, end, 1], .linear, phase: phase)
    }
    func rays(_ x: CGFloat, _ y: CGFloat, _ hex: UInt32, _ r: CGFloat, in l: CALayer) -> CAShapeLayer {
        let s = stroke(path { p in for i in 0..<12 { let a = CGFloat(i) * .pi / 6, k = i % 2 == 0 ? r : r * 0.68; p.move(to: P(x: cos(a) * 1.4, y: sin(a) * 1.4)); p.addLine(to: P(x: cos(a) * k, y: sin(a) * k)) } }, hex, 1.2, l)
        // One path would open ray after ray, so each has a layer that copies its movement.
        s.removeFromSuperlayer(); s.path = path { p in p.move(to: P(x: 1.4, y: 0)); p.addLine(to: P(x: r, y: 0)) }; s.opacity = 0
        let many = CAReplicatorLayer(); many.position = P(x: x, y: y); many.instanceCount = 11; many.instanceTransform = CATransform3DMakeRotation(2 * .pi / 11, 0, 0, 1)
        many.addSublayer(s); l.addSublayer(many)
        return s
    }
    func city(_ l: CALayer, far: UInt32, near: UInt32) {
        func dome(_ p: CGMutablePath, _ x: CGFloat, _ b: CGFloat, _ r: CGFloat) {
            // Slightly onion-shaped, with a point.
            p.move(to: P(x: x - r, y: b)); p.addCurve(to: P(x: x, y: b - r * 1.5), control1: P(x: x - r * 1.25, y: b - r * 0.9), control2: P(x: x - r * 0.25, y: b - r * 1.05))
            p.addCurve(to: P(x: x + r, y: b), control1: P(x: x + r * 0.25, y: b - r * 1.05), control2: P(x: x + r * 1.25, y: b - r * 0.9)); p.closeSubpath()
            p.addRect(CGRect(x: x - 0.5, y: b - r * 1.5 - 2, width: 1, height: 3))
        }
        func minaret(_ p: CGMutablePath, _ x: CGFloat, _ h: CGFloat) {
            p.addRect(CGRect(x: x - 1.4, y: -h, width: 2.8, height: h + 1)); p.addRect(CGRect(x: x - 2.4, y: 4 - h, width: 4.8, height: 1.4))
            p.addLines(between: [P(x: x - 1.9, y: 0.3 - h), P(x: x, y: -4.6 - h), P(x: x + 1.9, y: 0.3 - h)]); p.closeSubpath()
        }
        let tall: [CGFloat] = [8, 11, 7, 10, 6.5, 12, 9]; var spots: [(CGFloat, CGFloat)] = []
        for (hex, isBack) in [(far, true), (near, false)] {
            let p = CGMutablePath(); var x = -Self.reach - (isBack ? 5 : 0), i = isBack ? 2 : 0
            while x < Self.reach {
                let w: CGFloat = [14, 11, 17, 12][i % 4], h = tall[i % 7] + (isBack ? 4.5 : 0)
                p.addRect(CGRect(x: x, y: -h, width: w - (isBack ? 0 : 1.2), height: h + 2))
                if isBack, i % 3 == 0 { dome(p, x + w / 2, -h, 4) }
                if !isBack { for k in 0..<2 where (i + k) % 3 != 0 { spots.append((x + 3 + CGFloat(k) * 4.6, -h + 2.2)) } }
                x += w; i += 1
            }
            if !isBack {
                for (x, r) in [(133, 8), (-46, 4.4), (48, 4.4), (-232, 8.4), (236, 7)] as [(CGFloat, CGFloat)] {
                    dome(p, x, -9.4, r); p.addRect(CGRect(x: x - r - 1.5, y: -9.6, width: 2 * r + 3, height: 11)); spots += [(x - 2.6, -7), (x + 1.4, -7)]
                    if r > 5 { minaret(p, x - r - 5, 19); minaret(p, x + r + 5, 19); spots += [(x - r - 5.6, -13), (x + r + 4.4, -13)] }
                }
            }
            fill(p, hex, l)
        }
        for n in 0..<3 {
            let q = CGMutablePath(); for (j, s) in spots.enumerated() where j % 3 == n { q.addRoundedRect(in: CGRect(x: s.0, y: s.1, width: 1.7, height: 2.5), cornerWidth: 0.8, cornerHeight: 0.8) }
            let w = fill(q, 0xFFCF73, l, glow: 1.5); loop(w, "opacity", [1, 0.7, 1, 0.85, 1], every: 4 + Double(n) * 1.7)
        }
    }
    private func rope(_ l: CALayer, _ hex: UInt32, hang: (CGFloat, CGFloat, Int) -> Void) {
        // From pole to pole, low under the notch.
        let step: CGFloat = 44, top: CGFloat = -17
        var n = 0
        for x in stride(from: -Self.reach, to: Self.reach, by: step) {
            stroke(path { p in p.move(to: P(x: x, y: top)); p.addQuadCurve(to: P(x: x + step, y: top), control: P(x: x + step / 2, y: top + 5)) }, hex, 0.6, l)
            for f in [0.25, 0.5, 0.75] as [CGFloat] { hang(x + step * f, top + 5 * 2 * f * (1 - f), n); n += 1 }
        }
    }
    func lanterns(_ l: CALayer) {
        let colors: [UInt32] = [0xF2A33C, 0x39B8A8, 0xE8597B]
        rope(l, 0x8E86D8) { x, y, n in
            let g = group(x, y, scale: n % 3 == 1 ? 0.62 : 0.46, in: l)
            lantern(g, colors[n % 3]); loop(g, "transform.rotation.z", [0.14, -0.14, 0.14], every: 4.2, phase: Double(n % 5) / 5)
        }
    }
    func lantern(_ l: CALayer, _ hex: UInt32) {
        fill(poly([(-2.8, 3.4), (0, 0.4), (2.8, 3.4)]), 0xE9BE5A, l)
        fill(poly([(-3, 3.5), (3, 3.5), (3.9, 6.5), (2.4, 10.5), (-2.4, 10.5), (-3.9, 6.5)]), hex, l, glow: 3)
        fill(poly([(-1.1, 3.9), (1.1, 3.9), (1.5, 6.5), (0.9, 10.1), (-0.9, 10.1), (-1.5, 6.5)]), 0xFFF1BF, l); fill(box(-2.8, 10.1, 5.6, 1.4, 0.4), 0xE9BE5A, l)
    }
    func bunting(_ l: CALayer) {
        let colors: [UInt32] = [0xFFD46B, 0xFF7E93, 0x8FE0FF, 0xFFFFFF, 0x9BE28A]
        rope(l, 0xBFEFEA) { x, y, n in
            let g = group(x, y, in: l); fill(poly([(-2.4, 0), (2.4, 0), (0, 4.6)]), colors[n % 5], g)
            loop(g, "transform.rotation.z", [0.3, -0.25, 0.3], every: 2.6, phase: Double(n % 7) / 7)
        }
    }
    func wheel(_ x: CGFloat, in l: CALayer) {
        let g = group(x, -13.4, in: l)
        line([(-6, 11), (0, 0), (6, 11)], 0xBFEFEA, 1.1, g)
        let r = group(in: g); stroke(oval(0, 0, 20, 20), 0xBFEFEA, 1, r)
        for i in 0..<8 { let a = CGFloat(i) * .pi / 4; let x = 10 * cos(a), y = 10 * sin(a), hex: UInt32 = [0xFFD46B, 0xFF7E93, 0x8FE0FF, 0xFFFFFF][i % 4]; line([(0, 0), (x, y)], 0x6FC3C0, 0.6, r); fill(oval(x, y, 3.4, 3.4), hex, r, glow: 1) }
        loop(r, "transform.rotation.z", [0, 2 * Double.pi], every: 16, .linear)
    }
    func palm(_ x: CGFloat, _ h: CGFloat, in l: CALayer) {
        let g = stand(x, in: l)
        stroke(path { p in p.move(to: .zero); p.addQuadCurve(to: P(x: 1.6, y: -h * 0.8), control: P(x: -1.8, y: -h * 0.45)) }, 0x9A6A42, 1.8, g)
        let top = group(1.6, -h * 0.8, in: g)
        for (dx, dy) in [(-7.4, 2.2), (-6.4, -2), (-1.4, -4.4), (4.6, -3.6), (7.8, -0.2), (6.4, 3)] as [(CGFloat, CGFloat)] {
            stroke(path { p in p.move(to: .zero); p.addQuadCurve(to: P(x: dx, y: dy), control: P(x: dx * 0.55, y: dy - 3.2)) }, dx < 0 ? 0x2F8A55 : 0x3FA568, 1.7, top)
        }
        fill(oval(0, 1, 2, 2), 0xB8743A, top); loop(top, "transform.rotation.z", [0.07, -0.07, 0.07], every: 5)
    }

    // MARK: Hills and meadows

    func heartTree(_ x: CGFloat, _ h: CGFloat, in l: CALayer) {
        let g = stand(x, in: l), w = h * 0.66
        line([(0, 0), (0, -h * 0.5)], 0x7A4A44, 1.7, g)
        let top = group(0, -h * 0.36, in: g)
        fill(Shapes.heart(CGRect(x: -w / 2, y: -h * 0.62, width: w, height: h * 0.64)), Int(x) % 2 == 0 ? 0xF0567A : 0xFF7E9C, top); fill(oval(-w * 0.22, -h * 0.42, w * 0.2, h * 0.12), 0xFFC2CE, top)
        loop(top, "transform.rotation.z", [0.06, -0.06, 0.06], every: 4)
    }
    func tulip(_ x: CGFloat, _ hex: UInt32, in l: CALayer) {
        let g = stand(x, in: l), h = CGFloat.random(in: 3...5)
        line([(0, 1), (0, -h)], 0x4C9A5B, 0.9, g)
        fill(path { p in p.move(to: P(x: -1.6, y: -h - 2.6)); p.addLine(to: P(x: -0.6, y: -h - 1.6)); p.addLine(to: P(x: 0, y: -h - 2.9)); p.addLine(to: P(x: 0.6, y: -h - 1.6)); p.addLine(to: P(x: 1.6, y: -h - 2.6)); p.addQuadCurve(to: P(x: -1.6, y: -h - 2.6), control: P(x: 0, y: -h + 2.4)) }, hex, g)
    }
    func daisy(_ x: CGFloat, _ hex: UInt32, in l: CALayer) {
        let g = stand(x, in: l), h = CGFloat.random(in: 2.4...5)
        line([(0, 1), (0, -h)], 0x6BBF6E, 0.8, g)
        for i in 0..<5 { let a = CGFloat(i) * 2 * .pi / 5, dx = 1.2 * cos(a), dy = 1.2 * sin(a); fill(oval(dx, dy - h, 1.6, 1.6), hex, g) }; fill(oval(0, -h, 1.3, 1.3), 0xF2A33C, g)
    }
    func fence(_ a: CGFloat, _ b: CGFloat, in l: CALayer) {
        for x in stride(from: a, through: b, by: 6) { let g = stand(x, in: l); fill(poly([(-1.3, 0), (-1.3, -7), (0, -8.6), (1.3, -7), (1.3, 0)]), 0xF1E8DC, g); if x + 6 <= b { for y in [-5.6, -2.8] as [CGFloat] { line([(1.3, y), (4.8, y - ground(x + 6) + ground(x))], 0xD9CBB9, 1, g) } } }
    }
    func windmill(_ x: CGFloat, in l: CALayer) {
        let g = stand(x, in: l)
        fill(poly([(-5, 1), (-3.2, -13), (3.2, -13), (5, 1)]), 0xF1E8DC, g); fill(poly([(-4, -12.6), (0, -17), (4, -12.6)]), 0xC75B4A, g); fill(box(-1.4, -4, 2.8, 5, 1.2), 0x8A5836, g)
        let s = group(0, -12.6, in: g)
        for i in 0..<4 { let b = group(in: s); b.transform = CATransform3DMakeRotation(CGFloat(i) * .pi / 2, 0, 0, 1); line([(0, 0), (0, -10)], 0x8A5836, 0.8, b); fill(box(0, -10, 2.6, 7), 0xFFF7EA, b, alpha: 0.92) }
        loop(s, "transform.rotation.z", [0, 2 * Double.pi], every: 9, .linear); fill(oval(0, -12.6, 2, 2), 0x8A5836, g)
    }
    func church(_ x: CGFloat, in l: CALayer) {
        let g = stand(x, in: l)
        fill(box(-9, -9, 18, 10), 0xF7F4EE, g); fill(box(-13.6, -14, 4.6, 15), 0xF7F4EE, g)
        for (cx, r, b) in [(0, 6, -9), (-11.3, 2.5, -14)] as [(CGFloat, CGFloat, CGFloat)] {
            fill(path { $0.addArc(center: P(x: cx, y: b), radius: r, startAngle: .pi, endAngle: 0, clockwise: false); $0.closeSubpath() }, 0x2F7BD0, g)
            line([(cx, b - r), (cx, b - r - 3.8)], 0xF2CE7A, 0.8, g); line([(cx - 1.2, b - r - 2.6), (cx + 1.2, b - r - 2.6)], 0xF2CE7A, 0.8, g)
        }
        fill(box(-1.8, -5, 3.6, 6, 1.7), 0x2F7BD0, g); for wx in [-6, 4.4] as [CGFloat] { let w = fill(box(wx, -6, 1.8, 3, 0.8), 0xFFD27A, g, glow: 2); loop(w, "opacity", [1, 0.7, 1], every: 3) }
    }
    func candle(_ x: CGFloat, in l: CALayer) {
        let g = stand(x, in: l); fill(box(-0.9, -7, 1.8, 8, 0.5), 0xFFF3DC, g)
        let f = group(0, -7, in: g); fill(path { p in p.move(to: P(x: 0, y: -4)); p.addQuadCurve(to: P(x: 0, y: 0), control: P(x: 2.8, y: -0.4)); p.addQuadCurve(to: P(x: 0, y: -4), control: P(x: -2.8, y: -0.4)) }, 0xFFB52E, f, glow: 3)
        loop(f, "transform.scale", [1, 1.18, 0.9, 1.1, 1], every: 1.3)
    }
    func butterfly(from x: CGFloat, _ hex: UInt32, in l: CALayer) {
        let g = group(x, -14, in: l), d = Double.random(in: 13...18)
        loop(g, "position", [at(x, -13), at(x + 14, -21), at(x + 30, -11), at(x + 44, -19), at(x + 26, -24), at(x + 10, -10), at(x, -13)], every: d)
        for s in [-1, 1] as [CGFloat] { let w = group(in: g); fill(oval(s * 1.8, -1, 3, 3.4), hex, w); fill(oval(s * 1.4, 1.2, 2.2, 2.2), hex, w, alpha: 0.8); loop(w, "transform.scale.x", [1, 0.25, 1], every: 0.36, phase: 0) }
        fill(box(-0.4, -1.8, 0.8, 3.8, 0.4), 0x3A2A1E, g)
    }
    func egg(_ l: CALayer, _ color: UInt32, _ band: UInt32, clip: CGPath? = nil) {
        let g = CALayer(); l.addSublayer(g)
        let m = CAShapeLayer(); m.path = clip ?? eggShape; g.mask = m
        fill(box(-10, -14, 20, 18), color, g)
        stroke(path { p in p.move(to: P(x: -7, y: -5)); for i in 0..<7 { p.addLine(to: P(x: -7 + CGFloat(i + 1) * 2, y: i % 2 == 0 ? -7.4 : -5)) } }, band, 1.2, g)
        for x in [-2.6, 0, 2.6] as [CGFloat] { fill(oval(x, -2.6, 1.3, 1.3), band, g) }
        fill(oval(-1.8, -9, 1.6, 2.6), 0xFFFFFF, g, alpha: 0.5)
    }
    var eggShape: CGPath {
        path { p in p.move(to: P(x: 0, y: -12)); p.addCurve(to: P(x: 0, y: 0), control1: P(x: 4.6, y: -12), control2: P(x: 7.4, y: 0)); p.addCurve(to: P(x: 0, y: -12), control1: P(x: -7.4, y: 0), control2: P(x: -4.6, y: -12)) }
    }

    // MARK: Desert

    func tent(_ x: CGFloat, in l: CALayer) {
        let g = stand(x, in: l)
        fill(poly([(-14, 1), (0, -15), (14, 1)]), 0xE8D9BE, g); for d in [-1, 1] as [CGFloat] { fill(poly([(d * 5.6, 1), (0, -15), (d * 9.6, 1)]), 0xC2493D, g) }
        fill(poly([(-3, 1), (0, -8), (3, 1)]), 0xFFC465, g, glow: 3)
        line([(0, -15), (0, -18.6)], 0x8A5836, 0.8, g); let f = fill(poly([(0, 0), (5, 1.6), (0, 3.2)]), 0x39B8A8, group(0, -18.8, in: g)); loop(f, "transform.scale.x", [1, 0.6, 1], every: 1.8)
    }
    func fire(_ x: CGFloat, in l: CALayer) {
        let g = stand(x, in: l); line([(-3, 0), (3, -1.4)], 0x6B442C, 1.2, g); line([(3, 0), (-3, -1.4)], 0x6B442C, 1.2, g)
        for (i, v) in ([(0xFF7A2E, 7), (0xFFD15C, 4.4)] as [(UInt32, CGFloat)]).enumerated() {
            let f = group(0, -1, in: g), h = v.1
            fill(path { p in p.move(to: P(x: 0, y: -h)); p.addQuadCurve(to: P(x: 0, y: 0), control: P(x: h * 0.75, y: -h * 0.1)); p.addQuadCurve(to: P(x: 0, y: -h), control: P(x: -h * 0.75, y: -h * 0.1)) }, v.0, f, glow: 3)
            loop(f, "transform.scale.y", [1, 1.25, 0.85, 1.15, 1], every: 0.9 + Double(i) * 0.3)
        }
    }
    func bush(_ x: CGFloat, in l: CALayer) { let g = stand(x, in: l); for d in [-2.4, 0, 2.4] as [CGFloat] { line([(0, 0), (d, -3.6 + abs(d) * 0.4)], 0x6E8F4A, 1, g) } }

    // MARK: Graveyard

    func deadTree(_ x: CGFloat, in l: CALayer) {
        let g = stand(x, in: l)
        for (v, w) in [([(0, 1), (-0.6, -9), (1.4, -14)], 2.2), ([(-0.5, -7), (-5, -12), (-5.6, -17)], 1.2), ([(-3.4, -10.4), (-8.6, -11.6)], 0.9), ([(1, -12), (6, -16), (6.4, -20)], 1.2), ([(4, -14.4), (9.4, -14.6)], 0.9), ([(1.4, -14), (0, -20)], 1)] as [([(CGFloat, CGFloat)], CGFloat)] { line(v, 0x7A5CA8, w, g) }
        // An owl that looks around.
        let o = group(9, -14.8, in: g); fill(oval(0, -2.2, 3.8, 4.8), 0xB08BD8, o); for d in [-0.9, 0.9] as [CGFloat] { let e = fill(oval(d, -3.2, 1.4, 1.4), 0xFFE58A, o, glow: 1); loop(e, "opacity", [1, 1, 0, 1, 1], every: 4.4, times: [0, 0.7, 0.73, 0.76, 1], phase: 0) }
    }
    func haunted(_ x: CGFloat, in l: CALayer) {
        let g = stand(x, in: l)
        fill(box(-9, -10, 18, 11), 0x5A3A8C, g); fill(box(-3, -16, 7, 8), 0x5A3A8C, g); fill(box(7, -14, 4.4, 15), 0x6B47A3, g)
        fill(poly([(-10.6, -9.6), (-7, -14.4), (-1.6, -14.4), (0, -9.6)]), 0x3F2768, g); fill(poly([(-4.4, -15.6), (0.6, -22.6), (5.4, -15.6)]), 0x3F2768, g); fill(poly([(5.8, -13.6), (9.2, -20.4), (12.6, -13.6)]), 0x3F2768, g)
        fill(box(-1.6, -5, 3.4, 6, 1.6), 0x24153F, g)
        for (i, v) in ([(-7, -7.6), (3.4, -7.6), (-0.8, -13.4), (8, -10.6)] as [(CGFloat, CGFloat)]).enumerated() { let w = fill(box(v.0, v.1, 2.4, 3, 0.4), 0xFFB52E, g, glow: 2.4); loop(w, "opacity", [1, 0.4, 0.95, 0.1, 1, 1], every: 3.4 + Double(i), times: [0, 0.05, 0.1, 0.16, 0.2, 1]) }
    }
    func grave(_ x: CGFloat, isCross: Bool, in l: CALayer) {
        let g = stand(x, in: l); g.transform = CATransform3DMakeRotation(CGFloat(Int(x) % 3) * 0.07, 0, 0, 1)
        if isCross { line([(0, 1), (0, -8.4)], 0x9C93B5, 1.8, g); line([(-2.6, -5.8), (2.6, -5.8)], 0x9C93B5, 1.8, g) } else { fill(path { $0.addPath(self.box(-3, -8, 6, 9, 3)); $0.addRect(CGRect(x: -3, y: -4, width: 6, height: 5)) }, 0x9C93B5, g); line([(-1.2, -4.8), (1.2, -4.8)], 0x6B6285, 0.8, g); line([(-1.2, -3), (1.2, -3)], 0x6B6285, 0.8, g) }
    }
    func pumpkin(_ x: CGFloat, _ s: CGFloat, in l: CALayer) {
        let g = stand(x, scale: s, in: l)
        fill(poly([(-1, -12.6), (0.6, -17), (2.8, -16.4), (1.8, -12.6)]), 0x6C9E47, g)
        for (dx, hex) in [(-5.6, 0xD9650F), (5.6, 0xD9650F), (-2.8, 0xF07F1C), (2.8, 0xF07F1C), (0, 0xF7871F)] as [(CGFloat, UInt32)] { fill(oval(dx, -7, 9, 13.6), hex, g) }
        let f = group(in: g)
        for d in [-1, 1] as [CGFloat] { fill(poly([(d * 1.6, -7.6), (d * 5.4, -7.6), (d * 3.4, -11)]), 0xFFE58A, f, glow: 2) }
        fill(poly([(-5.8, -5.6), (-3.4, -4.8), (-2.2, -6), (-0.6, -4.6), (1, -5.8), (2.6, -4.6), (3.8, -5.4), (5.8, -5.6), (3, -2), (-3, -2)]), 0xFFE58A, f, glow: 2)
        loop(f, "opacity", [1, 0.55, 0.95, 0.7, 1], every: .random(in: 1.4...2.4))
    }
}

// MARK: Beside the notch

extension Holiday {
    /// The few words worth a side: how long until midnight, the new year, the day of Ramadan.
    func words(at now: Date) -> String? {
        let g = Calendar(identifier: .gregorian)
        switch self {
        case .newYear:
            guard g.component(.month, from: now) == 12 else { return String(g.component(.year, from: now)) }
            // Previewed on another day, it shows the last evening.
            let isEve = g.component(.day, from: now) == 31
            let left = isEve ? Int((dates(in: g.component(.year, from: now))[0].start.addingTimeInterval(86400).timeIntervalSince(now) / 60).rounded(.up)) : 180
            return left >= 60 ? "\(left / 60)h \(left % 60)m" : "\(max(1, left))m"
        case .ramadan:
            var h = Calendar(identifier: .islamicUmmAlQura); h.timeZone = g.timeZone
            return "Day \(h.component(.month, from: now) == 9 ? h.component(.day, from: now) : 1)"
        default: return nil
        }
    }
    var hasWords: Bool { self == .newYear || self == .ramadan }
}

/// The holiday's words beside the notch, on a side that is free.
struct HolidayWords: View {
    let holiday: Holiday
    var body: some View {
        TimelineView(.everyMinute) { c in
            HStack(spacing: 5) {
                if holiday == .ramadan { Path(Shapes.crescent(CGPoint(x: 6.5, y: 6.5), 6)).fill(Color(red: 1, green: 0.89, blue: 0.63)).frame(width: 12, height: 13) }
                Text(holiday.words(at: c.date) ?? "").font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(Color(nsColor: NSColor(holiday.tint).blended(withFraction: 0.45, of: .white) ?? .white))
            }
        }
        .accessibilityElement(children: .combine).accessibilityLabel(holiday.name)
    }
}
