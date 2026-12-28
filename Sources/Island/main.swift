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
        model = IslandModel()
        controller = IslandController(model: model)
        SettingsWindow.model = model
        connectAlerts()
        // Same as the switch in Settings, for setting up from the terminal.
        if CommandLine.arguments.contains("--open-at-login") { Settings.shared.setLaunchAtLogin(true) }
        if ProcessInfo.processInfo.environment["ISLAND_FRAMELOG"] != nil { FrameLog.start() }
        application(NSApp, open: early)
        early = []
    }

    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool { SettingsWindow.show(); return false }

    private func connectAlerts() {
        let m = model!, s = Settings.shared
        m.power.onPlug = { on in
            m.post(.init(icon: on ? "bolt.fill" : "battery.75percent", tint: on ? .green : .white, title: on ? "Charging" : "On battery", value: "\(m.power.level)%", key: "power", glows: on))
        }
        m.power.onLow = { m.post(.init(icon: "battery.25percent", tint: .red, title: "Low battery", value: "\($0)%", duration: 4, key: "power", glows: true)) }
        m.network.onReachability = { on in
            m.post(.init(icon: on ? "wifi" : "wifi.slash", tint: on ? .green : .red, title: on ? "Back online" : "No internet", value: on ? m.network.interfaceName : "Offline", duration: on ? 2.2 : 3.5, key: "net", glows: true))
        }
        m.audio.onDevice = { name, icon in m.post(.init(icon: icon, tint: .down, title: name, value: "Connected", duration: 2.8, key: "audio")) }
        m.audio.onVolume = { v, muted in
            guard s.volumeAlerts else { return }
            let icon = muted || v == 0 ? "speaker.slash.fill" : v < 0.34 ? "speaker.wave.1.fill" : v < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
            m.post(.init(icon: icon, title: muted ? "Muted" : "Volume", level: muted ? 0 : v, duration: 1.4, key: "volume"))
        }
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
                         style: .below, badge: waits ? "Needs you" : "Done", tab: .agents, duration: waits ? 7 : 5, key: "agent", glows: true))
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
            case "open": controller.open(IslandTab(rawValue: arg), pinned: true)
            case "edit": controller.open(.home, pinned: true); model.isEditingHome = true
            case "close": controller.close()
            case "timer": if let m = Double(arg), m > 0, m <= 1440 { model.timer.start(minutes: m) }
            case "settings": SettingsWindow.show()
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
