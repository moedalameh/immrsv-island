// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

enum IslandTab: Hashable, Identifiable {
    case home, agents, clipboard, shelf, network, servers
    /// One that a person added (`AddOns`), by its folder's name.
    case addOn(String)
    static let own: [IslandTab] = [.home, .agents, .clipboard, .shelf, .network, .servers]
    @MainActor static var all: [IslandTab] { own + AddOns.shared.tabs.map { .addOn($0.id) } }
    @MainActor init?(name: String) { if let t = Self.all.first(where: { $0.id == name }) { self = t } else { return nil } }
    var id: String { if case .addOn(let id) = self { id } else { "\(self)" } }
    @MainActor private var addOn: AddOn? { if case .addOn(let id) = self { AddOns.shared.find(id) } else { nil } }

    @MainActor var icon: String {
        switch self {
        case .home: "house.fill"
        case .agents: "sparkles"
        case .clipboard: "doc.on.clipboard.fill"
        case .shelf: "tray.fill"
        case .network: "chart.bar.xaxis"
        case .servers: "server.rack"
        case .addOn: addOn?.icon ?? "puzzlepiece.extension.fill"
        }
    }

    @MainActor var title: String {
        switch self {
        case .home: "Home"
        case .agents: "Agents"
        case .clipboard: "Clipboard"
        case .shelf: "Shelf"
        case .network: "Network"
        case .servers: "Dev servers"
        case .addOn(let id): addOn?.name ?? id
        }
    }

    /// Height of the content under the notch strip.
    @MainActor var contentHeight: CGFloat {
        switch self {
        case .addOn: addOn?.tab?.height ?? 158
        case .home: 158
        case .agents: 304
        case .clipboard: 268
        case .shelf: 158
        case .network: 246
        case .servers: 232
        }
    }
}

struct IslandAlert: Equatable, Identifiable {
    enum Style { case side, below }
    /// The height a `.below` alert adds under the notch.
    static let belowHeight: CGFloat = 30
    let id = UUID()
    var icon: String
    var tint: Color = .white
    var title: String
    var value: String = ""
    /// A bar in place of the value, for something you turn up and down.
    var level: Double?
    var image: NSImage?
    var style: Style = .side
    /// The status on a `.below` alert. Without it, it is a song, and the playing indicator shows.
    var badge: String?
    /// Where the island opens if you go to it while the alert shows.
    var tab: IslandTab?
    /// The session it is about: a click goes straight to that conversation.
    var agent: Agent?
    var duration: Double = 2.2
    /// Alerts with the same key replace each other in place instead of animating a new one in.
    var key: String
    /// Sends a light around the edge in the alert's colour.
    var glows = false

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }

    /// The sides of a `.below` alert, wide enough for its status.
    var belowWing: CGFloat {
        let status = ((badge ?? "") as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 11.5, weight: .semibold)]).width
        return max(IslandModel.wing, status + 2 * IslandModel.margin)
    }

    /// Both sides use the same width so the island stays centred on the notch.
    var wing: CGFloat {
        func width(_ s: String) -> CGFloat {
            (s as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold)]).width
        }
        let left = width(title) + 58
        let right = width(value) + 32
        // Never wider than the open island.
        return min(max(left, right, 78), 215)
    }
}

/// What the island is showing. `IslandStage` animates whenever `layoutKey` changes.
@MainActor @Observable
final class IslandModel {
    enum Phase { case closed, hover, open }

    /// The least width of each side of the closed island, and what always stays free at the edges of a side.
    nonisolated static let wing: CGFloat = 74, margin: CGFloat = 14
    static let openWidth: CGFloat = 620

    var phase: Phase = .closed
    var tab: IslandTab = .home
    var alert: IslandAlert?
    var isFullscreen = false
    var isDropTarget = false
    /// Opened from the keyboard: stays open until Esc or a click elsewhere.
    var isPinned = false
    var isEditingHome = false
    var petCommand: PetCommand?
    var notch = CGSize(width: 180, height: 32)

    let settings = Settings.shared
    let network = NetworkMonitor()
    let clipboard = ClipboardStore()
    let media = MediaController()
    let timer = TimerModel()
    let system = SystemStats()
    let power = PowerMonitor()
    let audio = AudioMonitor()
    let mac = MacMonitor()
    let servers = ServerMonitor()
    let agents = AgentMonitor()
    let shelf = ShelfStore()
    let speed: InternetSpeed

    init() {
        speed = InternetSpeed(network: network)
        Resources.shared.power = power
        power.onChange = { Resources.shared.evaluate() }
        today = Date()
        // At midnight the island moves on to the new day right away.
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.today = Date() }
        }
        tune()
        agents.isUsageSeen = { [weak self] in self.map { $0.isShowing(.agents) || $0.isShowing(.home) && $0.settings.home.contains(.usage) } ?? false }
        followSwitches()
        PetMind.shared.remind = { [weak self] pet, need, value in
            guard let self, self.phase == .closed, self.alert == nil, !self.isFullscreen else { return false }
            self.post(.init(icon: need.icon, tint: .orange, title: need.title(pet), value: "\(Int(value * 100))%", tab: .home, duration: 3.5, key: "pet"))
            return true
        }
    }

    /// What you did not allow does not run at all, and stops the moment you turn it off.
    private func followSwitches() {
        let on = withObservationTracking {
            (agents: settings.watchesAgents, usage: settings.asksUsage, clipboard: settings.clipboardEnabled, music: settings.showsMusic, speed: settings.checksSpeed,
             // Not before the welcome has said that it does.
             updates: settings.checksUpdates && settings.hasChosen)
        } onChange: { [weak self] in DispatchQueue.main.async { MainActor.assumeIsolated { self?.followSwitches() } } }
        agents.asksClaude = on.agents && on.usage
        agents.watch(on.agents); clipboard.watch(on.clipboard); media.watch(on.music); Updates.shared.watch(on.updates)
        if checkedSpeed, !on.speed { speed.forget() }
        checkedSpeed = on.speed
    }

    @ObservationIgnored private var checkedSpeed = false

    /// The network counters are read every second only while someone can see them.
    private func tune() {
        withObservationTracking {
            let isSeen = !isFullscreen && phase != .open && settings.showSpeeds
            network.tick(every: isShowing(.network) || showsUsage ? 1 : !isSeen ? 5 : Resources.shared.level == .full ? 1 : 3)
        } onChange: { [weak self] in DispatchQueue.main.async { MainActor.assumeIsolated { self?.tune() } } }
    }

    /// The large network widget draws this Mac's use, second by second.
    private var showsUsage: Bool { isShowing(.home) && settings.home.contains(.network) && (settings.home.size(of: .network) == 2 || settings.home.columns.contains([.network])) }
    /// Closes the island, for a widget that opens something else.
    @ObservationIgnored var leave: (() -> Void)?

    // MARK: Who made it

    /// The page waits behind the logo. Only the first time the island opens.
    private(set) var showsIntro = false
    @ObservationIgnored private var introTask: Task<Void, Never>?
    @ObservationIgnored private var introStart = Date.distantPast

    func beginIntro() {
        guard !settings.hasSeenIntro, !showsIntro else { return }
        showsIntro = true
        introStart = Date()
        introTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Intro.duration))
            if !Task.isCancelled { self?.endIntro() }
        }
    }
    func endIntro() {
        guard showsIntro else { return }
        introTask?.cancel()
        showsIntro = false
        // Someone who only brushed past the notch gets to see it next time.
        if Date().timeIntervalSince(introStart) > 1.8 { settings.hasSeenIntro = true }
    }

    /// The island asks what it may do, in place of its pages, until you have answered.
    var showsWelcome: Bool { phase == .open && !showsIntro && !settings.hasChosen }

    // MARK: Holidays

    private var today = Date()
    private var previewed: Holiday?
    /// Counts up, so that a preview of the day it already is shows something too.
    private(set) var previews = 0
    @ObservationIgnored private var previewTask: Task<Void, Never>?
    /// The island looks out on this holiday's little world, all day long.
    var theme: Holiday? { previewed ?? Holiday.current(on: today, from: settings.holidays) }
    var showsWorld: Bool { theme != nil && !isFullscreen && !showsIntro && !showsWelcome }

    /// Shows how a holiday looks, for a moment.
    func preview(_ h: Holiday) {
        previewTask?.cancel()
        previewed = h; previews += 1
        previewTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(18))
            if !Task.isCancelled { self?.previewed = nil }
        }
    }

    /// The sides of the notch where nothing else is: the holiday's sky shows there.
    var isLeftFree: Bool { alert == nil && !hasActivity && !showsAgents && !settings.showSpeeds && note == nil }
    var isRightFree: Bool { !isRightWritten && !showsPet }
    var isRightJustPet: Bool { !isRightWritten && showsPet }
    private var isRightWritten: Bool { alert != nil || showsAgents || media.isPlaying && timer.isActive || settings.showSpeeds && hasActivity || isNoteRight }
    /// What an add-on says beside the notch, on the side that has room: none when both are taken.
    var note: AddOnContent.Note? {
        guard let n = AddOns.shared.note, isLeftOpen || !showsPet && !(settings.showSpeeds && hasActivity) && !showsAgents && !(media.isPlaying && timer.isActive) else { return nil }
        return n
    }
    private var isLeftOpen: Bool { !hasActivity && !showsAgents && !settings.showSpeeds }
    var isNoteRight: Bool { note != nil && !isLeftOpen }

    @ObservationIgnored private var alertTask: Task<Void, Never>?

    var hasActivity: Bool { media.isPlaying || timer.isActive }
    var showsAgents: Bool { settings.showAgents && !(agents.working.isEmpty && agents.waiting.isEmpty) }
    var showsWings: Bool { !isFullscreen && (settings.showSpeeds || hasActivity || showsAgents || showsPet || theme != nil || note != nil) }

    /// The pet gives up its place when both sides of the notch are busy.
    var showsPet: Bool {
        settings.pet != nil && settings.petByNotch && !isFullscreen && !(media.isPlaying && timer.isActive) && !(hasActivity && showsAgents)
    }
    var petHasBothSides: Bool { !settings.showSpeeds && !hasActivity && !showsAgents && note == nil }
    var isAgentWaiting: Bool { settings.showAgents && !agents.waiting.isEmpty }
    var petMood: PetMood { isAgentWaiting ? .waiting : media.isPlaying ? .music : phase == .hover ? .hello : .free }

    func contentHeight(_ t: IslandTab) -> CGFloat { t.contentHeight + (t == .home && isEditingHome ? HomePage.galleryHeight : 0) }

    var size: CGSize {
        if phase == .open {
            return CGSize(width: Self.openWidth, height: notch.height + (showsWelcome ? WelcomePage.height : contentHeight(tab)) + (showsWorld ? HolidayWorld.drop : 0))
        }
        // Closed, it is exactly as high as the notch, whatever it shows. Only a message that hangs below makes it higher.
        var s = CGSize(width: notch.width + (showsWings ? 2 * side : 0), height: notch.height)
        if let alert {
            switch alert.style {
            case .side: s.width = notch.width + 2 * alert.wing
            case .below:
                s.width = notch.width + 2 * alert.belowWing
                s.height += IslandAlert.belowHeight + (showsWorld ? HolidayWorld.drop : 0)
            }
        }
        if phase == .hover { s.width += 12; s.height += 5 }
        return s
    }

    /// The width of each side now: wider than `wing` only while what is in one of them needs it.
    private(set) var side = IslandModel.wing
    @ObservationIgnored private var contents: (left: CGFloat, right: CGFloat) = (0, 0)
    @ObservationIgnored private var widest: CGFloat = 0
    @ObservationIgnored private var narrowing: Task<Void, Never>?

    func fit(left: CGFloat) { contents.left = left; fit() }
    func fit(right: CGFloat) { contents.right = right; fit() }

    /// Wider right away, narrower only once it has been enough for a while: speeds change every second.
    private func fit() {
        let needed = max(Self.wing, (max(contents.left, contents.right) + 2 * Self.margin).rounded(.up))
        guard needed < side else {
            narrowing?.cancel(); narrowing = nil
            if needed > side { side = needed }
            return
        }
        guard narrowing == nil else { widest = max(widest, needed); return }
        widest = needed
        narrowing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard let self, !Task.isCancelled else { return }
            self.narrowing = nil
            self.side = self.widest
            self.fit()
        }
    }

    struct LayoutKey: Equatable { var phase: Phase; var tab: IslandTab; var alert: String?; var size: CGSize; var showsIntro: Bool; var showsWelcome: Bool }
    var layoutKey: LayoutKey { .init(phase: phase, tab: tab, alert: alert?.key, size: size, showsIntro: showsIntro, showsWelcome: showsWelcome) }

    /// The light around the edge. `IslandStage` applies it separately from the layout.
    var lightMode: EdgeLight.Mode {
        guard !isFullscreen, settings.edgeLight else { return .off }
        if isAgentWaiting { return .waiting }
        if showsAgents { return .working(Agent.Kind.allCases.filter { k in agents.working.contains { $0.kind == k } }) }
        return theme.map { .holiday($0) } ?? .off
    }
    var lightMoves: Bool { phase != .open && (isAgentWaiting || Resources.shared.level == .full) }

    /// Pages stay alive while hidden, so anything that polls or animates checks this first.
    func isShowing(_ t: IslandTab) -> Bool { phase == .open && tab == t && !showsWelcome }

    func post(_ new: IslandAlert) {
        guard phase != .open else { return }
        // An agent's message stays for as long as it takes to read. What only passes by does not cut it off.
        if let now = alert, now.agent != nil, new.agent == nil, !new.glows { return }
        alert = new
        alertTask?.cancel()
        alertTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(new.duration))
            guard !Task.isCancelled else { return }
            self?.alert = nil
            // Good news and warnings do not leave the pet cold.
            if new.glows { self?.petCommand = .init(act: .cheer) }
        }
    }

    func clearAlert() {
        alertTask?.cancel()
        alert = nil
    }

    func stepTab(_ delta: Int) {
        guard !showsIntro, !showsWelcome, !isEditingHome else { return }
        let all = IslandTab.all
        let i = (all.firstIndex(of: tab) ?? 0) + delta
        if all.indices.contains(i) { tab = all[i] }
    }
}
