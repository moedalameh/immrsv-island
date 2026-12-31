// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

/// One widget, the same on Home and in every preview. Each has a small and a large design.
struct WidgetView: View {
    let widget: HomeWidget
    let model: IslandModel
    let isLarge: Bool
    let isLive: Bool
    var isPreview = false

    var body: some View {
        content.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var content: some View {
        switch widget {
        case .media: media
        case .mac: mac
        case .pet:
            if let kind = model.settings.pet { PetTile(model: model, kind: kind, isLarge: isLarge, isLive: isLive, isPreview: isPreview) }
            else if isPreview { PetTile(model: model, kind: .leo, isLarge: isLarge, isLive: isLive, isPreview: true) }
            else {
                Button { model.settings.pet = .leo } label: {
                    Tile {
                        if isLarge { EmptyState(icon: "pawprint.fill", title: "No pet yet", detail: "Click to bring in \(PetKind.leo.name).") }
                        else { Label("Click to bring in \(PetKind.leo.name)", systemImage: "pawprint.fill").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.7)) }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        case .network: NetworkTile(model: model, isLarge: isLarge, isShowing: isLive)
        case .timer: if isLarge { LargeTimer(timer: model.timer, isShowing: isLive) } else { SmallTimer(timer: model.timer, isShowing: isLive) }
        case .agents: if model.settings.watchesAgents { AgentsTile(model: model, isLarge: isLarge) } else { off("Agents are off", "sparkles") }
        case .usage: if !model.settings.watchesAgents { off("AI usage is off", "chart.bar.fill") } else if isLarge { LargeUsage(model: model) } else { SmallUsage(model: model) }
        case .clock: if isLarge { LargeClock(isShowing: isLive) } else { SmallClock(isShowing: isLive) }
        case .clipboard: if !model.settings.clipboardEnabled { off("Clipboard is off", "doc.on.clipboard.fill") } else if isLarge { LargeClip(model: model) } else { SmallClip(model: model) }
        case .devices: DevicesTile(model: model, isLarge: isLarge)
        case .addOn(let id): AddOnTile(id: id, isLarge: isLarge)
        }
    }

    @ViewBuilder private var media: some View {
        if model.media.track != nil {
            if isLarge { NowPlaying(media: model.media, isShowing: isLive).frame(maxWidth: .infinity, maxHeight: .infinity).card(color: .widget) } else { SmallPlaying(media: model.media) }
        } else if isPreview {
            if isLarge { LargePlayingSample().frame(maxWidth: .infinity, maxHeight: .infinity).card(color: .widget) } else { SmallPlaying(media: nil) }
        } else if !model.settings.home.contains(.mac) { mac }
        else if !model.settings.showsMusic { off("Music is off", "music.note") }
        else if isLarge { EmptyState(icon: "music.note", title: "Nothing playing", detail: "Play something in Music or Spotify.").card(color: .widget) }
        else { Tile { Label("Nothing playing", systemImage: "music.note").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6)) } }
    }
    /// A widget for something you have not turned on. A click shows where to.
    private func off(_ title: String, _ icon: String) -> some View {
        Button { model.leave?(); SettingsWindow.showPrivacy() } label: {
            Tile {
                if isLarge { EmptyState(icon: icon, title: title, detail: "Click to turn it on in Settings.") }
                else { Label(title, systemImage: icon).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6)) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(isPreview).accessibilityHint("Opens Settings")
    }
    @ViewBuilder private var mac: some View {
        if isLarge { MacCard(system: model.system, power: model.power).frame(maxWidth: .infinity, maxHeight: .infinity).card(color: .widget) }
        else { SmallMac(system: model.system, power: model.power) }
    }
}

private struct Tile<Content: View>: View {
    var inset: CGFloat = 12
    @ViewBuilder let content: Content
    var body: some View {
        content.padding(.horizontal, inset).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.widget, in: .rect(cornerRadius: 16, style: .continuous))
    }
}

// MARK: Now Playing

/// How Now Playing looks with music on, for choosing it while nothing plays.
private struct LargePlayingSample: View {
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 11) {
                Artwork(image: nil, side: 54, radius: 9)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your song").font(.system(size: 13, weight: .semibold))
                    Text("From Music or Spotify").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Text("1:12"); Capsule().fill(.white.opacity(0.18)).frame(height: 4).overlay(alignment: .leading) { Capsule().fill(.white).frame(width: 60, height: 4) }; Text("-2:20")
            }
            .font(.system(size: 10, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.6)).frame(height: 12)
            HStack(spacing: 30) { ForEach(["backward.fill", "pause.fill", "forward.fill"], id: \.self) { Image(systemName: $0).font(.system(size: $0 == "pause.fill" ? 20 : 14, weight: .semibold)) } }.frame(height: 26)
        }
    }
}

struct NowPlaying: View {
    let media: MediaController
    let isShowing: Bool
    @State private var scrub: Double?

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 11) {
                Button { media.openPlayer() } label: { Artwork(image: media.artwork, side: 54, radius: 9, isLoading: media.isLoadingArtwork || Loading.isHeld) }.buttonStyle(.plain).accessibilityLabel("Open player")
                VStack(alignment: .leading, spacing: 2) {
                    Text(media.track?.title ?? "").font(.system(size: 13, weight: .semibold))
                    Text(media.track?.artist ?? "").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                Equalizer(isPlaying: media.isPlaying, color: media.accent).frame(width: 16, height: 13)
            }
            TimelineView(.periodic(from: .now, by: isShowing ? 0.5 : 60)) { c in
                let total = max(media.track?.duration ?? 0, 1)
                let pos = scrub ?? media.position(at: c.date)
                HStack(spacing: 8) {
                    Text(Format.clock(pos)).frame(width: 34, alignment: .leading)
                    GeometryReader { g in
                        Capsule().fill(.white.opacity(0.18))
                            .overlay(alignment: .leading) { Capsule().fill(.white).frame(width: max(0, g.size.width * pos / total)) }
                            .frame(height: scrub == nil ? 4 : 7).frame(maxHeight: .infinity)
                            .contentShape(.rect)
                            .gesture(DragGesture(minimumDistance: 0)
                                .onChanged { scrub = min(max(0, $0.location.x / g.size.width), 1) * total }
                                .onEnded { _ in if let s = scrub { media.seek(to: s) }; scrub = nil })
                            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: scrub == nil)
                    }
                    Text("-" + Format.clock(total - pos)).frame(width: 38, alignment: .trailing)
                }
                .font(.system(size: 10, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.6)).frame(height: 12)
            }
            HStack(spacing: 14) {
                IconButton(icon: "backward.fill", label: "Previous", size: 14, box: 30, tint: .white) { media.previous() }
                IconButton(icon: media.isPlaying ? "pause.fill" : "play.fill", label: media.isPlaying ? "Pause" : "Play", size: 20, box: 32, tint: .white) { media.playPause() }
                IconButton(icon: "forward.fill", label: "Next", size: 14, box: 30, tint: .white) { media.next() }
            }
            .frame(height: 26)
        }
    }
}

/// Without `media` it is a sample, for choosing it while nothing plays.
private struct SmallPlaying: View {
    let media: MediaController?
    var body: some View {
        Tile(inset: 10) {
            HStack(spacing: 10) {
                Button { media?.openPlayer() } label: { Artwork(image: media?.artwork, side: 42, radius: 8, isLoading: media?.isLoadingArtwork == true || Loading.isHeld) }.buttonStyle(.plain).accessibilityLabel("Open player")
                VStack(alignment: .leading, spacing: 1) {
                    Text(media?.track?.title ?? "Your song").font(.system(size: 12.5, weight: .semibold))
                    Text(media?.track?.artist ?? "From Music or Spotify").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                HStack(spacing: 2) {
                    let isPlaying = media?.isPlaying ?? true
                    IconButton(icon: isPlaying ? "pause.fill" : "play.fill", label: isPlaying ? "Pause" : "Play", size: 17, box: 32, tint: .white) { media?.playPause() }
                    IconButton(icon: "forward.fill", label: "Next", size: 13, box: 30, tint: .white) { media?.next() }
                }
            }
        }
    }
}

// MARK: Mac status

struct MacCard: View {
    let system: SystemStats
    let power: PowerMonitor
    var body: some View {
        HStack(spacing: 0) {
            gauge("CPU", system.cpu, system.cpu > 0.85 ? .red : .down, isLoading: !system.hasCPU || Loading.isHeld)
            gauge("Memory", system.memory, system.memory > 0.9 ? .red : .up, isLoading: system.memory == 0 || Loading.isHeld)
            if power.hasBattery {
                gauge("Battery", Double(power.level) / 100, power.level <= 20 && !power.isPlugged ? .red : .green,
                      detail: power.minutesLeft.map { "\($0 / 60)h \($0 % 60)m" + (power.isPlugged ? " to full" : " left") })
            }
        }
    }
    private func gauge(_ name: String, _ v: Double, _ tint: Color, detail: String? = nil, isLoading: Bool = false) -> some View {
        VStack(spacing: 7) {
            Ring(value: isLoading ? 0 : v, tint: tint, width: 5).frame(width: 58, height: 58)
                .overlay { if isLoading { Spinner(color: tint).padding(-1) } }
                .overlay { Text("\(Int((v * 100).rounded()))%").font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit().opacity(isLoading ? 0 : 1) }
            VStack(spacing: 1) {
                Text(name).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                Text(detail ?? " ").font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.5))
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct SmallMac: View {
    let system: SystemStats
    let power: PowerMonitor
    var body: some View {
        Tile(inset: 8) {
            HStack(spacing: 0) {
                gauge("CPU", system.cpu, system.cpu > 0.85 ? .red : .down, isLoading: !system.hasCPU || Loading.isHeld)
                gauge("Memory", system.memory, system.memory > 0.9 ? .red : .up, isLoading: system.memory == 0 || Loading.isHeld)
                if power.hasBattery { gauge("Battery", Double(power.level) / 100, power.level <= 20 && !power.isPlugged ? .red : .green) }
            }
        }
    }
    private func gauge(_ name: String, _ v: Double, _ tint: Color, isLoading: Bool = false) -> some View {
        HStack(spacing: 7) {
            Ring(value: isLoading ? 0 : v, tint: tint, width: 4).frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(Int((v * 100).rounded()))%").font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit().loading(isLoading)
                Text(name).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.6))
            }
            .lineLimit(1).fixedSize()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Network

/// How fast the internet connection is. The large one adds what this Mac uses of it.
private struct NetworkTile: View {
    let model: IslandModel
    let isLarge: Bool
    let isShowing: Bool
    @State private var id = UUID().uuidString
    private var speed: InternetSpeed { model.speed }
    var body: some View {
        Button { model.tab = .network } label: {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    side("Download", speed.down, "arrow.down", .down)
                    side("Upload", speed.up, "arrow.up", .up)
                }
                if isLarge {
                    VStack(spacing: 2) {
                        HStack(spacing: 10) {
                            Text("This Mac").font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
                            Spacer(minLength: 0)
                            using("arrow.down", \.down, .down)
                            using("arrow.up", \.up, .up)
                        }
                        .padding(.horizontal, 9).padding(.top, 6)
                        SpeedGraph(network: model.network, isRunning: isShowing)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity).well().clipShape(.rect(cornerRadius: 10, style: .continuous))
                }
            }
            .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.widget, in: .rect(cornerRadius: 16, style: .continuous)).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityHint("Opens Network")
        .onAppear { speed.watch(id, isShowing) }.onDisappear { speed.watch(id, false) }
        .onChange(of: isShowing) { _, on in speed.watch(id, on) }
    }
    private func side(_ name: String, _ v: Double?, _ icon: String, _ c: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 11, weight: .heavy)).foregroundStyle(c).frame(width: 24, height: 24).background(c.opacity(0.18), in: .circle)
            VStack(alignment: .leading, spacing: 0) {
                MeasuredSpeed(mbps: v, isWaiting: speed.isWaiting, size: 16, unitSize: 10)
                Text(name).font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 9).frame(maxWidth: .infinity, maxHeight: isLarge ? 46 : .infinity).well()
        .accessibilityElement(children: .combine)
    }
    private func using(_ icon: String, _ value: KeyPath<NetworkMonitor, Double>, _ c: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 8, weight: .heavy)).foregroundStyle(c)
            LiveSpeed(network: model.network, value: value, isLive: isShowing, size: 10.5, unitSize: 9)
        }
    }
}

// MARK: Agents

/// How many need you, work or are done. The large one adds the sessions that matter most right now.
private struct AgentsTile: View {
    let model: IslandModel
    let isLarge: Bool
    var body: some View {
        let all = model.agents.agents ?? []
        Tile(inset: 8) {
            VStack(spacing: 6) {
                Button { model.tab = .agents } label: {
                    HStack(spacing: 8) {
                        ForEach([Agent.State.needsYou, .working, .done], id: \.self) { s in count(s, all.count { $0.state == s }) }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityHint("Opens Agents").frame(maxHeight: isLarge ? 46 : .infinity)
                if isLarge {
                    let top = all.sorted { ($0.state.rawValue, $1.since) < ($1.state.rawValue, $0.since) }.prefix(2)
                    VStack(spacing: 2) {
                        ForEach(top) { a in
                            Button { model.agents.open(a); model.leave?() } label: {
                                HStack(spacing: 8) {
                                    AgentIcon(kind: a.kind, size: 18)
                                    Text(a.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                    Spacer(minLength: 0)
                                    AgentGlyph(state: a.state, color: a.kind.color, size: 11)
                                }
                                .padding(.horizontal, 6).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(.rect)
                            }
                            .buttonStyle(IslandButtonStyle(radius: 8)).accessibilityLabel("\(a.title), \(a.state.title)").frame(maxHeight: 31)
                        }
                        if top.isEmpty { Text("No recent sessions").font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)).frame(maxHeight: .infinity) }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .padding(.vertical, 8)
        }
    }
    private func count(_ s: Agent.State, _ n: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(n)").font(.system(size: 18, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(n == 0 ? .white.opacity(0.4) : s.tint).frame(minWidth: 20).loading(model.agents.agents == nil || Loading.isHeld)
            Text(s.title).font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).well(n == 0 ? nil : s.tint)
    }
}

// MARK: AI usage

private struct SmallUsage: View {
    let model: IslandModel
    var body: some View {
        Button { model.tab = .agents } label: {
            Tile {
                if !model.agents.hasUsage || Loading.isHeld {
                    VStack(spacing: 9) { ForEach(AgentMonitor.metered, id: \.self) { k in HStack(spacing: 8) { AgentIcon(kind: k, size: 16); Skeleton().frame(height: 9); Skeleton().frame(height: 9) } } }
                } else if model.agents.usage.isEmpty {
                    Text("No usage recorded yet").font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                } else {
                    VStack(spacing: 7) {
                        ForEach(model.agents.usage, id: \.kind) { u in
                            HStack(spacing: 8) {
                                AgentIcon(kind: u.kind, size: 16)
                                ForEach(u.windows, id: \.name) { w in
                                    HStack(spacing: 4) {
                                        Text(w.name).foregroundStyle(.white.opacity(0.55))
                                        Text(w.used.map { "\(Int(($0 * 100).rounded()))%" } ?? "–").fontWeight(.semibold).monospacedDigit()
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .font(.system(size: 11)).lineLimit(1)
                        }
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityHint("How much of your plan's limits is used")
    }
}

private struct LargeUsage: View {
    let model: IslandModel
    var body: some View {
        Button { model.tab = .agents } label: {
            Tile {
                if !model.agents.hasUsage || Loading.isHeld {
                    VStack(spacing: 22) { ForEach(AgentMonitor.metered, id: \.self) { k in HStack(spacing: 12) { AgentIcon(kind: k, size: 24); Skeleton().frame(height: 12); Skeleton().frame(height: 12) } } }
                } else if model.agents.usage.isEmpty {
                    EmptyState(icon: "chart.bar.fill", title: "No usage yet", detail: "It shows here once Claude or Codex records it.")
                } else {
                    VStack(spacing: 16) {
                        ForEach(model.agents.usage, id: \.kind) { u in
                            HStack(spacing: 14) {
                                AgentIcon(kind: u.kind, size: 24)
                                ForEach(u.windows, id: \.name) { window($0) }
                            }
                        }
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityHint("How much of your plan's limits is used")
    }
    private func window(_ w: AgentUsage.Window) -> some View {
        let v = w.used ?? 0, note = w.used == nil ? "Not recorded lately" : w.resets.flatMap { $0 > Date() ? "Resets in \(Format.until($0))" : nil }
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text(w.name).foregroundStyle(.white.opacity(0.6))
                Spacer(minLength: 0)
                Text(w.used.map { "\(Int(($0 * 100).rounded()))%" } ?? "–").fontWeight(.semibold).monospacedDigit()
            }
            .font(.system(size: 11))
            Meter(value: v, tint: v >= 0.9 ? .red : v >= 0.7 ? .orange : .green).frame(height: 5)
            if let note { Text(note).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.5)) }
        }
        .lineLimit(1).frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
}

// MARK: Devices and storage

/// What is connected to this Mac, with the charge of what tells it, and the storage that is left.
private struct DevicesTile: View {
    let model: IslandModel
    let isLarge: Bool
    private struct Row: Identifiable { let id: String; let icon: String; let name: String; let detail: String; var isLow = false }

    private var rows: [Row] {
        // What says how full it is comes first: that is what you look for.
        model.mac.devices.sorted { ($0.battery != nil ? 0 : 1) < ($1.battery != nil ? 0 : 1) }
            .map { d in Row(id: d.id, icon: d.icon, name: d.name, detail: d.battery.map { "\($0)%" } ?? ["Connected", "USB", "Display", "Drive"][d.kind == .input ? 0 : d.kind == .usb ? 1 : d.kind == .display ? 2 : 3], isLow: d.battery ?? 100 <= 20) }
    }
    private var storageText: String {
        guard let s = model.mac.storage else { return "–" }
        return "\(s.free / 1_000_000_000) GB free"
    }
    private var used: Double { model.mac.storage.map { 1 - Double($0.free) / Double($0.total) } ?? 0 }
    private var isFull: Bool { model.mac.storage.map { $0.free < 10_000_000_000 } ?? false }

    var body: some View {
        Tile {
            VStack(alignment: .leading, spacing: isLarge ? 9 : 6) {
                ForEach(rows.prefix(isLarge ? 3 : 1)) { r in line(r.icon, r.name, r.detail, r.isLow ? .red : .white.opacity(0.6)) }
                if rows.isEmpty { line("cable.connector", "Nothing connected", "", .clear) }
                if isLarge {
                    if rows.count > 3 { Text("and \(rows.count - 3) more").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5)).padding(.leading, 24) }
                    Spacer(minLength: 0)
                }
                line("internaldrive.fill", "Storage", storageText, isFull ? .orange : .white.opacity(0.6))
                if isLarge { Meter(value: used, tint: isFull ? .orange : .down).frame(height: 5) }
            }
            .padding(.vertical, isLarge ? 13 : 0)
        }
        .onAppear { if model.mac.storage == nil { model.mac.look() } }
        .accessibilityElement(children: .combine)
    }
    private func line(_ icon: String, _ name: String, _ detail: String, _ tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white.opacity(0.7)).frame(width: 16)
            Text(name).truncationMode(.tail)
            Spacer(minLength: 4)
            Text(detail).monospacedDigit().foregroundStyle(tint).layoutPriority(1)
        }
        .font(.system(size: 12, weight: .medium)).lineLimit(1)
    }
}

// MARK: Clock

private struct SmallClock: View {
    let isShowing: Bool
    var body: some View {
        Tile {
            TimelineView(.periodic(from: .now, by: isShowing ? 1 : 3600)) { c in
                HStack {
                    Text(c.date, format: .dateTime.hour().minute()).font(.system(size: 24, weight: .semibold, design: .rounded)).monospacedDigit()
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(c.date, format: .dateTime.weekday(.wide)).font(.system(size: 12, weight: .semibold))
                        Text(c.date, format: .dateTime.day().month(.wide)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
        }
    }
}

/// The time, and this month.
private struct LargeClock: View {
    let isShowing: Bool
    var body: some View {
        Tile(inset: 14) {
            TimelineView(.periodic(from: .now, by: isShowing ? 1 : 3600)) { c in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.date, format: .dateTime.weekday(.wide)).font(.system(size: 12, weight: .semibold)).foregroundStyle(.orange)
                        Text(c.date, format: .dateTime.hour().minute()).font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit().minimumScaleFactor(0.6)
                        Text(c.date, format: .dateTime.day().month(.wide)).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    MonthGrid(day: Calendar.current.startOfDay(for: c.date)).equatable()
                }
            }
        }
    }
}

private struct MonthGrid: View, Equatable {
    let day: Date
    var body: some View {
        let cal = Calendar.current
        let first = cal.dateInterval(of: .month, for: day)?.start ?? day, count = cal.range(of: .day, in: .month, for: day)?.count ?? 30
        let lead = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7, today = cal.component(.day, from: day)
        let names = (0..<7).map { cal.veryShortStandaloneWeekdaySymbols[($0 + cal.firstWeekday - 1) % 7] }
        VStack(spacing: 0) {
            HStack(spacing: 0) { ForEach(0..<7, id: \.self) { Text(names[$0]).foregroundStyle(.white.opacity(0.4)).frame(width: 18, height: 14) } }
            ForEach(0..<((lead + count + 6) / 7), id: \.self) { week in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        let d = week * 7 + i - lead + 1
                        Text((1...count).contains(d) ? "\(d)" : " ").monospacedDigit().fontWeight(d == today ? .bold : .medium)
                            .foregroundStyle(d == today ? .black : .white.opacity(d < today ? 0.4 : 0.85))
                            .frame(width: 18, height: 16).background { if d == today { Circle().fill(.orange).frame(width: 16, height: 16) } }
                    }
                }
            }
        }
        .font(.system(size: 9.5, weight: .medium, design: .rounded)).fixedSize().accessibilityHidden(true)
    }
}

// MARK: Last copied

private struct SmallClip: View {
    let model: IslandModel
    @State private var copied = false
    var body: some View {
        let item = model.clipboard.items.first
        Button {
            guard let item else { return }
            model.clipboard.copy(item)
            copied = true
            Task { try? await Task.sleep(for: .seconds(1.2)); copied = false }
        } label: {
            Tile {
                HStack(spacing: 9) {
                    Image(systemName: copied ? "checkmark" : "doc.on.clipboard.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(copied ? .green : .yellow).frame(width: 18)
                    Text(item?.title ?? "Nothing copied yet").font(.system(size: 12, weight: .medium)).foregroundStyle(item == nil ? .white.opacity(0.55) : .white)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(item == nil).accessibilityHint("Copies it again")
    }
}

/// The last three things you copied. A click copies one again.
private struct LargeClip: View {
    let model: IslandModel
    @State private var copied: UUID?
    var body: some View {
        let items = Array(model.clipboard.items.prefix(3))
        Tile(inset: 7) {
            if items.isEmpty { EmptyState(icon: "doc.on.clipboard", title: "Nothing copied yet", detail: "What you copy shows here.") }
            else {
                VStack(spacing: 4) {
                    ForEach(items) { item in
                        Button {
                            model.clipboard.copy(item)
                            copied = item.id
                            Task { try? await Task.sleep(for: .seconds(1.2)); if copied == item.id { copied = nil } }
                        } label: {
                            HStack(spacing: 9) {
                                Group {
                                    if copied == item.id { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.green) }
                                    else if let icon = item.sourceIcon { Image(nsImage: icon).resizable() }
                                    else { Image(systemName: "doc.on.clipboard.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(.yellow) }
                                }
                                .frame(width: 18, height: 18)
                                Text(item.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 9).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(.rect)
                        }
                        .buttonStyle(IslandButtonStyle(radius: 10, fill: 0.06)).accessibilityHint("Copies it again").frame(maxHeight: 40)
                    }
                }
                .padding(.vertical, 7).frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }
}

// MARK: Timer

private struct SmallTimer: View {
    let timer: TimerModel
    let isShowing: Bool
    var body: some View {
        Group {
            if timer.isActive {
                HStack(spacing: 4) {
                    TimelineView(.periodic(from: .now, by: isShowing ? 0.25 : 60)) { c in
                        Text(Format.clock(timer.left(at: c.date).rounded(.up)))
                            .font(.system(size: 20, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(.orange)
                            .padding(.horizontal, 10).frame(maxHeight: .infinity).well(.orange).opacity(timer.isPaused ? 0.6 : 1)
                    }
                    .padding(.vertical, 8)
                    Spacer()
                    Button { timer.add(minutes: 1) } label: { Text("+1m").font(.system(size: 11, weight: .semibold)).frame(width: 34, height: 28) }
                        .buttonStyle(IslandButtonStyle()).accessibilityLabel("Add a minute")
                    IconButton(icon: timer.isPaused ? "play.fill" : "pause.fill", label: timer.isPaused ? "Resume" : "Pause", box: 28) { timer.toggle() }
                    IconButton(icon: "xmark", label: "Cancel timer", box: 28) { timer.cancel() }
                }
                .padding(.leading, 8).padding(.trailing, 6)
            } else {
                HStack(spacing: 5) {
                    Image(systemName: "timer").font(.system(size: 13, weight: .semibold)).foregroundStyle(.orange).padding(.trailing, 2)
                    ForEach([5, 10, 25, 45], id: \.self) { m in
                        Button { timer.start(minutes: Double(m)) } label: {
                            Text("\(m)m").font(.system(size: 11, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 28)
                        }
                        .buttonStyle(IslandButtonStyle(fill: 0.08)).accessibilityLabel("Start a \(m)-minute timer")
                    }
                }
                .padding(.leading, 11).padding(.trailing, 7)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.widget, in: .rect(cornerRadius: 16, style: .continuous))
        .animation(.smooth(duration: 0.25), value: timer.isActive)
    }
}

private struct LargeTimer: View {
    let timer: TimerModel
    let isShowing: Bool
    var body: some View {
        Group {
            if timer.isActive {
                HStack(spacing: 18) {
                    TimelineView(.periodic(from: .now, by: isShowing ? 0.5 : 60)) { c in
                        let left = timer.left(at: c.date)
                        Ring(value: left / max(timer.total, 1), tint: .orange, width: 6).frame(width: 104, height: 104)
                            .overlay { Text(Format.clock(left.rounded(.up))).font(.system(size: 22, weight: .semibold, design: .rounded)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1).padding(.horizontal, 14) }
                            .opacity(timer.isPaused ? 0.6 : 1)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text(timer.isPaused ? "Paused" : "\(Int((timer.total / 60).rounded())) min timer").font(.system(size: 13, weight: .semibold))
                        HStack(spacing: 6) {
                            Button { timer.add(minutes: 1) } label: { Text("+1m").font(.system(size: 11, weight: .semibold)).frame(width: 38, height: 32) }
                                .buttonStyle(IslandButtonStyle(fill: 0.08)).accessibilityLabel("Add a minute")
                            IconButton(icon: timer.isPaused ? "play.fill" : "pause.fill", label: timer.isPaused ? "Resume" : "Pause", size: 14, box: 32) { timer.toggle() }
                            IconButton(icon: "xmark", label: "Cancel timer", size: 13, box: 32) { timer.cancel() }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            } else {
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach([[5, 10, 15], [25, 45, 60]], id: \.self) { row in
                        GridRow {
                            ForEach(row, id: \.self) { m in
                                Button { timer.start(minutes: Double(m)) } label: {
                                    VStack(spacing: 0) {
                                        Text("\(m)").font(.system(size: 19, weight: .semibold, design: .rounded)).foregroundStyle(.orange)
                                        Text("min").font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                }
                                .buttonStyle(IslandButtonStyle(radius: 10, fill: 0.06)).accessibilityLabel("Start a \(m)-minute timer")
                            }
                        }
                    }
                }
                .padding(8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.widget, in: .rect(cornerRadius: 16, style: .continuous))
        .animation(.smooth(duration: 0.25), value: timer.isActive)
    }
}
