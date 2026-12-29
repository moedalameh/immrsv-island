// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

enum PetAct: Equatable {
    case idle, walk, run, follow, sleep, eat, play, pounce, spin, groom, stretch, yawn, wave, cheer, groove
    /// Makes room for something that needs its place.
    case makeWay
    /// How a feeling shows.
    case beg, mope, doze
    /// Comes to get you, beside the notch.
    case call
    /// Lies still, to save power.
    case lieDown
    /// Runs after a ball thrown to this x.
    case fetch
}

/// What is going on around the pet. Anything but `free` interrupts what it is doing.
enum PetMood: Equatable { case free, waiting, music, hello }

struct PetCommand: Equatable { let id = UUID(); let act: PetAct }

/// Where a pet lives: the strip around the notch, or its room on the Home page.
struct PetScene: NSViewRepresentable {
    enum Place: Equatable { case notch(width: CGFloat, side: CGFloat, bothSides: Bool), room }
    let kind: PetKind
    let place: Place
    var mood = PetMood.free
    var command: PetCommand?
    let isActive: Bool
    /// Keeps still beside the notch while the Mac is short on something.
    var isCalm = false
    /// Stays in the middle of its room, for a hello above a text.
    var isCentered = false
    /// The feelings it acts on. A preview has none.
    var mind: PetMind?

    func makeNSView(context: Context) -> PetView { PetView() }
    func updateNSView(_ v: PetView, context: Context) { v.update(self) }
    static func dismantleNSView(_ v: PetView, coordinator: ()) { v.stop() }
}

/// Decides what the pet does next. It only wakes up between activities; the motion itself is Core Animation.
@MainActor
final class PetView: NSView {
    private var rig: PetRig?
    private var scene: PetScene?
    private var lastSize = CGSize.zero
    private var task: Task<Void, Never>?
    private let props = CALayer(), thought = CALayer()
    private var thinks: (feeling: PetFeeling, isUrgent: Bool, side: CGFloat)?
    private var x: CGFloat = 0
    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        props.zPosition = 1
        layer?.addSublayer(props)
        thought.zPosition = 2; layer?.addSublayer(thought)
        setAccessibilityHidden(true)
    }
    required init?(coder: NSCoder) { fatalError() }

    private var isRoom: Bool { scene?.place == .room }
    private var scale: CGFloat { isRoom ? min(1.5, bounds.height / 84) : 0.5 }
    private var floor: CGFloat { isRoom ? bounds.height - 14 * min(1, bounds.height / 100) : bounds.height - 3.5 }

    /// The places where the pet can be seen. Between them it walks behind the camera.
    private var spans: [ClosedRange<CGFloat>] {
        guard case .notch(let w, let side, let both) = scene?.place else {
            if scene?.isCentered == true { return [bounds.midX...bounds.midX] }
            // Room for its head when it stands facing the edge.
            let m = 46 * scale
            return [m...max(m + 1, bounds.width - m)]
        }
        let mid = bounds.midX, right = mid + w / 2 + 23...mid + w / 2 + side - 23
        return both ? [mid - w / 2 - side + 23...mid - w / 2 - 23, right] : [right]
    }

    /// Beside the notch it rests in the middle of its side.
    private func center(near v: CGFloat) -> CGFloat {
        let mids = spans.map { ($0.lowerBound + $0.upperBound) / 2 }
        return mids.min { abs($0 - v) < abs($1 - v) }!
    }

    func update(_ new: PetScene) {
        let old = scene
        scene = new
        if old?.kind != new.kind || rig == nil { rebuild() }
        guard bounds.width > 0 else { return }
        if !new.isActive { if old?.isActive == true { stop() }; return }
        let arrives = old?.isActive != true
        if let c = new.command, c != old?.command, old != nil { run(first: [c.act]); return }
        if arrives { greet(); return }
        if old?.place != new.place, !spans.contains(where: { $0.contains(current) }) { run(first: [.makeWay]); return }
        if old?.mood != new.mood || old?.place != new.place || old?.kind != new.kind || old?.isCalm != new.isCalm { run() }
    }

    /// What it does when it comes into view.
    private func greet() {
        guard isRoom else { run(); return }
        if feeling != .happy, feeling != .content { run(first: [.idle]); return }
        let slept = scene?.mind?.act == .sleep
        run(first: (slept ? [.stretch] : []) + [scene?.mood == .free ? .cheer : .idle])
    }

    override func layout() {
        super.layout()
        guard bounds.size != lastSize else { return }
        lastSize = bounds.size
        rebuild()
        if scene?.isActive == true { greet() }
    }

    private func rebuild() {
        guard let scene, bounds.width > 0 else { return }
        rig?.root.removeFromSuperlayer()
        let r = PetRig(scene.kind, scale: scale)
        rig = r
        r.feel(feeling); think(nil)
        layer?.addSublayer(r.root)
        x = clamped(x == 0 ? isRoom ? spans.last!.upperBound : center(near: bounds.maxX) : x)
        place(x)
    }

    private func clamped(_ v: CGFloat) -> CGFloat {
        let near = spans.min { abs(min(max(v, $0.lowerBound), $0.upperBound) - v) < abs(min(max(v, $1.lowerBound), $1.upperBound) - v) }!
        return min(max(v, near.lowerBound), near.upperBound)
    }
    private func place(_ v: CGFloat) {
        x = v
        CATransaction.begin(); CATransaction.setDisableActions(true)
        rig?.root.removeAnimation(forKey: "walk")
        rig?.root.position = CGPoint(x: v, y: floor)
        CATransaction.commit()
    }

    /// Where it is on screen right now, also in the middle of a walk.
    private var current: CGFloat { rig?.root.presentation()?.position.x ?? x }

    // MARK: Routine

    func stop() {
        task?.cancel(); task = nil
        // Keep what it was doing in place, so coming back does not start with a jump.
        place(clamped(current))
        rig?.rest(); clearProps(); think(nil)
        scene?.mind?.leave()
    }

    private func run(first: [PetAct] = []) {
        task?.cancel()
        if rig?.root.animation(forKey: "walk") != nil { place(current) }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { place(isRoom ? clamped(x) : center(near: x)); rig?.rest(); rig?.set(.sit, animated: false); rig?.eyes(.open); rig?.feel(feeling); clearProps(); think(feeling); return }
        task = Task { [weak self] in
            var queue = first, last = PetAct.idle
            while !Task.isCancelled {
                guard let self else { return }
                let act = queue.isEmpty ? self.next(after: last) : queue.removeFirst()
                if act == .sleep, last != .sleep, queue.isEmpty {
                    // A nap is many breaths, one at a time, and ends with a stretch.
                    queue = [.yawn] + Array(repeating: .sleep, count: self.isAsking ? 1 : .random(in: 5...10)) + [.stretch]
                    last = .sleep
                    continue
                }
                last = act
                self.scene?.mind?.begin(act)
                do { try await self.perform(act) } catch { return }
            }
        }
    }

    private func next(after last: PetAct) -> PetAct {
        if scene?.isCalm == true, !isRoom { return scene?.mood == .waiting && last != .wave && last != .lieDown ? .wave : .lieDown }
        switch scene?.mood ?? .free {
        case .waiting: return .wave
        case _ where !isRoom && scene?.mind?.callsNow() == true: return .call
        case .music: return isRoom && last == .groove ? .spin : .groove
        case .hello where last != .cheer: return .cheer
        default: break
        }
        if let mind = scene?.mind { return mind.next(isLively: isRoom, after: last, pointerIsNear: pointer != nil) }
        return [.idle, .idle, .walk, .groom, .cheer].randomElement()!
    }

    private func wait(_ s: Double) async throws { try await Task.sleep(for: .seconds(s)) }

    private func perform(_ act: PetAct) async throws {
        guard let rig else { return try await wait(5) }
        clearProps()
        rig.look(0, 0); gazed = .zero
        rig.feel(feeling)
        if !isRoom, act != .walk, act != .makeWay { try await settle(lying: act == .sleep || act == .lieDown) }
        // Beside the notch always, so one look is enough. In its room for as long as it sits still.
        think(!isRoom || [.beg, .mope, .doze, .idle, .yawn, .groom].contains(act) ? feeling : nil)
        if !isRoom { insist() }
        switch act {
        case .idle:
            rig.idle(isLively: isRoom)
            try await wait(isRoom ? .random(in: 1.2...2.4) : .random(in: 8...14))
        case .walk where !isRoom:
            // Off to somewhere, a look around, and back to the middle.
            let span = spans.randomElement()!, mid = center(near: span.lowerBound)
            let to = [span.lowerBound ... mid - 9, mid + 9 ... span.upperBound].randomElement()!
            try await go(to: .random(in: to), at: 24) { rig.walk() }
            rig.idle(isLively: false)
            try await wait(.random(in: 0.8...1.8))
            try await settle()
        case .walk: try await go(to: somewhere(), at: isRoom ? 46 : 24) { rig.walk() }
        case .run:
            for _ in 0..<Int.random(in: 1...3) { try await go(to: somewhere(far: true), at: 150) { rig.run() } }
        case .makeWay: try await go(to: isRoom ? clamped(current) : center(near: current), at: 280) { rig.run() }
        case .follow:
            for _ in 0..<4 {
                guard let p = pointer else { break }
                let to = clamped(p.x)
                if abs(to - x) > 14 { try await go(to: to, at: 150) { rig.run() } } else { rig.idle(isLively: true); gaze(); try await wait(0.7) }
            }
        case .call:
            // Across to the other side if it has both, else to the edge and back.
            let mid = center(near: x), span = spans.first { !$0.contains(x) } ?? spans[0]
            try await go(to: span.contains(x) ? (mid < bounds.midX ? span.lowerBound : span.upperBound) : center(near: (span.lowerBound + span.upperBound) / 2), at: 90) { rig.run() }
            for _ in 0..<2 { rig.call(); insist(); try await wait(1.24); rig.wave(); try await wait(2.4) }
            rig.idle(isLively: false)
            try await wait(2)
        case .sleep: rig.sleep(); if isRoom || !isAsking { zzz() }; try await wait(isRoom ? .random(in: 5...7) : .random(in: 14...20))
        case .beg: bowl(isFull: false); rig.beg(); try await wait(isRoom ? 3.6 : .random(in: 10...14))
        case .mope: rig.mope(); try await wait(isRoom ? 3.4 : .random(in: 12...18))
        case .doze: rig.doze(); try await wait(isRoom ? 3.5 : 3.6)
        case .lieDown: rig.lieDown(asleep: PetMind.isNight || feeling == .sleepy); try await wait(60)
        case .yawn: rig.yawn(); try await wait(1.7)
        case .stretch: rig.stretch(); try await wait(2)
        case .groom: rig.groom(); try await wait(2.7)
        case .eat: rig.eat(); bowl(); try await wait(7)
        case .play: rig.play(); ball(); try await wait(isRoom ? 4.5 : 7.2)
        case .spin: rig.spin(); try await wait(3.2)
        case .pounce: try await pounce(to: x + (Bool.random() ? 1 : -1) * 70 * scale)
        case .fetch: try await fetch()
        case .wave: rig.wave(); try await wait(8)
        case .groove: rig.groove(); try await wait(isRoom ? 9 : 60)
        case .cheer: rig.cheer(); hearts(); try await wait(isRoom ? 1.9 : 3.1)
        }
    }

    private func somewhere(far: Bool = false) -> CGFloat {
        guard far, let s = spans.first, spans.count == 1 else { return .random(in: spans.randomElement()!) }
        let mid = (s.lowerBound + s.upperBound) / 2
        return x < mid ? .random(in: mid...s.upperBound) : .random(in: s.lowerBound...mid)
    }

    private func settle(lying: Bool = false) async throws {
        guard let rig else { return }
        var to = center(near: x)
        let isNear = abs(to - x) < 4, left = isNear ? rig.isFacingLeft : to < x
        // Curled up, the cat's head sticks out on one side.
        if lying, scene?.kind == .leo { to += left ? 2.7 : -2.7 }
        guard abs(to - x) > 0.5 else { return }
        if !isNear { rig.face(left: left); rig.walk() }
        try await wait(slide(to: to, time: Double(abs(to - x) / 24)))
        x = to
    }
    private func go(to: CGFloat, at speed: CGFloat, gait: () -> Void) async throws {
        guard let rig else { return }
        let distance = abs(to - x)
        guard distance > 10 * scale else { rig.idle(isLively: isRoom); return try await wait(isRoom ? 1 : 4) }
        rig.face(left: to < x)
        gait()
        try await wait(slide(to: to, time: Double(distance / speed)))
        x = to
    }
    @discardableResult
    private func slide(to: CGFloat, time: Double) -> Double {
        if !isRoom, thinks != nil { think(feeling, at: to) }
        let a = CABasicAnimation(keyPath: "position.x")
        a.fromValue = x; a.toValue = to; a.duration = time
        CATransaction.begin(); CATransaction.setDisableActions(true)
        rig?.root.position.x = to
        CATransaction.commit()
        rig?.root.add(a, forKey: "walk")
        if !isRoom, let t = thinks {
            // Its bubble comes along.
            // On foot it stretches its head forward, so the bubble keeps ahead of that.
            let b = CAKeyframeAnimation(keyPath: "position.x"), near = t.side * 19, ahead = near + (t.side * (to - x) > 0 ? t.side * 9 : 0)
            b.values = [x + near, x + ahead, to + ahead, to + near].map { NSNumber(value: Double($0)) }
            b.keyTimes = [0, 0.08, 0.92, 1]; b.duration = time
            thought.add(b, forKey: "walk")
        }
        return time
    }

    private func pounce(to wanted: CGFloat) async throws {
        guard let rig else { return }
        var to = clamped(wanted)
        if abs(to - x) < 30 * scale { to = clamped(2 * x - wanted) }
        rig.face(left: to < x)
        rig.crouch(); try await wait(0.95)
        rig.leap(0.42); try await wait(slide(to: to, time: 0.42)); x = to
        rig.idle(isLively: isRoom); try await wait(0.8)
    }

    private var throwX: CGFloat = 0
    private func fetch() async throws {
        guard let rig else { return }
        let to = min(max(throwX, spans[0].lowerBound), spans[0].upperBound)
        let b = CALayer()
        b.sublayerTransform = CATransform3DMakeScale(scale, scale, 1)
        b.position = CGPoint(x: to, y: floor - 4.5 * scale)
        drawBall(in: b); props.addSublayer(b)
        let drop = CAKeyframeAnimation(keyPath: "position.y")
        let y = b.position.y, h = min(bounds.height, 60)
        drop.values = [y - h, y, y - h * 0.4, y, y - h * 0.15, y]; drop.keyTimes = [0, 0.35, 0.58, 0.78, 0.89, 1]
        drop.timingFunctions = [.easeIn, .easeOut, .easeIn, .easeOut, .easeIn].map { CAMediaTimingFunction(name: $0) }
        drop.duration = 0.9; b.add(drop, forKey: "drop")
        rig.look(to > x ? 2 : -2, -1); try await wait(0.25)
        let side: CGFloat = to < x ? 1 : -1, stop = to + side * 46 * scale
        if side * (x - stop) > 0 { try await go(to: stop, at: 170) { rig.run() } }
        rig.face(left: to < x)
        rig.crouch(); try await wait(0.7)
        rig.leap(0.36); try await wait(slide(to: clamped(to), time: 0.36)); x = clamped(to)
        clearProps()
        rig.play(); ball(); try await wait(3.6)
        clearProps(); rig.cheer(); hearts(); try await wait(1.9)
    }

    // MARK: Props

    private func clearProps() { props.sublayers?.forEach { $0.removeFromSuperlayer() } }

    private func shape(_ p: CGPath, _ c: NSColor, in l: CALayer) {
        let s = CAShapeLayer(); s.path = p; s.fillColor = c.cgColor; s.contentsScale = 3; l.addSublayer(s)
    }
    /// A layer drawn in the pet's own units, in front of it.
    private func prop(ahead: CGFloat) -> CALayer {
        let l = CALayer()
        l.sublayerTransform = CATransform3DMakeScale(scale, scale, 1)
        let facingLeft = rig?.isFacingLeft == true
        l.position = CGPoint(x: x + (facingLeft ? -ahead : ahead) * scale, y: floor)
        props.addSublayer(l)
        return l
    }

    private func bowl(isFull: Bool = true) {
        // Turn away from an edge that has no room for the bowl.
        let span = spans.first { $0.contains(x) } ?? spans[0]
        rig?.face(left: x > (span.lowerBound + span.upperBound) / 2)
        let l = prop(ahead: 36)
        if isFull { for (i, dx) in [-4.0, 0, 4].enumerated() { shape(CGPath(ellipseIn: CGRect(x: dx - 2.6, y: i == 1 ? -9.4 : -8, width: 5.2, height: 4.6), transform: nil), NSColor(red: 0.62, green: 0.38, blue: 0.22, alpha: 1), in: l) } }
        let p = CGMutablePath()
        p.addLines(between: [CGPoint(x: -8, y: -6), CGPoint(x: 8, y: -6), CGPoint(x: 9.5, y: 0), CGPoint(x: -9.5, y: 0)]); p.closeSubpath()
        shape(p, NSColor(Color.down), in: l)
    }

    private var feeling: PetFeeling { scene.flatMap { s in s.mind?.feeling(of: s.kind) } ?? .content }

    private var isAsking: Bool { feeling.isNeedy }

    /// A bubble over its head with what it misses, in the same sign and colour as the button that helps. Red when it is urgent.
    /// `goal` is where the pet stands, or is going.
    private func think(_ f: PetFeeling?, at goal: CGFloat? = nil) {
        guard let f, f.isNeedy else {
            thinks = nil
            thought.sublayers?.forEach { $0.removeFromSuperlayer() }
            return
        }
        let goal = goal ?? x, isUrgent = !isRoom && scene.map { s in s.mind?.isUrgent(s.kind) == true } == true
        let icon = f.need?.icon ?? "heart.slash.fill", tint: NSColor = f.need.map { NSColor($0.tint).blended(withFraction: 0.18, of: .black)! } ?? .systemPink
        // Away from the notch, and never past the edge of what can be seen.
        var side: CGFloat = isRoom ? (goal > bounds.midX ? -1 : 1) : (goal < bounds.midX ? -1 : 1)
        if !isRoom, case .notch(let w, let room, _)? = scene?.place, abs(goal - bounds.midX) - w / 2 > room - 29 { side *= -1 }
        let r: CGFloat = isRoom ? 12 : 6.5, reach: CGFloat = isRoom ? 37 * scale : 19
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        thought.position = CGPoint(x: goal + side * reach, y: isRoom ? floor - 45 * scale : 9)
        if let t = thinks, t == (f, isUrgent, side) { return }
        thinks = (f, isUrgent, side)
        thought.sublayers?.forEach { $0.removeFromSuperlayer() }
        let fill = isUrgent ? NSColor.systemRed : NSColor(white: 0.96, alpha: 1)
        for (dx, dy, s) in [(0.0, 0.0, 1.0), (-0.95, 0.95, 0.27), (-1.32, 1.4, 0.15)] as [(CGFloat, CGFloat, CGFloat)] {
            shape(CGPath(ellipseIn: CGRect(x: side * dx * r - s * r, y: dy * r - s * r, width: 2 * s * r, height: 2 * s * r), transform: nil), fill, in: thought)
        }
        let config = NSImage.SymbolConfiguration(pointSize: r * 1.05, weight: .bold).applying(.init(paletteColors: [isUrgent ? .white : tint]))
        if let i = NSImage(systemSymbolName: icon, accessibilityDescription: nil)?.withSymbolConfiguration(config) {
            let l = CALayer(); l.contents = i.layerContents(forContentsScale: 3); l.contentsScale = 3
            l.bounds.size = i.size; thought.addSublayer(l)
        }
        let pop = CASpringAnimation(keyPath: "transform.scale")
        pop.fromValue = 0.2; pop.toValue = 1; pop.damping = 13; pop.stiffness = 220; pop.duration = pop.settlingDuration
        thought.add(pop, forKey: "pop")
    }

    /// An urgent bubble beats twice, then holds still until the next thing the pet does.
    private func insist() {
        guard thinks?.isUrgent == true, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let a = CAKeyframeAnimation(keyPath: "transform.scale")
        a.values = [1, 1.18, 1]; a.duration = 0.6; a.repeatCount = 2
        a.timingFunctions = [.easeInEaseOut, .easeInEaseOut].map { CAMediaTimingFunction(name: $0) }
        a.calm()
        thought.add(a, forKey: "beat")
    }

    private func drawBall(in b: CALayer) {
        shape(CGPath(ellipseIn: CGRect(x: -4.5, y: -4.5, width: 9, height: 9), transform: nil), .systemRed, in: b)
        shape(CGPath(rect: CGRect(x: -4.2, y: -0.9, width: 8.4, height: 1.8), transform: nil), .white, in: b)
    }

    private func ball() {
        let l = prop(ahead: 0)
        let b = CALayer(); l.addSublayer(b)
        drawBall(in: b)
        // In front of it, up, and back down in time with the hops.
        let side: CGFloat = rig?.isFacingLeft == true ? -1 : 1
        let move = CAKeyframeAnimation(keyPath: "position")
        move.values = [(37, -5), (40, -34), (43, -5)].map { NSValue(point: CGPoint(x: side * $0.0, y: $0.1)) }
        move.keyTimes = [0, 0.45, 1]; move.duration = 0.9; move.repeatCount = .infinity
        move.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn)]
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.toValue = side * 2 * .pi; spin.duration = 0.9; spin.repeatCount = .infinity
        b.add(move, forKey: "move"); b.add(spin, forKey: "spin")
    }

    private func float(_ l: CALayer, delay: Double, drift: CGFloat, rise: CGFloat, duration: Double, repeats: Float) {
        l.opacity = 0
        let fade = CAKeyframeAnimation(keyPath: "opacity"); fade.values = [0, 1, 1, 0]
        let up = CABasicAnimation(keyPath: "transform.translation.y"); up.fromValue = 0; up.toValue = -rise
        let side = CAKeyframeAnimation(keyPath: "transform.translation.x"); side.values = [0, drift, drift * 0.4, drift * 1.4]
        let grow = CABasicAnimation(keyPath: "transform.scale"); grow.fromValue = 0.6; grow.toValue = 1.1
        let g = CAAnimationGroup()
        g.animations = [fade, up, side, grow]; g.duration = duration; g.repeatCount = repeats
        g.beginTime = CACurrentMediaTime() + delay
        l.add(g, forKey: "float")
    }

    private func zzz() {
        let l = prop(ahead: 22)
        for i in 0..<2 {
            let z = CAShapeLayer(), s: CGFloat = i == 0 ? 5 : 3.6, p = CGMutablePath()
            p.addLines(between: [CGPoint(x: 0, y: -s), CGPoint(x: s, y: -s), CGPoint(x: 0, y: 0), CGPoint(x: s, y: 0)])
            z.path = p; z.fillColor = nil; z.strokeColor = NSColor.white.withAlphaComponent(0.75).cgColor
            z.lineWidth = 1.5; z.lineCap = .round; z.lineJoin = .round; z.contentsScale = 3
            z.position = CGPoint(x: CGFloat(i) * 5, y: -22)
            l.addSublayer(z)
            float(z, delay: Double(i) * 0.8, drift: 4, rise: isRoom ? 22 : 16, duration: 3.4, repeats: 1)
        }
    }

    private func hearts() {
        let l = prop(ahead: 5)
        for i in 0..<3 {
            let h = CAShapeLayer()
            h.path = Shapes.heart(CGRect(x: -3.5, y: -3.5, width: 7, height: 7)); h.fillColor = NSColor.systemPink.cgColor; h.contentsScale = 3
            h.position = CGPoint(x: CGFloat(i - 1) * 14, y: -40)
            l.addSublayer(h)
            float(h, delay: Double(i) * 0.35, drift: CGFloat(i - 1) * 4, rise: 16, duration: 1.3, repeats: 2)
        }
    }

    // MARK: Attention

    /// The pointer in this view, while it is somewhere near.
    private var pointer: CGPoint? {
        guard let window else { return nil }
        let p = convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        return bounds.insetBy(dx: -20, dy: -320).contains(p) ? p : nil
    }
    private var gazed = CGPoint.zero
    /// Follows the pointer with its eyes. The gaze has nine directions, so a moving pointer rarely causes a redraw.
    func gaze() {
        guard scene?.isActive == true, let rig, let window, rig.pose == .sit else { return }
        let p = convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        let dx = p.x - current, dy = p.y - (floor - 30 * scale), d = max(1, hypot(dx, dy))
        let g = d < 14 ? .zero : CGPoint(x: (dx / d * 1.4).rounded() * 1.3, y: (dy / d * 1.4).rounded())
        guard g != gazed else { return }
        gazed = g
        rig.look(g.x, g.y)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    /// Click the pet to pet it, or anywhere else to throw a ball there.
    override func mouseDown(with e: NSEvent) {
        guard isRoom else { super.mouseDown(with: e); return }
        throwX = convert(e.locationInWindow, from: nil).x
        let isOnPet = abs(throwX - current) < 26 * scale
        let mind = scene?.mind
        if isOnPet { mind?.stroke(); return run(first: [mind?.isNapping == true ? .sleep : .cheer]) }
        // It always likes a ball, also when it does it no more good for now. Not when it sleeps or can hardly stand.
        switch mind?.look(after: .fun) {
        case .asleep: break
        case .tooTired: run(first: [.yawn])
        default: run(first: [.fetch])
        }
    }
}

/// The pet's room on the Home page.
struct PetTile: View {
    let model: IslandModel
    let kind: PetKind
    let isLarge: Bool
    let isLive: Bool
    var isPreview = false
    /// Why it did not want what you just offered.
    @State private var reply: String?
    private var light: Color {
        switch isPreview ? .content : PetMind.shared.feeling(of: kind) {
        case .happy: .yellow; case .content: .clear; case .hungry: .orange; case .bored: .gray; case .sleepy: .indigo; case .sad: .blue
        }
    }
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.widget
            // The light in the room goes with its feeling.
            LinearGradient(colors: [light.opacity(0.16), light.opacity(0)], startPoint: .bottom, endPoint: .top).animation(.smooth(duration: 0.8), value: light)
            Rectangle().fill(.white.opacity(0.035)).frame(height: isLarge ? 24 : 14).frame(maxHeight: .infinity, alignment: .bottom)
            PetScene(kind: kind, place: .room, mood: model.petMood, command: model.petCommand, isActive: isLive, mind: isPreview ? nil : .shared)
                .accessibilityHidden(true)
                // The small room leaves its right side to the controls.
                .padding(.trailing, isLarge ? 0 : 112)
            let care = PetMind.shared.care(for: kind)
            if isLarge { large(care) } else { small(care) }
        }
        .clipShape(.rect(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder private func large(_ care: PetCare) -> some View {
            VStack(alignment: .leading, spacing: 4) {
                Text(reply ?? kind.name).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.85))
                bond(care, width: 64)
                if care.streak > 1 { Text("\(care.streak) days in a row").font(.system(size: 10, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.5)) }
            }
            .padding(.leading, 11).padding(.top, 10).frame(maxWidth: .infinity, alignment: .leading).allowsHitTesting(false)
            // Leaves the corner to the X while editing.
            needs(care).padding(8).padding(.trailing, isPreview ? 14 : 0)
    }

    private func small(_ care: PetCare) -> some View {
        VStack(spacing: 8) {
            needs(care)
            bond(care, width: 52)
        }
        .frame(maxHeight: .infinity).padding(.trailing, isPreview ? 16 : 10)
    }

    /// Grows over days, unlike the rings.
    private func bond(_ care: PetCare, width: CGFloat) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "heart.fill").font(.system(size: 9)).foregroundStyle(.pink)
            Meter(value: care.bond, tint: .pink).frame(width: width, height: 4)
            Text("\(Int((care.bond * 100).rounded()))%").font(.system(size: 10, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(.white.opacity(0.7))
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Bond").accessibilityValue("\(Int(care.bond * 100))%")
    }

    private func offer(_ n: PetNeed) {
        let no = PetMind.shared.look(after: n)
        reply = no?.text(kind)
        if let act = no == nil ? n.act : no?.act { model.petCommand = .init(act: act) }
    }

    private func needs(_ care: PetCare) -> some View {
            HStack(spacing: 6) {
                ForEach(PetNeed.allCases) { n in
                    let no = isPreview ? nil : PetMind.shared.refusal(of: n)
                    CareButton(need: n, value: care[keyPath: n.value], title: n.title(kind), refusal: no?.text(kind), isWanted: !isPreview && no == nil && PetMind.shared.feeling(of: kind).need == n) { offer(n) }
                }
            }
            .task(id: reply) {
                guard reply != nil else { return }
                try? await Task.sleep(for: .seconds(2.5))
                if !Task.isCancelled { reply = nil }
            }
    }
}

/// Sees to one need. The ring is how well it is met.
private struct CareButton: View {
    let need: PetNeed
    let value: Double
    let title: String
    /// Why it does not want this now.
    let refusal: String?
    /// What its bubble asks for.
    let isWanted: Bool
    let action: () -> Void
    private var tint: Color { value < PetMind.low ? .red : need.tint }
    var body: some View {
        Button(action: action) {
            Image(systemName: need.icon).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(value < PetMind.low ? .red : .white.opacity(refusal == nil ? 0.85 : 0.35))
                .frame(width: 28, height: 28).background(isWanted ? tint.opacity(0.3) : .white.opacity(0.06), in: .circle).overlay { Ring(value: value, tint: tint, width: 2.5).padding(1.25) }.contentShape(.circle)
        }
        .buttonStyle(IslandButtonStyle(radius: 14)).hint(refusal ?? "").accessibilityLabel(title).accessibilityValue("\(Int(value * 100))%").accessibilityHint(refusal ?? "")
    }
}

extension PetNeed {
    var tint: Color { switch self { case .food: .orange; case .fun: .green; case .energy: .down } }
}
