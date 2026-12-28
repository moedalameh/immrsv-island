// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

/// Who made this, once: the first time the island opens. The mark slides up out of the dark, light passes over it, and the name follows.
struct Intro: NSViewRepresentable {
    static let duration = 3.7
    let model: IslandModel
    func makeNSView(context: Context) -> IntroView { let v = IntroView(); v.onClick = { [weak model] in model?.settings.hasSeenIntro = true; model?.endIntro() }; return v }
    func updateNSView(_ v: IntroView, context: Context) { v.play(model.showsIntro, height: model.contentHeight(model.tab)) }
}

final class IntroView: NSView {
    var onClick: (() -> Void)?
    private let stage = CALayer()
    private var isPlaying = false
    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(stage)
        setAccessibilityElement(true); setAccessibilityRole(.staticText); setAccessibilityLabel("\(Brand.credit) \(Brand.name)")
    }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    /// A click skips it.
    override func mouseDown(with event: NSEvent) { onClick?() }

    func play(_ on: Bool, height: CGFloat) {
        guard on != isPlaying else { return }
        isPlaying = on
        // What is there fades out with the slot.
        guard on else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        stage.sublayers?.forEach { $0.removeFromSuperlayer() }
        stage.position = CGPoint(x: bounds.midX, y: height / 2 - 4)
        build()
        CATransaction.commit()
    }

    private func build() {
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || ProcessInfo.processInfo.environment["ISLAND_STILL"] != nil
        // The island is still growing for the first moment.
        let t0 = CACurrentMediaTime() + 0.28, slow = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
        func add(_ l: CALayer, _ key: String, from: Any, at: Double, _ duration: Double, _ timing: CAMediaTimingFunction) {
            guard !still || key == "opacity" else { return }
            let a = CABasicAnimation(keyPath: key)
            a.fromValue = from; a.duration = duration; a.beginTime = t0 + at; a.fillMode = .backwards; a.timingFunction = timing
            l.add(a, forKey: key)
        }
        func shape(_ p: CGPath, _ c: NSColor) -> CAShapeLayer {
            let s = CAShapeLayer(); s.path = p; s.fillColor = c.cgColor; s.contentsScale = 3; return s
        }

        // A warm light that comes up behind the mark.
        let glow = CAGradientLayer()
        glow.type = .radial
        glow.colors = [Brand.brass.withAlphaComponent(0.26).cgColor, Brand.brass.withAlphaComponent(0.07).cgColor, Brand.brass.withAlphaComponent(0).cgColor]
        glow.locations = [0, 0.45, 1]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5); glow.endPoint = CGPoint(x: 1, y: 1)
        glow.frame = CGRect(x: -210, y: -118, width: 420, height: 190)
        stage.addSublayer(glow)
        add(glow, "opacity", from: 0, at: 0.35, 1.3, .init(name: .easeOut))

        let k: CGFloat = 1.75, size = Brand.markSize
        let mark = CALayer()
        mark.frame = CGRect(x: -size.width * k / 2, y: -58, width: size.width * k, height: size.height * k)
        stage.addSublayer(mark)
        var grow = CGAffineTransform(scaleX: k, y: k)
        let whole = CGMutablePath()
        for (i, s) in Brand.strokes.enumerated() {
            let p = s.copy(using: &grow)!
            whole.addPath(p)
            // Each stroke slides up along its own slant, through a window as high as the mark.
            let window = CALayer(); window.frame = mark.bounds.insetBy(dx: -30, dy: 0); window.masksToBounds = true
            let l = shape(p, Brand.cream); l.position = CGPoint(x: 30, y: 0)
            window.addSublayer(l); mark.addSublayer(window)
            let rise = size.height * k * 1.05, at = Double(i) * 0.13
            add(l, "position", from: NSValue(point: CGPoint(x: 30 - (i < 2 ? rise * 0.4 : 0), y: rise)), at: at, 0.95, slow)
            if still { add(l, "opacity", from: 0, at: 0, 0.4, .init(name: .easeOut)) }
        }
        if !still {
            let shine = CAGradientLayer(), m = shape(whole, .white)
            shine.frame = mark.bounds; shine.mask = m
            shine.colors = [Brand.brass.withAlphaComponent(0).cgColor, Brand.brass.cgColor, Brand.brass.withAlphaComponent(0).cgColor]
            shine.startPoint = CGPoint(x: -1.3, y: 0.7); shine.endPoint = CGPoint(x: -0.8, y: 0.3)
            mark.addSublayer(shine)
            for (key, to) in [("startPoint", CGPoint(x: 1.8, y: 0.7)), ("endPoint", CGPoint(x: 2.3, y: 0.3))] {
                let a = CABasicAnimation(keyPath: key)
                a.toValue = NSValue(point: to); a.duration = 1.5; a.beginTime = t0 + 0.9; a.timingFunction = .init(name: .easeInEaseOut)
                shine.add(a, forKey: key)
            }
        }

        let by = CATextLayer()
        by.string = NSAttributedString(string: Brand.credit, attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium), .foregroundColor: Brand.cream.withAlphaComponent(0.6)])
        by.alignmentMode = .center; by.contentsScale = 3
        by.frame = CGRect(x: -60, y: 10, width: 120, height: 16)
        stage.addSublayer(by)
        add(by, "opacity", from: 0, at: 0.8, 0.6, .init(name: .easeOut))

        let name = Brand.letters(height: 14)
        for (i, (p, x)) in name.paths.enumerated() {
            let l = shape(p, Brand.cream)
            l.position = CGPoint(x: x - name.width / 2, y: 48)
            stage.addSublayer(l)
            let at = 0.95 + Double(i) * 0.06
            add(l, "opacity", from: 0, at: at, 0.5, .init(name: .easeOut))
            add(l, "position", from: NSValue(point: CGPoint(x: l.position.x * 1.25, y: 54)), at: at, 0.9, slow)
        }
    }
}
