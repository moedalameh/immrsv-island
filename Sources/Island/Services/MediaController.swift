// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import AppKit
import SwiftUI

/// Now playing for Spotify and Apple Music, through their public notifications and scripting interfaces, only while you allow it.
@MainActor @Observable
final class MediaController {
    enum Player: String {
        case spotify = "com.spotify.client", music = "com.apple.Music"
        var script: String { self == .spotify ? "Spotify" : "Music" }
    }
    struct Track: Equatable { var title: String; var artist: String; var album: String; var duration: Double }

    private(set) var player: Player?
    private(set) var track: Track?
    private(set) var isPlaying = false
    private(set) var artwork: NSImage?
    /// The new cover is taking a moment. Fast ones never show this.
    private(set) var isLoadingArtwork = false
    private(set) var accent: Color = .white
    private var anchor = (position: 0.0, at: Date())

    @ObservationIgnored var onTrackChange: (() -> Void)?
    @ObservationIgnored private var artTask: Task<Void, Never>?
    @ObservationIgnored private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    func watch(_ on: Bool) {
        guard on == observers.isEmpty else { return }
        for (c, o) in observers { c.removeObserver(o) }
        observers = []
        guard on else { clear(); return }
        let dc = DistributedNotificationCenter.default(), wc = NSWorkspace.shared.notificationCenter
        observers.append((dc, dc.addObserver(forName: .init("com.spotify.client.PlaybackStateChanged"), object: nil, queue: .main) { [weak self] n in
            MainActor.assumeIsolated { self?.received(n.userInfo, from: .spotify) }
        }))
        observers.append((dc, dc.addObserver(forName: .init("com.apple.Music.playerInfo"), object: nil, queue: .main) { [weak self] n in
            MainActor.assumeIsolated { self?.received(n.userInfo, from: .music) }
        }))
        observers.append((wc, wc.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let id = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { if let p = self?.player, p.rawValue == id { self?.clear() } }
        }))
        for p in [Player.spotify, .music] where !NSRunningApplication.runningApplications(withBundleIdentifier: p.rawValue).isEmpty {
            Task { await loadState(p) }
            break
        }
    }

    func position(at date: Date) -> Double {
        let p = anchor.position + (isPlaying ? date.timeIntervalSince(anchor.at) : 0)
        return min(max(0, p), max(track?.duration ?? 0, 0))
    }

    private func clear() {
        player = nil; track = nil; isPlaying = false; artwork = nil; accent = .white
        artTask?.cancel(); isLoadingArtwork = false
    }

    private func received(_ info: [AnyHashable: Any]?, from p: Player) {
        guard let info else { return }
        let state = info["Player State"] as? String ?? ""
        if state == "Stopped" { if player == p { clear() }; return }
        let playing = state == "Playing"
        // A paused player must not take over from one that is playing.
        if let current = player, current != p, isPlaying, !playing { return }
        let ms = (info["Duration"] as? NSNumber ?? info["Total Time"] as? NSNumber)?.doubleValue ?? 0
        let t = Track(title: info["Name"] as? String ?? "Unknown", artist: info["Artist"] as? String ?? "",
                      album: info["Album"] as? String ?? "", duration: ms / 1000)
        let changed = t != track || p != player
        player = p
        track = t
        let wasPlaying = isPlaying
        isPlaying = playing
        if let pos = (info["Playback Position"] as? NSNumber)?.doubleValue { anchor = (pos, Date()) }
        else if changed { anchor = (0, Date()) }
        else if wasPlaying != playing { anchor = (frozen(wasPlaying), Date()) }
        if changed {
            loadArtwork(p, t)
            if playing { onTrackChange?() }
        }
    }

    private func frozen(_ wasPlaying: Bool) -> Double {
        anchor.position + (wasPlaying ? Date().timeIntervalSince(anchor.at) : 0)
    }

    // MARK: Scripting. Runs in osascript so a slow player can never stall the animation.

    private func script(_ p: Player, _ body: String) async -> String {
        // "tell application" would launch a player that is not running.
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: p.rawValue).isEmpty else { return "" }
        let src = "tell application \"\(p.script)\"\n\(body)\nend tell"
        return await Shell.run("/usr/bin/osascript", ["-e", src]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func loadState(_ p: Player) async {
        let out = await script(p, """
        if player state is stopped then return ""
        set t to current track
        return (player state as text) & linefeed & (name of t) & linefeed & (artist of t) & linefeed & (album of t) & linefeed & (duration of t) & linefeed & (player position)
        """)
        let l = out.components(separatedBy: "\n")
        guard l.count == 6, track == nil, !observers.isEmpty else { return }
        func num(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        let t = Track(title: l[1], artist: l[2], album: l[3], duration: p == .spotify ? num(l[4]) / 1000 : num(l[4]))
        player = p; track = t; isPlaying = l[0] == "playing"
        anchor = (num(l[5]), Date())
        loadArtwork(p, t)
    }

    private func loadArtwork(_ p: Player, _ t: Track) {
        artTask?.cancel()
        isLoadingArtwork = false
        artTask = Task {
            let slow = Task { try await Task.sleep(for: .seconds(0.25)); isLoadingArtwork = true }
            defer { slow.cancel() }
            var image: NSImage?
            if p == .spotify {
                let s = await script(p, "return artwork url of current track")
                if let u = URL(string: s), u.scheme == "https", let (d, _) = try? await URLSession.shared.data(from: u) { image = NSImage(data: d) }
            } else {
                let hex = await script(p, "return raw data of artwork 1 of current track")
                // AppleScript prints binary as «data tdta89504E47…»
                if let r = hex.range(of: "tdta") { image = NSImage(data: Self.bytes(hex[r.upperBound...])) }
            }
            guard !Task.isCancelled, track == t, !observers.isEmpty else { return }
            slow.cancel(); isLoadingArtwork = false
            artwork = image?.thumbnail(180)
            accent = image?.accent.map { Color(nsColor: $0) } ?? .white
        }
    }

    private static func bytes(_ hex: Substring) -> Data {
        var d = Data(), hi: UInt8?
        for c in hex.utf8 {
            guard let v = Character(UnicodeScalar(c)).hexDigitValue.map(UInt8.init) else { break }
            if let h = hi { d.append(h << 4 | v); hi = nil } else { hi = v }
        }
        return d
    }

    func playPause() {
        guard let player else { return }
        anchor = (frozen(isPlaying), Date())
        isPlaying.toggle()
        Task { _ = await script(player, "playpause") }
    }
    func next() { if let player { Task { _ = await script(player, "next track") } } }
    func previous() { if let player { Task { _ = await script(player, "previous track") } } }
    func seek(to seconds: Double) {
        guard let player else { return }
        anchor = (seconds, Date())
        Task { _ = await script(player, "set player position to \(Int(seconds))") }
    }
    func openPlayer() {
        guard let player, let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.rawValue) else { return }
        NSWorkspace.shared.openApplication(at: u, configuration: .init())
    }
}
