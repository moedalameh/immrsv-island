// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

/// What Island only does once you say so, because it reads something of yours, uses the internet or starts by itself.
/// All of it is off until then, and turning it off again stops the work and forgets what it had.
enum Permission: String, CaseIterable, Identifiable {
    case agents, clipboard, music, speed, login
    var id: String { rawValue }
    var icon: String {
        switch self { case .agents: "sparkles"; case .clipboard: "doc.on.clipboard.fill"; case .music: "music.note"; case .speed: "gauge.with.dots.needle.67percent"; case .login: "power" }
    }
    var tint: Color { switch self { case .agents: .orange; case .clipboard: .yellow; case .music: .pink; case .speed: .teal; case .login: .gray } }
    var title: String {
        switch self {
        case .agents: "Follow Claude and Codex"
        case .clipboard: "Keep clipboard history"
        case .music: "Show what is playing"
        case .speed: "Check the internet speed by itself"
        case .login: "Open at login"
        }
    }
    var detail: String {
        switch self {
        case .agents: "Shows what they work on, when they need you and how much of your plan is used. Reads the session files and logs both apps keep on this Mac, with chat titles and last messages. Nothing is sent."
        case .clipboard: "The last 40 things you copy, in memory only, until Island quits. What password managers mark as secret is skipped."
        case .music: "From Spotify and Music. macOS asks you too, the first time. Album covers come from Spotify's servers, which see your IP address."
        case .speed: "A short test with Cloudflare, about 3 to 7 MB each time: every minute while the speed is on screen, every 10 minutes otherwise. Not on a hotspot or while you are away. Cloudflare sees your IP address."
        case .login: "Island starts when you log in to this Mac."
        }
    }
    @MainActor var isOn: Binding<Bool> {
        let s = Settings.shared
        return switch self {
        case .agents: Binding { s.watchesAgents } set: { s.watchesAgents = $0 }
        case .clipboard: Binding { s.clipboardEnabled } set: { s.clipboardEnabled = $0 }
        case .music: Binding { s.showsMusic } set: { s.showsMusic = $0 }
        case .speed: Binding { s.checksSpeed } set: { s.checksSpeed = $0 }
        case .login: Binding { s.launchAtLogin } set: { s.setLaunchAtLogin($0) }
        }
    }
}

/// The switch for one of them, the same wherever it is shown.
struct PermissionToggle: View {
    let permission: Permission
    var body: some View {
        Toggle(isOn: permission.isOn) { Text(permission.title); Text(permission.detail) }
        if permission == .login, let e = Settings.shared.launchError { Text(e).font(.caption).foregroundStyle(.red) }
    }
}

/// Asks once, the first time Island runs. Whatever way the window closes, what is not on stays off.
@MainActor
enum Welcome {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let host = NSHostingController(rootView: WelcomeView { window?.close() })
            host.sizingOptions = []
            let w = NSWindow(contentViewController: host)
            w.title = "Welcome to Island"
            w.styleMask = [.titled, .closable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isReleasedWhenClosed = false
            w.collectionBehavior = .moveToActiveSpace
            w.setFrame(CGRect(origin: .zero, size: WelcomeView.size), display: false)
            window = w
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
                MainActor.assumeIsolated { Settings.shared.hasChosen = true; window = nil }
            }
        }
        window?.center()
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }
}

private struct WelcomeView: View {
    static let size = CGSize(width: 520, height: 600)
    let done: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Text("What may Island do?").font(.title2.bold())
                Text("Turn on only what you want. The rest stays off, and you can change it at any time in Settings, under Privacy.")
                    .font(.system(size: 13)).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 40).padding(.top, 38)
            Form { Section { ForEach(Permission.allCases) { PermissionToggle(permission: $0) } } }
                .formStyle(.grouped).scrollContentBackground(.hidden)
            Button("Done", action: done).keyboardShortcut(.defaultAction).controlSize(.large).padding(.bottom, 22)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor)).ignoresSafeArea()
    }
}

/// A page whose service is off: what it would do, and the switch.
struct TurnOnPage: View {
    let permission: Permission
    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: permission.icon).font(.system(size: 22, weight: .medium)).foregroundStyle(.white.opacity(0.45)).padding(.bottom, 2)
            Text(permission.title).font(.system(size: 13, weight: .semibold))
            Text(permission.detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.center)
                .frame(maxWidth: 430).fixedSize(horizontal: false, vertical: true)
            TextButton(title: "Turn on") { permission.isOn.wrappedValue = true }.padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
