// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

/// Draws and animates the island with Core Animation.
///
/// Every page is a live SwiftUI view that already exists before it is needed. Opening, closing and switching
/// tabs only move layers, and those springs run in the window server, so work on this app's main thread
/// cannot drop a frame. Springs are additive: a change that interrupts another blends with it and keeps
/// its velocity.
@MainActor
final class IslandStage: NSView, NSMenuItemValidation {
    private let model: IslandModel
    private unowned let controller: IslandController

    /// A plain layer: AppKit would reset the shadow of a view-backed one.
    private let shadowLayer = CALayer()
    private let clip = FlippedView()
    private let flares = [CAShapeLayer(), CAShapeLayer()]
    private let wings: Slot, pet: Slot, alert: Slot, header: Slot, hints: Slot, intro: Slot, welcome: Slot
    private let light = EdgeLight()
    private let world = HolidayWorld()
    private var pages: [IslandTab: Slot] = [:]

    // Measured from the outline of this Mac's screen, so the closed island continues the real notch.
    // The bottom corners are a continuous curve; this radius follows it to within 0.1 pt.
    private static let notchRadius: CGFloat = 10.45
    private static let flareUnit: CGFloat = 6.9
    private static let compactWidth: CGFloat = 560

    private struct Geometry { var size = CGSize.zero; var radius: CGFloat = 0; var flare: CGFloat = 0; var shadow: Float = 0 }
    private var geometry = Geometry()
    private var lastTab = IslandTab.home

    override var isFlipped: Bool { true }

    init(frame: CGRect, model: IslandModel, controller: IslandController) {
        self.model = model
        self.controller = controller
        wings = Slot(WingsView(model: model))
        pet = Slot(NotchPet(model: model))
        alert = Slot(AlertHost(model: model))
        header = Slot(HeaderView(model: model, controller: controller).coordinateSpace(.named("page")))
        hints = Slot(HintLayer(model: model))
        hints.isPassthrough = true
        intro = Slot(Intro(model: model))
        welcome = Slot(WelcomePage(model: model) { [weak controller] in controller?.finishWelcome() })
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never

        clip.wantsLayer = true
        clip.layerContentsRedrawPolicy = .never
        shadowLayer.anchorPoint = .zero
        light.halo.anchorPoint = .zero; light.rim.anchorPoint = .zero
        for l in [shadowLayer, light.halo, light.rim, light.streaks] { layer?.addSublayer(l) }
        addSubview(clip)
        for l in [shadowLayer, light.halo, light.rim, clip.layer!] {
            l.backgroundColor = .black
            l.cornerCurve = .continuous
            l.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        }
        clip.layer?.masksToBounds = true
        shadowLayer.shadowColor = .black
        shadowLayer.shadowRadius = 18
        shadowLayer.shadowOffset = CGSize(width: 0, height: 8)

        let f = Self.flareUnit
        for (i, l) in flares.enumerated() {
            // A concave corner that ties the island into the screen edge.
            let d: CGFloat = i == 0 ? -1 : 1
            let p = CGMutablePath()
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: d * x, y: y) }
            p.move(to: .zero)
            p.addLine(to: at(f, 0))
            p.addCurve(to: at(3.92, 0.14), control1: at(5.89, 0), control2: at(4.90, 0.01))
            p.addCurve(to: at(0.14, 3.92), control1: at(1.99, 0.49), control2: at(0.49, 2.00))
            p.addCurve(to: at(0, f), control1: at(0.01, 4.90), control2: at(0, 5.89))
            p.closeSubpath()
            l.path = p
            l.fillColor = .black
            l.actions = ["position": NSNull(), "transform": NSNull()]
            layer?.addSublayer(l)
        }

        // Behind everything the island shows.
        clip.layer?.addSublayer(world.layer)
        world.onFlight = { [weak self] in self?.makeWay(for: $0) }

        let notch = model.notch.height
        let w = Self.compactWidth
        clip.addSubview(wings); wings.frame = CGRect(x: -w / 2, y: 0, width: w, height: notch)
        clip.addSubview(pet); pet.frame = wings.frame
        clip.addSubview(alert); alert.frame = CGRect(x: -w / 2, y: 0, width: w, height: notch + IslandAlert.belowHeight)
        let ow = IslandModel.openWidth
        clip.addSubview(header); header.frame = CGRect(x: -ow / 2, y: 0, width: ow, height: notch)
        for tab in IslandTab.own {
            let s: Slot
            switch tab {
            case .home: s = Slot(PageFrame(tab: tab, extra: HomePage.galleryHeight) { HomePage(model: model) }.environment(\.islandOrigin, CGPoint(x: 0, y: notch)))
            case .agents: s = Slot(PageFrame(tab: tab) { AgentsPage(model: model, controller: controller) }.environment(\.islandOrigin, CGPoint(x: 0, y: notch)))
            case .clipboard: s = Slot(PageFrame(tab: tab) { ClipboardPage(model: model, controller: controller) }.environment(\.islandOrigin, CGPoint(x: 0, y: notch)))
            case .shelf: s = Slot(PageFrame(tab: tab) { ShelfPage(model: model) }.environment(\.islandOrigin, CGPoint(x: 0, y: notch)))
            case .network: s = Slot(PageFrame(tab: tab) { NetworkPage(model: model) }.environment(\.islandOrigin, CGPoint(x: 0, y: notch)))
            case .servers: s = Slot(PageFrame(tab: tab) { ServersPage(model: model) }.environment(\.islandOrigin, CGPoint(x: 0, y: notch)))
            case .addOn: continue
            }
            pages[tab] = s
            clip.addSubview(s)
            s.frame = CGRect(x: -ow / 2, y: notch, width: ow, height: tab.contentHeight + (tab == .home ? HomePage.galleryHeight : 0))
        }
        clip.addSubview(welcome); welcome.frame = CGRect(x: -ow / 2, y: notch, width: ow, height: WelcomePage.height)
        clip.addSubview(intro); intro.frame = CGRect(x: -ow / 2, y: notch, width: ow, height: frame.height - notch)
        clip.addSubview(hints); hints.frame = CGRect(x: -ow / 2, y: 0, width: ow, height: frame.height)

        let menu = NSMenu(), power = NSMenu()
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: "").target = self
        for p in PowerUse.allCases {
            let item = power.addItem(withTitle: p.title, action: #selector(choosePower), keyEquivalent: "")
            item.target = self; item.representedObject = p.rawValue
        }
        menu.addItem(withTitle: "Power use", action: nil, keyEquivalent: "").submenu = power
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Island", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        self.menu = menu
        registerForDraggedTypes([.fileURL])
        apply(animated: false)
        observe()
        applyLight(); observeLight(); observeAlert(); observeTheme(); observeAddOns()
    }

    required init?(coder: NSCoder) { fatalError() }
    @objc private func openSettings() { SettingsWindow.show() }
    @objc private func choosePower(_ item: NSMenuItem) { if let p = (item.representedObject as? String).flatMap(PowerUse.init) { model.settings.powerUse = p } }
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(choosePower) { item.state = item.representedObject as? String == model.settings.powerUse.rawValue ? .on : .off }
        return item.action != #selector(openSettings) || !model.isEditingHome
    }

    // MARK: State to layers

    private func observe() {
        withObservationTracking { _ = model.layoutKey } onChange: { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.apply(animated: true); self?.observe() }
            }
        }
    }

    private func observeLight() {
        withObservationTracking { _ = (model.lightMode, model.lightMoves) } onChange: { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.applyLight(); self?.observeLight() } }
        }
    }
    private func observeAlert() {
        withObservationTracking { _ = model.alert?.id } onChange: { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if let a = self.model.alert, a.glows, self.model.settings.edgeLight { self.light.flash(a.tint) }
                    self.observeAlert()
                }
            }
        }
    }

    private func observeTheme() {
        withObservationTracking {
            world.show(model.showsWorld ? model.theme : nil, moves: Resources.shared.level == .full, rests: model.settings.powerUse != .normal, again: model.previews)
            // Words take the place of what is in the sky.
            let hasWords = model.theme?.hasWords == true
            world.open(model.isLeftFree ? .free : .words, model.isRightFree ? (hasWords ? .words : .free) : model.isRightJustPet ? .taken : .words, at: model.notch.width / 2 + 17, isOpen: model.phase == .open || model.alert?.style == .below)
        } onChange: { [weak self] in DispatchQueue.main.async { MainActor.assumeIsolated { self?.observeTheme() } } }
    }

    /// The tabs that people add come and go.
    private func observeAddOns() {
        let tabs = withObservationTracking { AddOns.shared.tabs } onChange: { [weak self] in DispatchQueue.main.async { MainActor.assumeIsolated { self?.observeAddOns() } } }
        let now = Set(tabs.map { IslandTab.addOn($0.id) }), ow = IslandModel.openWidth, notch = model.notch.height
        for t in pages.keys where !IslandTab.own.contains(t) && !now.contains(t) { pages.removeValue(forKey: t)?.removeFromSuperview() }
        for a in tabs {
            let t = IslandTab.addOn(a.id), s = pages[t] ?? Slot(PageFrame(tab: t) { AddOnPage(model: model, id: a.id) }.environment(\.islandOrigin, CGPoint(x: 0, y: notch)))
            s.frame = CGRect(x: -ow / 2, y: notch, width: ow, height: t.contentHeight)
            guard pages[t] == nil else { continue }
            pages[t] = s
            clip.addSubview(s, positioned: .below, relativeTo: welcome)
            show(s, model.isShowing(t), false)
        }
        if case .addOn = model.tab, !now.contains(model.tab) { model.tab = .home }
    }

    private func applyLight() {
        light.update(model.lightMode, moves: model.lightMoves, size: geometry.size, radius: geometry.radius, center: CGPoint(x: bounds.midX, y: 0))
    }

    func apply(animated: Bool) {
        let open = model.phase == .open
        let size = model.size
        let new = Geometry(size: size,
                           radius: open ? 32 : model.alert?.style == .below ? 18 : Self.notchRadius,
                           flare: open ? 2 * Self.flareUnit : Self.flareUnit,
                           shadow: open ? 0.5 : 0)
        let old = geometry
        geometry = new
        let spring: (duration: Double, bounce: Double) = switch model.phase {
        case .open: (0.40, 0.20)
        case .hover: (0.28, 0.32)
        case .closed: model.alert != nil ? (0.42, 0.26) : (0.36, 0.08)
        }
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let duration = reduce ? 0.2 : spring.duration, bounce = reduce ? 0 : spring.bounce

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        // The clip view's origin is the top centre, so its contents stay put while its size changes.
        for l in [shadowLayer, light.halo, light.rim, clip.layer!] {
            let before = (l.position, l.bounds, l.cornerRadius, l.shadowOpacity)
            let b = l === light.rim ? EdgeLight.border : 0
            if l !== clip.layer {
                l.position = CGPoint(x: bounds.midX - size.width / 2 - b, y: 0)
                l.bounds = CGRect(x: -size.width / 2 - b, y: 0, width: size.width + 2 * b, height: size.height + b)
            } else {
                clip.frame = CGRect(x: bounds.midX - size.width / 2, y: 0, width: size.width, height: size.height)
                clip.setBoundsOrigin(CGPoint(x: -size.width / 2, y: 0))
            }
            l.cornerRadius = new.radius + b
            if l === shadowLayer { l.shadowOpacity = new.shadow }
            guard animated else { continue }
            func add(_ key: String, _ delta: Any) { l.addAdditive(key, from: delta, duration: duration, bounce: bounce) }
            add("position", NSValue(point: CGPoint(x: before.0.x - l.position.x, y: before.0.y - l.position.y)))
            add("bounds.size", NSValue(size: CGSize(width: before.1.width - l.bounds.width, height: before.1.height - l.bounds.height)))
            add("bounds.origin", NSValue(point: CGPoint(x: before.1.minX - l.bounds.minX, y: before.1.minY - l.bounds.minY)))
            if before.2 != l.cornerRadius { add("cornerRadius", before.2 - l.cornerRadius) }
            if l === shadowLayer, before.3 != l.shadowOpacity { add("shadowOpacity", before.3 - l.shadowOpacity) }
        }
        for (i, l) in flares.enumerated() {
            let d: CGFloat = i == 0 ? -1 : 1
            // Half a point of overlap hides the seam between the flare and the body.
            l.position = CGPoint(x: bounds.midX + d * (size.width / 2 - 0.5), y: 0)
            l.setValue(new.flare / Self.flareUnit, forKeyPath: "transform.scale")
            guard animated else { continue }
            l.addAdditive("position", from: NSValue(point: CGPoint(x: d * (old.size.width - size.width) / 2, y: 0)), duration: duration, bounce: bounce)
            if old.flare != new.flare {
                l.addAdditive("transform.scale", from: (old.flare - new.flare) / Self.flareUnit, duration: duration, bounce: 0)
            }
        }

        world.place(size.height, spring: animated ? (duration, bounce) : nil)
        // The pet stands on the holiday's ground.
        let ground: CGFloat = model.showsWorld ? -3 : 0, was = pet.frame.minY
        if was != ground {
            pet.setFrameOrigin(CGPoint(x: pet.frame.minX, y: ground))
            if animated { pet.layer?.addAdditive("position", from: NSValue(point: CGPoint(x: 0, y: was - ground)), duration: duration, bounce: bounce) }
        }

        // Contents
        show(wings, !open && model.alert == nil && model.showsWings, animated)
        show(pet, !open && model.alert == nil && model.showsPet, animated)
        let isIntro = open && model.showsIntro, isWelcome = model.showsWelcome
        show(intro, isIntro, animated)
        show(welcome, isWelcome, animated)
        show(hints, open && !isIntro, animated)
        // The control under a still pointer may be gone.
        if !open || model.tab != lastTab { HintModel.shared.clear() }
        lastTab = model.tab
        show(alert, !open && model.alert != nil, animated)
        show(header, open && !isIntro && !isWelcome, animated)
        for (tab, s) in pages { show(s, open && !isIntro && !isWelcome && model.tab == tab, animated) }
        CATransaction.commit()
        applyLight()
        controller.updateNumberKeys()
    }

    /// What is written beside the notch steps back while something passes there.
    private func makeWay(for time: Double) {
        guard let l = wings.subviews.first?.layer else { return }
        l.add(HolidayWorld.aside(time, to: 0), forKey: "makeWay")
    }

    func petGaze() { for s in [pet] + (model.settings.home.contains(.pet) ? [pages[.home]!] : []) where s.isActive { s.firstPet?.gaze() } }

    private func show(_ s: Slot, _ on: Bool, _ animated: Bool) {
        guard s.isActive != on || !animated else { return }
        s.isActive = on
        let l = s.layer!
        let from = l.presentation()?.opacity ?? l.opacity
        l.opacity = on ? 1 : 0
        guard animated else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = from
        fade.duration = on ? 0.22 : 0.11
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        if on {
            // Let the outgoing content clear first, so the two never read as a double image.
            fade.beginTime = l.convertTime(CACurrentMediaTime(), from: nil) + 0.05
            fade.fillMode = .backwards
        }
        l.add(fade, forKey: "fade")
        guard on, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let w = s.bounds.width
        var small = CATransform3DMakeTranslation(w * 0.04, 0, 0)
        small = CATransform3DScale(small, 0.92, 0.92, 1)
        let grow = CASpringAnimation(perceptualDuration: 0.38, bounce: 0.12)
        grow.keyPath = "transform"
        grow.fromValue = small
        grow.toValue = CATransform3DIdentity
        grow.duration = grow.settlingDuration
        l.add(grow, forKey: "grow")
    }

    // MARK: Events

    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = superview.map { convert(point, from: $0) } ?? point
        guard clip.frame.contains(p) else { return nil }
        guard model.phase == .open else { return self }
        return super.hitTest(point) ?? self
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { controller.clicked() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited], owner: self))
    }
    override func mouseMoved(with event: NSEvent) { controller.pointerMoved() }
    override func mouseEntered(with event: NSEvent) { controller.pointerMoved() }
    override func mouseExited(with event: NSEvent) { controller.pointerMoved() }

    // Files can be dropped anywhere on the island.
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !(sender.draggingSource is NSView), model.settings.hasChosen, model.settings.shelfOnDrag || model.isShowing(.shelf) else { return [] }
        if model.phase != .open || model.tab != .shelf { controller.open(.shelf) }
        model.endIntro()
        model.isDropTarget = true
        return .copy
    }
    override func draggingExited(_ sender: NSDraggingInfo?) { model.isDropTarget = false }
    override func draggingEnded(_ sender: NSDraggingInfo) { model.isDropTarget = false }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        guard !urls.isEmpty else { return false }
        model.shelf.add(urls)
        controller.haptic()
        return true
    }
}

private final class FlippedView: NSView { override var isFlipped: Bool { true } }

/// Holds one always-alive SwiftUI view and hides it from the pointer and VoiceOver while it is not showing.
@MainActor
final class Slot: NSView {
    var isActive = false {
        didSet {
            setAccessibilityHidden(!isActive)
            if isActive { isHidden = false; return }
            // After the fade, hide for real: tooltips and hover states ignore opacity.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self, !self.isActive else { return }
                self.isHidden = true
            }
        }
    }
    private weak var foundPet: PetView?
    var firstPet: PetView? {
        if let p = foundPet, p.window != nil { return p }
        func find(_ v: NSView) -> PetView? { v as? PetView ?? v.subviews.lazy.compactMap(find).first }
        foundPet = find(self)
        return foundPet
    }
    /// Draws over the others without taking their clicks.
    var isPassthrough = false
    override var isFlipped: Bool { true }

    private final class Host<V: View>: NSHostingView<V> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var safeAreaInsets: NSEdgeInsets { .init() }
    }

    init(_ content: some View) {
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        let host = Host(rootView: content.foregroundStyle(.white).environment(\.colorScheme, .dark))
        host.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        addSubview(host)
        setAccessibilityHidden(true)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { isActive && !isPassthrough ? super.hitTest(point) : nil }
}

extension CALayer {
    /// Adds a spring from `delta` to zero on top of whatever is already running.
    func addAdditive(_ keyPath: String, from delta: Any, duration: Double, bounce: Double) {
        let a = CASpringAnimation(perceptualDuration: duration, bounce: bounce)
        a.keyPath = keyPath
        a.isAdditive = true
        a.fromValue = delta
        a.toValue = switch delta {
        case let v as NSValue where String(cString: v.objCType).contains("CGPoint"): NSValue(point: .zero)
        case let v as NSValue where String(cString: v.objCType).contains("CGSize"): NSValue(size: .zero)
        default: 0
        }
        a.duration = a.settlingDuration
        add(a, forKey: "\(keyPath).\(UUID().uuidString)")
    }
}
