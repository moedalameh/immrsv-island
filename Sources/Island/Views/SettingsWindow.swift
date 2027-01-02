// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

@MainActor
enum SettingsWindow {
    static var model: IslandModel?
    private static var window: NSWindow?

    static func showPrivacy() { show(.privacy) }
    static func showAddOns() { show(.addOns) }
    private static func show(_ p: Pane) {
        UserDefaults.standard.set(p.rawValue, forKey: "settingsPane")
        show()
    }

    static func show() {
        guard model?.isEditingHome != true else { return }
        if window == nil, let model {
            let host = NSHostingController(rootView: SettingsView(model: model))
            // The window decides the size; otherwise the hidden title bar gets added on top of it.
            host.sizingOptions = []
            let w = NSWindow(contentViewController: host)
            w.title = "Island Settings"
            w.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isReleasedWhenClosed = false
            w.collectionBehavior = .moveToActiveSpace
            w.setFrame(CGRect(origin: .zero, size: SettingsView.size), display: false)
            window = w
            // A closed window keeps its views, and those would go on asking for live numbers. So it goes for good.
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak w] _ in
                MainActor.assumeIsolated {
                    let w = w
                    window = nil
                    // Not in the middle of closing.
                    DispatchQueue.main.async { w?.contentViewController = nil }
                }
            }
        }
        guard let window else { return }
        // Always the middle of the screen the pointer is on, wherever it was left last time.
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let f = screen?.frame {
            window.setFrameOrigin(CGPoint(x: (f.midX - window.frame.width / 2).rounded(), y: (f.midY - window.frame.height / 2).rounded()))
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // Activation can be refused when another app is busy; the window still has to be in front.
        window.orderFrontRegardless()
    }
}

private enum Pane: String, CaseIterable, Identifiable {
    case general, privacy, home, agents, pet, holidays, alerts, network, shortcuts, addOns
    var id: String { rawValue }
    var title: String {
        switch self {
        case .general: "General"
        case .privacy: "Privacy"
        case .home: "Home widgets"
        case .agents: "Agents"
        case .pet: "Pet"
        case .holidays: "Holidays"
        case .alerts: "Alerts and light"
        case .network: "Network and clipboard"
        case .shortcuts: "Shortcuts"
        case .addOns: "Add-ons"
        }
    }
    var icon: String {
        switch self {
        case .general: "gearshape.fill"
        case .privacy: "hand.raised.fill"
        case .home: "square.grid.2x2.fill"
        case .agents: "sparkles"
        case .pet: "pawprint.fill"
        case .holidays: "gift.fill"
        case .alerts: "bell.badge.fill"
        case .network: "wifi"
        case .shortcuts: "command"
        case .addOns: "puzzlepiece.extension.fill"
        }
    }
    var tint: Color {
        switch self {
        case .general: .gray
        case .privacy: .green
        case .home: .blue
        case .agents: .orange
        case .pet: .brown
        case .holidays: .red
        case .alerts: .pink
        case .network: .teal
        case .shortcuts: .indigo
        case .addOns: .purple
        }
    }
}

struct SettingsView: View {
    static let size = CGSize(width: 900, height: 560)
    let model: IslandModel
    @Bindable private var s = Settings.shared
    @AppStorage("settingsPane") private var pane = Pane.general
    @State private var isOverQuit = false

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 222)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(pane.title).font(.title2.bold()).padding(.leading, 22).padding(.top, 20)
                if pane == .home { homePane } else { Form { content }.formStyle(.grouped).scrollContentBackground(.hidden) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor)).ignoresSafeArea()
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Pane.allCases) { p in
                Button { pane = p } label: {
                    HStack(spacing: 9) {
                        IconTile(icon: p.icon, tint: p.tint)
                        Text(p.title).font(.system(size: 13)).lineLimit(1).fixedSize()
                        Spacer(minLength: 0)
                        if p == .general { UpdateDot() }
                    }
                    .foregroundStyle(pane == p ? .white : .primary).padding(.horizontal, 8).frame(height: 32)
                    .background(pane == p ? Color.accentColor : .clear, in: .rect(cornerRadius: 8, style: .continuous)).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityAddTraits(pane == p ? .isSelected : [])
            }
            Spacer()
            Button { NSApp.terminate(nil) } label: {
                Label("Quit Island", systemImage: "power").font(.system(size: 13, weight: .medium)).foregroundStyle(isOverQuit ? .red : .primary)
                    .frame(maxWidth: .infinity).frame(height: 32)
                    .background(isOverQuit ? AnyShapeStyle(.red.opacity(0.15)) : AnyShapeStyle(.quaternary), in: .rect(cornerRadius: 8, style: .continuous)).contentShape(.rect)
            }
            .buttonStyle(.plain).onHover { isOverQuit = $0 }.animation(.easeOut(duration: 0.12), value: isOverQuit)
            BrandCredit().padding(.top, 10)
        }
        .padding(.horizontal, 10).padding(.top, 46).padding(.bottom, 16)
        .background(.quinary)
    }

    @ViewBuilder private var content: some View {
        switch pane {
        case .general:
            UpdateSection()
            Section {
                PermissionToggle(permission: .login)
                Toggle(isOn: $s.openOnHover) { Text("Open when the pointer rests on the notch"); Text("When off, click the notch to open it.") }
                Toggle(isOn: $s.haptics) { Text("Trackpad taps"); Text("A light tap when the island opens.") }
                Toggle(isOn: $s.shelfOnDrag) { Text("Open the shelf for files"); Text("When you drag one to the notch.") }
            }
            Section {
                HStack(spacing: 10) { ForEach(PowerUse.allCases) { powerCard($0) } }.listRowInsets(.init(top: 12, leading: 12, bottom: 12, trailing: 12))
                if s.powerUse == .automatic {
                    Picker(selection: $s.savesBelow) { Text("At 20%").tag(20); Text("At 50%").tag(50); Text("Whenever it is not plugged in").tag(100) } label: { Text("On battery, start saving") }
                }
                LabeledContent("Right now") {
                    let r = Resources.shared
                    Label(r.level == .full ? "Everything is on" : r.level == .light ? "Doing less, because \(r.reason)" : "Only the essentials, because \(r.reason)",
                          systemImage: r.level == .full ? "checkmark.circle.fill" : "leaf.fill").foregroundStyle(r.level == .full ? Color.secondary : .green)
                }
            } header: { Text("Power use") } footer: {
                Text("Automatic also does less in Low Power Mode, or when your Mac is hot, busy or low on memory. Then your pet lies down, moving lights and holidays stand still, and agents and internet speed are checked less often. Alerts, timers and everything you open keep working.")
            }
        case .privacy:
            Section {
                ForEach(Permission.allCases) { PermissionToggle(permission: $0) }
            } footer: { Text("Off until you turn them on. Turning one off stops it right away and clears what it had.") }
            Section {
                Toggle(isOn: $s.listsServers) { Text("List dev servers"); Text("Looks for servers running on this Mac, only while their page is open.") }
            }
        case .home: EmptyView()
        case .addOns: AddOnSettings()
        case .agents:
            Section { PermissionToggle(permission: .agents) }
            Section {
                Toggle("Show working agents beside the notch", isOn: $s.showAgents)
                Toggle("Alert when one finishes or needs you", isOn: $s.agentAlerts)
                Toggle(isOn: $s.asksUsage) { Text("Ask Claude for your usage"); Text("Runs Claude's own command every few minutes. It asks Anthropic and costs no tokens. Off, Island only knows what the Claude app saves.") }
            }
            .disabled(!s.watchesAgents)
            if s.watchesAgents { Section("Usage") {
                if !model.agents.hasUsage { ProgressView().controlSize(.small) }
                else if model.agents.usage.isEmpty { Text("Nothing recorded yet.").foregroundStyle(.secondary) }
                ForEach(model.agents.usage, id: \.kind) { u in
                    LabeledContent {
                        Text(u.windows.map { "\($0.name) \($0.used.map { "\(Int(($0 * 100).rounded()))%" } ?? "–")" }.joined(separator: "   "))
                    } label: { Text(u.kind.rawValue); Text("Recorded \(u.asOf.formatted(.relative(presentation: .named)))") }
                }
            } }
        case .pet: petPane
        case .holidays:
            Section {
                ForEach(Holiday.allCases.map { ($0, $0.next(after: .now)) }.sorted { ($0.1?.start ?? .distantFuture) < ($1.1?.start ?? .distantFuture) }, id: \.0) { h, dates in
                    HStack(spacing: 10) {
                        IconTile(icon: h.icon, tint: h.tint)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(h.name)
                            Text([h.detail, dates.map(range)].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Preview") { model.preview(h) }.controlSize(.small).help("Show it on the island for a moment")
                        Toggle(h.name, isOn: Binding(get: { s.holidays.contains(h) }, set: { on in if on { s.holidays.insert(h) } else { s.holidays.remove(h) } })).labelsHidden()
                    }
                }
            } footer: {
                Text("The island celebrates these days from morning to night: a little world beside the notch that is alive, with visitors now and then. It stands still while nobody is at the Mac and when Island saves power. Ramadan and Eid follow the Umm al-Qura calendar, so they can differ from your country by a day.")
            }
        case .alerts:
            Section {
                Toggle(isOn: $s.edgeLight) { Text("Light around the notch"); Text("Glows in the colour of the agent at work, in orange while one waits for you, and runs along the edge when something happens.") }
            }
            Section("Show an alert for") {
                Toggle(isOn: $s.powerAlerts) { Text("Battery"); Text("Charging, on battery, low and full.") }
                Toggle(isOn: $s.networkAlerts) { Text("Internet"); Text("Lost and back, another network, and a VPN.") }
                Toggle("Headphones and speakers", isOn: $s.audioAlerts)
                Toggle(isOn: $s.deviceAlerts) { Text("Connected devices"); Text("A mouse, keyboard, display, drive or anything on USB. Also when a mouse or keyboard runs low.") }
                Toggle("Volume", isOn: $s.volumeAlerts)
                Toggle(isOn: $s.recordingAlerts) { Text("Camera and microphone"); Text("When an app turns one on or off. Island only sees that it is on.") }
                Toggle(isOn: $s.healthAlerts) { Text("Your Mac runs short"); Text("Little storage or memory left, too hot, and Low Power Mode.") }
                Toggle("Keyboard language", isOn: $s.languageAlerts)
            }
            Section("And when you have them on") {
                Toggle("Copied text and images", isOn: $s.copyAlerts).disabled(!s.clipboardEnabled)
                Toggle("Song changes", isOn: $s.trackAlerts).disabled(!s.showsMusic)
            }
        case .network:
            Section("Network") {
                PermissionToggle(permission: .speed)
                Toggle(isOn: $s.showSpeeds) { Text("Show network use beside the notch"); Text("What this Mac is downloading and uploading right now.") }
                Picker("Units", selection: $s.useBits) { Text("MB/s").tag(false); Text("Mbps").tag(true) }
            }
            Section("Clipboard") {
                PermissionToggle(permission: .clipboard)
                Toggle(isOn: $s.keepsClipboard) { Text("Keep it when Island quits"); Text("Also after an update or a restart of your Mac. Saved in a folder that only your account can read. Turning this off deletes it there.") }.disabled(!s.clipboardEnabled)
            }
        case .shortcuts:
            Section { Toggle("Use keyboard shortcuts", isOn: $s.usesShortcuts) }
            Section {
                LabeledContent("Open or close Island", value: "⌃⌥N")
                LabeledContent("Open the clipboard", value: "⌃⌥V")
                LabeledContent("Copy an item from it", value: "⌃⌥1 to ⌃⌥9")
                LabeledContent("Next or previous tab", value: "Swipe with two fingers")
                LabeledContent("Close", value: "Click anywhere else")
            } footer: {
                Text("The island never takes the keyboard. You can keep typing in any app while it is open.")
            }
        }
    }

    private func powerCard(_ p: PowerUse) -> some View {
        let isOn = s.powerUse == p
        return Button { s.powerUse = p } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Image(systemName: p.icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary))
                    Spacer()
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle").foregroundStyle(isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
                }
                .frame(height: 20)
                Text(p.title).font(.system(size: 13, weight: .semibold))
                Text(p.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(11).frame(maxWidth: .infinity, minHeight: 98, alignment: .topLeading)
            .background(isOn ? AnyShapeStyle(Color.accentColor.opacity(0.12)) : AnyShapeStyle(.quaternary.opacity(0.5)), in: .rect(cornerRadius: 10, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(isOn ? Color.accentColor : .clear, lineWidth: 1.5) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// Your Home at the top, exactly as it is in the island, and everything you can add under it.
    /// Not in a form: its list would take the drags.
    private var homePane: some View {
        HomeBoard(model: model, isEditing: true, isLive: true, isInWindow: true)
            .frame(maxWidth: .infinity).padding(.top, 18)
            .onAppear { model.system.setActive(true) }.onDisappear { model.system.setActive(false) }
    }
    @ViewBuilder private var petPane: some View {
            Section {
                HStack(spacing: 12) {
                    ForEach(PetKind.allCases) { petCard($0) }
                    noPetCard
                }
                .listRowInsets(.init(top: 12, leading: 12, bottom: 12, trailing: 12))
            }
            Section {
                ForEach(PetKind.allCases) { k in
                    TextField(k.isCat ? "Cat's name" : "Dog's name", text: Binding(
                        get: { s.petNames[k.rawValue] ?? "" },
                        set: { s.petNames[k.rawValue] = $0.isEmpty ? nil : String($0.prefix(16)) }
                    ), prompt: Text(k.defaultName))
                }
            }
            Section {
                Toggle(isOn: $s.petByNotch) { Text("Live beside the notch"); Text("When off, your pet is only in its Home widget.") }.disabled(s.pet == nil)
                let isFull = !s.home.contains(.pet) && s.home.free == 0
                Toggle(isOn: Binding(get: { s.home.contains(.pet) }, set: { on in if on { s.home.add(.pet) } else { s.home.remove(.pet) } })) {
                    Text("Look after it on the Home tab")
                    Text(isFull ? "Home is full. Collapse or remove a widget first." : "Adds its widget, where you feed it, play with it and put it to bed.")
                }
                .disabled(s.pet == nil || isFull)
            }
            if let pet = s.pet {
                let care = PetMind.shared.care(for: pet), isPaused = PetMind.shared.caring != pet
                Section {
                    level("Bond", "heart.fill", care.bond, .pink, low: 0)
                    level("Food", PetNeed.food.icon, care.food, PetNeed.food.tint)
                    level("Fun", PetNeed.fun.icon, care.fun, PetNeed.fun.tint)
                    level("Energy", PetNeed.energy.icon, care.energy, PetNeed.energy.tint)
                    LabeledContent("Days in a row", value: care.streak.formatted())
                    LabeledContent("Time looked after", value: Duration.seconds(care.cared).formatted(.units(allowed: [.days, .hours, .minutes], width: .wide, maximumUnitCount: 2)))
                    Toggle("Remind me when it needs something", isOn: $s.petReminders)
                } header: { Text(isPaused ? "\(pet.name) · Paused" : pet.name) } footer: {
                    Text(isPaused ? "Nothing changes while \(pet.name) is not on Home. Add the widget and it carries on from exactly here."
                         : "It gets hungry, bored and tired while you use your Mac, and only you can put that right. It eats and plays when it wants to, not every time you click. The bond grows a little each day you feed it and play with it, so it takes weeks. Nothing changes while your Mac is closed, asleep or off.")
                }
            }
    }

    private func level(_ name: String, _ icon: String, _ v: Double, _ tint: Color, low: Double = PetMind.low) -> some View {
        LabeledContent {
            HStack(spacing: 10) {
                Meter(value: v, tint: v < low ? .red : tint, track: .primary.opacity(0.12)).frame(width: 180, height: 6)
                Text("\(Int((v * 100).rounded()))%").monospacedDigit().frame(width: 40, alignment: .trailing)
            }
        } label: { Label { Text(name) } icon: { Image(systemName: icon).foregroundStyle(tint) } }
    }
    private func range(_ d: DateInterval) -> String {
        let last = d.end.addingTimeInterval(-3600)
        return Calendar.current.isDate(d.start, inSameDayAs: last) ? d.start.formatted(.dateTime.day().month().year())
            : (d.start..<last).formatted(.interval.day().month().year())
    }

    private func petCard(_ k: PetKind) -> some View {
        choice(k.name, isOn: s.pet == k) { s.pet = k } content: { PetScene(kind: k, place: .room, mood: s.pet == k ? .hello : .free, isActive: true).allowsHitTesting(false) }
    }
    private var noPetCard: some View {
        choice("No pet", isOn: s.pet == nil) { s.pet = nil } content: { Image(systemName: "nosign").font(.system(size: 26)).foregroundStyle(.white.opacity(0.4)) }
    }
    private func choice(_ name: String, isOn: Bool, action: @escaping () -> Void, @ViewBuilder content: () -> some View) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                ZStack { Color.black; content() }
                    .frame(height: 112).clipShape(.rect(cornerRadius: 12, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(isOn ? Color.accentColor : .clear, lineWidth: 3) }
                Text(name).font(.system(size: 12, weight: isOn ? .semibold : .regular))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct IconTile: View {
    let icon: String
    let tint: Color
    var body: some View {
        Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white).frame(width: 22, height: 22)
            .background(tint.gradient, in: .rect(cornerRadius: 6, style: .continuous))
    }
}
