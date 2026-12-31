// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI
import Carbon.HIToolbox

final class IslandPanel: NSPanel {
    /// Never: whatever the island does, typing keeps going to the app you are in. Clicks work without it.
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // Let the panel sit over the menu bar instead of being pushed below it.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Owns the window. The window never resizes: the island morphs inside a fixed transparent canvas,
/// and the canvas ignores the mouse everywhere except over the island itself.
@MainActor
final class IslandController {
    let model: IslandModel
    private let panel: IslandPanel
    private static let canvas = CGSize(width: 760, height: 480)

    private var isInside = false
    /// Just after the welcome: open until the pointer has come and gone, or a click elsewhere.
    private var staysUntilVisited = false
    private var openTask: Task<Void, Never>?
    private var closeTask: Task<Void, Never>?
    private var watchdog: Timer?
    private var monitors: [Any] = []
    private var observers: [Any] = []
    private var dragCount = NSPasteboard(name: .drag).changeCount
    private var swipe = CGPoint.zero
    private var swipeHandled = false
    private var notchMidX: CGFloat = 0
    private var screenTop: CGFloat = 0
    private var builtFor = CGSize.zero

    init(model: IslandModel) {
        self.model = model
        panel = IslandPanel(contentRect: CGRect(origin: .zero, size: Self.canvas),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.acceptsMouseMovedEvents = true
        panel.ignoresMouseEvents = true
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.setAccessibilityLabel("Island")

        reposition()
        panel.orderFrontRegardless()
        model.leave = { [weak self] in self?.close() }
        installMonitors()
    }

    // MARK: Geometry

    private func reposition() {
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return }
        let f = screen.frame
        screenTop = f.maxY
        if screen.safeAreaInsets.top > 0, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            model.notch = CGSize(width: r.minX - l.maxX, height: screen.safeAreaInsets.top)
            notchMidX = (l.maxX + r.minX) / 2
        } else {
            // No notch: draw one the size of the menu bar.
            model.notch = CGSize(width: 150, height: max(24, f.maxY - screen.visibleFrame.maxY))
            notchMidX = f.midX
        }
        panel.setFrame(CGRect(x: notchMidX - Self.canvas.width / 2, y: f.maxY - Self.canvas.height,
                              width: Self.canvas.width, height: Self.canvas.height), display: true)
        // Built once per notch size, since the pages are laid out around it.
        if (panel.contentView as? IslandStage) == nil || builtFor != model.notch {
            builtFor = model.notch
            panel.contentView = IslandStage(frame: CGRect(origin: .zero, size: Self.canvas), model: model, controller: self)
        }
    }

    private var hitRect: CGRect {
        let s = model.size
        let slack: CGFloat = model.phase == .open ? 12 : 0
        // The strip a holiday adds to the closed island lies over the window below: there the pointer belongs to that window.
        let height = s.height - (model.phase == .closed && model.showsWorld ? HolidayWorld.drop : 0)
        return CGRect(x: notchMidX - s.width / 2 - slack, y: screenTop - height - slack,
                      width: s.width + 2 * slack, height: height + slack + 10)
    }

    // MARK: Pointer

    func pointerMoved() {
        let p = NSEvent.mouseLocation
        if model.settings.pet != nil { (panel.contentView as? IslandStage)?.petGaze() }
        // Runs for every pointer move on the Mac, so leave early when it is nowhere near.
        if !isInside, model.phase == .closed, p.y < screenTop - 110 { return }
        let inside = hitRect.contains(p)
        guard inside != isInside else { return }
        isInside = inside
        panel.ignoresMouseEvents = !inside
        inside ? pointerEntered() : pointerLeft()
    }

    private func pointerEntered() {
        if staysUntilVisited { staysUntilVisited = false; model.isPinned = false }
        closeTask?.cancel()
        startWatchdog()
        guard model.phase == .closed else { return }
        model.phase = .hover
        haptic()
        guard model.settings.openOnHover else { return }
        openTask?.cancel()
        openTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(220))
            // A pop-up about an agent stays to be clicked. When it has gone and you are still here, its page opens.
            let agent = self?.model.alert?.agent
            while !Task.isCancelled, self?.model.alert?.agent != nil { try? await Task.sleep(for: .milliseconds(100)) }
            guard let self, !Task.isCancelled, self.isInside, NSEvent.pressedMouseButtons == 0 else { return }
            self.open(agent == nil ? nil : .agents)
        }
    }

    private func pointerLeft() {
        openTask?.cancel()
        if model.phase == .hover { model.phase = .closed }
        guard model.phase == .open, !model.isPinned, !model.isEditingHome, !model.showsWelcome else { stopWatchdog(); return }
        closeTask?.cancel()
        closeTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(260))
            // Never close underneath a drag that started here.
            while !Task.isCancelled, NSEvent.pressedMouseButtons != 0 { try? await Task.sleep(for: .milliseconds(80)) }
            guard let self, !Task.isCancelled, !self.isInside else { return }
            self.close()
        }
    }

    /// Mouse-moved events can be dropped when the pointer leaves quickly; poll only while it is over the island.
    private func startWatchdog() {
        guard watchdog == nil else { return }
        watchdog = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }
    }

    private func stopWatchdog() { watchdog?.invalidate(); watchdog = nil }

    // MARK: Open and close

    func open(_ tab: IslandTab? = nil, pinned: Bool = false) {
        openTask?.cancel(); closeTask?.cancel()
        // Arranging widgets keeps you on Home until Done.
        let tab = model.isEditingHome ? nil : tab ?? model.alert?.tab
        model.clearAlert()
        if let tab { model.tab = tab }
        if model.phase != .open { haptic(); model.beginIntro() }
        model.phase = .open
        model.isPinned = pinned
        pointerMoved()
        // Not behind the welcome, which can stay for a long time.
        model.system.setActive(model.settings.hasChosen)
    }

    /// A click on the closed island opens it, or goes to the agent whose pop-up is showing.
    func clicked() {
        guard model.phase != .open else { return }
        guard let a = model.alert?.agent, a.canOpen else { return open() }
        haptic()
        model.agents.open(a)
        model.clearAlert()
        openTask?.cancel()
    }

    /// Opens by itself to say hello, but never over an app in full screen: there it waits until you come to it.
    func welcome() { if !model.settings.hasChosen, !model.isFullscreen { open(.home, pinned: true) } }

    func finishWelcome() {
        haptic()
        model.tab = .home
        model.settings.hasChosen = true
        model.system.setActive(true)
        // Home is smaller, so the pointer is outside it now without having left. It stays until you have been there.
        model.isPinned = true
        staysUntilVisited = true
    }

    func close() {
        openTask?.cancel(); closeTask?.cancel(); stopWatchdog()
        model.endIntro()
        model.phase = .closed
        model.isPinned = false
        staysUntilVisited = false
        model.isDropTarget = false
        model.isEditingHome = false
        model.system.setActive(false)
        isInside = false
        panel.ignoresMouseEvents = true
    }

    func toggle(_ tab: IslandTab?) {
        if model.phase == .open, tab == nil || tab == model.tab { close() } else { open(tab, pinned: true) }
    }

    func haptic() {
        guard model.settings.haptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    func copyClip(_ item: ClipItem) {
        model.clipboard.copy(item)
        haptic()
        close()
        model.post(.init(icon: "checkmark.circle.fill", tint: .green, title: "Copied", value: "Ready to paste", key: "copy"))
    }

    // MARK: Events

    private func installMonitors() {
        func global(_ mask: NSEvent.EventTypeMask, _ handler: @escaping @MainActor () -> Void) {
            if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { _ in MainActor.assumeIsolated { handler() } }) {
                monitors.append(m)
            }
        }
        global([.mouseMoved]) { [weak self] in self?.pointerMoved() }
        global([.leftMouseDragged]) { [weak self] in self?.dragMoved() }
        global([.leftMouseUp]) { [weak self] in self?.dragCount = NSPasteboard(name: .drag).changeCount }
        global([.leftMouseDown, .rightMouseDown]) { [weak self] in
            guard let self else { return }
            self.dragCount = NSPasteboard(name: .drag).changeCount
            if self.model.isPinned || self.model.isEditingHome || self.model.showsWelcome, !self.hitRect.contains(NSEvent.mouseLocation) { self.close() }
        }

        let local = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, e.window === self.panel else { return false }
                return self.scrolled(e)
            }
            return handled ? nil : e
        }
        if let local { monitors.append(local) }

        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.reposition() } })

        observers.append(NSApp.observe(\.currentSystemPresentationOptions, options: [.initial, .new]) { [weak self] app, _ in
            MainActor.assumeIsolated { self?.model.isFullscreen = app.currentSystemPresentationOptions.contains(.fullScreen) }
        })

        updateShortcuts()
    }

    private var shortcuts: [UInt32] = []
    private func updateShortcuts() {
        let on = withObservationTracking { model.settings.usesShortcuts } onChange: { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.updateShortcuts() } }
        }
        guard on == shortcuts.isEmpty else { return }
        shortcuts.forEach(HotKeys.unregister)
        shortcuts = on ? [
            HotKeys.register(keyCode: UInt32(kVK_ANSI_N), modifiers: UInt32(controlKey | optionKey)) { [weak self] in self?.toggle(nil) },
            HotKeys.register(keyCode: UInt32(kVK_ANSI_V), modifiers: UInt32(controlKey | optionKey)) { [weak self] in self?.toggle(.clipboard) },
        ] : []
    }

    /// A file dragged near the notch opens the shelf to receive it.
    private func dragMoved() {
        guard model.settings.shelfOnDrag, model.settings.hasChosen else { return }
        let pb = NSPasteboard(name: .drag)
        guard pb.changeCount != dragCount, pb.types?.contains(.fileURL) == true else { return }
        let zone = hitRect.insetBy(dx: -30, dy: -24)
        if zone.contains(NSEvent.mouseLocation) {
            if model.phase != .open || model.tab != .shelf { open(.shelf) }
            isInside = true
            panel.ignoresMouseEvents = false
            startWatchdog()
        }
    }

    private func scrolled(_ e: NSEvent) -> Bool {
        guard e.hasPreciseScrollingDeltas else { return false }
        if e.phase == .began { swipe = .zero; swipeHandled = false }
        guard e.momentumPhase == [] else { return swipeHandled }
        swipe.x += e.scrollingDeltaX
        swipe.y += e.scrollingDeltaY * (e.isDirectionInvertedFromDevice ? 1 : -1)
        guard !swipeHandled else { return true }
        // Swipes move the widgets there.
        if model.isEditingHome { return false }

        if model.phase != .open {
            if swipe.y > 14 { swipeHandled = true; open() }
            return true
        }
        if abs(swipe.x) > 36, abs(swipe.x) > abs(swipe.y) * 1.6 {
            swipeHandled = true
            haptic()
            model.stepTab(swipe.x < 0 ? 1 : -1)
            return true
        }
        return false
    }

    /// ⌃⌥1 to ⌃⌥9 copy an item, only while the clipboard was opened with its shortcut.
    func updateNumberKeys() {
        let want = model.settings.usesShortcuts && model.phase == .open && model.isPinned && model.tab == .clipboard
        guard want != !numberKeys.isEmpty else { return }
        numberKeys.forEach(HotKeys.unregister)
        numberKeys = want ? [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9].enumerated().map { i, key in
            HotKeys.register(keyCode: UInt32(key), modifiers: UInt32(controlKey | optionKey)) { [weak self] in
                guard let self, self.model.clipboard.items.indices.contains(i) else { return }
                self.copyClip(self.model.clipboard.items[i])
            }
        } : []
    }
    private var numberKeys: [UInt32] = []
}

/// Global shortcuts through Carbon, which needs no Accessibility permission.
@MainActor
enum HotKeys {
    private static var actions: [UInt32: () -> Void] = [:]
    private static var refs: [UInt32: EventHotKeyRef] = [:]
    private static var isListening = false, last: UInt32 = 0

    @discardableResult
    static func register(keyCode: UInt32, modifiers: UInt32, action: @escaping () -> Void) -> UInt32 {
        if !isListening {
            isListening = true
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                MainActor.assumeIsolated { HotKeys.actions[id.id]?() }
                return noErr
            }, 1, &spec, nil, nil)
        }
        last += 1
        let id = last
        actions[id] = action
        var ref: EventHotKeyRef?
        RegisterEventHotKey(keyCode, modifiers, EventHotKeyID(signature: 0x49534C44, id: id), GetApplicationEventTarget(), 0, &ref)
        refs[id] = ref
        return id
    }
    static func unregister(_ id: UInt32) {
        if let ref = refs.removeValue(forKey: id) { UnregisterEventHotKey(ref) }
        actions[id] = nil
    }
}
