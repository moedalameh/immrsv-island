// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: IslandModel!
    private var controller: IslandController!
    /// A link that starts Island arrives before it has finished launching.
    private var early: [URL] = []

    func applicationDidFinishLaunching(_ n: Notification) {
        Brand.requireIntact()
        // Never two at the notch: a copy that was already there, from before a download or a build, makes room.
        if let id = Bundle.main.bundleIdentifier { for other in NSRunningApplication.runningApplications(withBundleIdentifier: id) where other != .current { other.terminate() } }
        model = IslandModel()
        controller = IslandController(model: model)
        SettingsWindow.model = model
        connectAlerts()
        AddOns.shared.isSeen = { [weak model] a in model.map { $0.isShowing(.addOn(a.id)) || $0.isShowing(.home) && $0.settings.home.contains(.addOn(a.id)) } ?? false }
        AddOns.shared.look()
        Settings.shared.applyRequestedLogin()
        // Once the menu bar and this window have settled.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak controller] in controller?.welcome() }
        if ProcessInfo.processInfo.environment["ISLAND_FRAMELOG"] != nil { FrameLog.start() }
        application(NSApp, open: early)
        early = []
    }

    func applicationWillTerminate(_ n: Notification) { model?.clipboard.finish() }

    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if Settings.shared.hasChosen { SettingsWindow.show() } else { controller.open(.home, pinned: true) }
        return false
    }

    private func connectAlerts() {
        let m = model!, s = Settings.shared
        m.power.onPlug = { on in
            guard s.powerAlerts else { return }
            m.post(.init(icon: on ? "bolt.fill" : "battery.75percent", tint: on ? .green : .white, title: on ? "Charging" : "On battery", value: "\(m.power.level)%", key: "power", glows: on))
        }
        m.power.onLow = { guard s.powerAlerts else { return }; m.post(.init(icon: "battery.25percent", tint: .red, title: "Low battery", value: "\($0)%", duration: 4, key: "power", glows: true)) }
        m.power.onFull = { guard s.powerAlerts else { return }; m.post(.init(icon: "battery.100percent.bolt", tint: .green, title: "Fully charged", value: "100%", duration: 3.5, key: "power", glows: true)) }
        m.network.onReachability = { on in
            guard s.networkAlerts else { return }
            m.post(.init(icon: on ? "wifi" : "wifi.slash", tint: on ? .green : .red, title: on ? "Back online" : "No internet", value: on ? m.network.interfaceName : "Offline", duration: on ? 2.2 : 3.5, key: "net", glows: true))
        }
        m.network.onSwitch = { name in guard s.networkAlerts else { return }; m.post(.init(icon: name == "Ethernet" ? "cable.connector" : name == "Hotspot" ? "personalhotspot" : "wifi", tint: .down, title: "Now on", value: name, key: "net")) }
        m.network.onVPN = { on in guard s.networkAlerts else { return }; m.post(.init(icon: on ? "lock.shield.fill" : "lock.slash.fill", tint: on ? .green : .white, title: "VPN", value: on ? "On" : "Off", key: "net")) }
        m.mac.onNews = { topic, news in
            let on = switch topic { case .devices: s.deviceAlerts; case .volume: s.volumeAlerts; case .recording: s.recordingAlerts; case .health: s.healthAlerts; case .language: s.languageAlerts }
            if on { m.post(news) }
        }
        m.audio.onDevice = { name, icon in guard s.audioAlerts else { return }; m.post(.init(icon: icon, tint: .down, title: name, value: "Connected", duration: 2.8, key: "audio")) }
        m.clipboard.onCopy = { item in
            guard s.copyAlerts else { return }
            m.post(.init(icon: "doc.on.clipboard.fill", tint: .white, title: "Copied", value: item.sourceName ?? "", duration: 1.5, key: "copy"))
        }
        m.media.onTrackChange = {
            guard s.trackAlerts, let t = m.media.track else { return }
            m.post(.init(icon: "music.note", title: t.title, value: t.artist, image: m.media.artwork, style: .below, duration: 3, key: "track"))
        }
        m.agents.onAlert = { a in
            guard s.agentAlerts else { return }
            let waits = a.state == .needsYou
            m.post(.init(icon: waits ? "exclamationmark.bubble.fill" : "checkmark.circle.fill", tint: waits ? .orange : .green, title: a.title, value: a.detail, image: AgentIcon.images[a.kind],
                         style: .below, badge: waits ? "Needs you" : "Done", tab: .agents, agent: a, duration: waits ? 7 : 5, key: "agent", glows: true))
        }
        AddOns.shared.post = { a, n in
            m.post(.init(icon: n.icon ?? a.icon, tint: .addOn(n.tint) ?? .white, title: n.title, value: n.value, tab: a.tab == nil ? nil : .addOn(a.id), duration: n.seconds, key: "addon.\(a.id)", glows: n.glows))
        }
        m.timer.onFinish = { [weak controller] in
            NSSound(named: "Glass")?.play()
            controller?.haptic()
            m.post(.init(icon: "bell.fill", tint: .orange, title: "Timer", value: "Done", duration: 8, key: "timer", glows: true))
        }
    }

    /// island://open/clipboard, island://timer/10, island://close. For Shortcuts, Raycast and the terminal.
    func application(_ app: NSApplication, open urls: [URL]) {
        guard controller != nil else { early += urls; return }
        for u in urls where u.scheme == "island" {
            let arg = u.pathComponents.dropFirst().first ?? ""
            switch u.host() {
            case "open": controller.open(IslandTab(name: arg), pinned: true)
            case "edit": controller.open(.home, pinned: true); model.isEditingHome = Settings.shared.hasChosen
            case "close": controller.close()
            case "timer": if let m = Double(arg), m > 0, m <= 1440 { model.timer.start(minutes: m) }
            case "settings": SettingsWindow.show()
            // Looks for new and changed ones, and shows them. Turning one on is up to the person.
            case "add-ons": AddOns.shared.look(); if arg != "reload" { SettingsWindow.showAddOns() }
            case "holiday": if let h = Holiday(rawValue: arg) { model.preview(h) }
            default: break
            }
        }
    }
}

/// Development aid: with ISLAND_FRAMELOG set, reports main-thread frame pacing once a second.
@MainActor
final class FrameLog: NSObject {
    private static var shared: FrameLog?
    private var link: CADisplayLink?
    private var last = 0.0, worst = 0.0, late = 0, n = 0, since = 0.0
    static func start() {
        let f = FrameLog(); shared = f
        f.link = NSScreen.main?.displayLink(target: f, selector: #selector(tick(_:)))
        f.link?.add(to: .main, forMode: .common)
    }
    @objc private func tick(_ l: CADisplayLink) {
        let now = CACurrentMediaTime()
        if last > 0 { let d = now - last; worst = max(worst, d); n += 1; if d > l.duration * 1.5 { late += 1 } }
        last = now
        if now - since >= 1 {
            FileHandle.standardError.write(Data(String(format: "frames %d late %d worst %.1fms\n", n, late, worst * 1000).utf8))
            since = now; worst = 0; late = 0; n = 0
        }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
