// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

// MARK: Closed

/// Contents beside the notch. Laid out from the notch outwards, so nothing moves when the island grows.
struct WingsView: View {
    let model: IslandModel

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) { leading }.fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { model.fit(left: $0) }
                .frame(width: model.side)
            Color.clear.frame(width: model.notch.width)
            HStack(spacing: 0) { trailing }.fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { model.fit(right: $0) }
                .frame(width: model.side)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Room for the ground of the holiday (`HolidayWorld.strip`).
        .offset(y: model.showsWorld ? -3 : 0)
        // The same spring as the island, so what is in a side stays in its middle.
        .animation(.spring(duration: 0.36, bounce: 0.08), value: model.side)
    }

    @ViewBuilder private var leading: some View {
        if model.media.isPlaying {
            HStack(spacing: 8) {
                Artwork(image: model.media.artwork, side: 21, radius: 5.5, isLoading: model.media.isLoadingArtwork)
                if !isSpread { bars }
            }
        } else if model.timer.isActive {
            TimerCompact(timer: model.timer, part: isSpread ? .ring : .all)
        } else if model.showsAgents {
            AgentsCompact(agents: model.agents, showsState: model.showsPet)
        } else if model.settings.showSpeeds {
            if model.showsPet || model.theme != nil || model.note != nil { bothSpeeds } else { speed(\.down, "arrow.down", .down) }
        } else if let n = model.note {
            AddOnNote(note: n)
        }
    }

    /// A song or a timer that has the notch to itself uses both sides of it.
    private var isSpread: Bool { model.media.isPlaying != model.timer.isActive && !model.showsAgents && !model.showsPet && !model.settings.showSpeeds && model.theme == nil && model.note == nil }
    private var bars: some View { Equalizer(isPlaying: true, color: model.media.accent).frame(width: 16, height: 13) }

    private var bothSpeeds: some View {
        VStack(alignment: .leading, spacing: 0) {
            speed(\.down, "arrow.down", .down, small: true)
            speed(\.up, "arrow.up", .up, small: true)
        }
    }

    @ViewBuilder private var trailing: some View {
        if model.showsPet {
            Color.clear
        } else if model.media.isPlaying && model.timer.isActive {
            TimerCompact(timer: model.timer)
        } else if model.hasActivity && model.showsAgents {
            AgentsCompact(agents: model.agents)
        } else if model.showsAgents {
            AgentsTime(agents: model.agents)
        } else if isSpread {
            if model.media.isPlaying { bars } else { TimerCompact(timer: model.timer, part: .time) }
        } else if model.settings.showSpeeds, model.hasActivity {
            bothSpeeds
        } else if model.isNoteRight, let n = model.note {
            AddOnNote(note: n)
        } else if let h = model.theme {
            if h.hasWords { HolidayWords(holiday: h) }
        } else if model.settings.showSpeeds {
            speed(\.up, "arrow.up", .up)
        }
    }

    private func speed(_ v: KeyPath<NetworkMonitor, Double>, _ icon: String, _ tint: Color, small: Bool = false) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: small ? 7 : 9, weight: .heavy)).foregroundStyle(tint)
            LiveSpeed(network: model.network, value: v, isLive: model.phase != .open && model.showsWings, size: small ? 9.5 : 12, unitSize: small ? 7.5 : 9)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(icon == "arrow.down" ? "Download speed" : "Upload speed")
    }
}

/// The pet beside the notch. With nothing else to show there it has both sides, and walks behind the camera between them.
struct NotchPet: View {
    let model: IslandModel
    var body: some View {
        if let kind = model.settings.pet {
            PetScene(kind: kind, place: .notch(width: model.notch.width, side: model.side, bothSides: model.petHasBothSides), mood: model.petMood, command: model.petCommand,
                     isActive: model.showsPet && model.phase != .open && model.alert == nil, isCalm: Resources.shared.level > .full, mind: .shared)
        }
    }
}

struct TimerCompact: View {
    enum Part { case all, ring, time }
    let timer: TimerModel
    var part = Part.all
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { c in
            let left = timer.left(at: c.date)
            HStack(spacing: 5) {
                if part != .time { Ring(value: left / max(timer.total, 1), tint: .orange, width: 2.5).frame(width: 13, height: 13) }
                if part != .ring {
                    Text(Format.clock(left.rounded(.up))).font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(.orange).opacity(timer.isPaused ? 0.5 : 1)
                }
            }
            // The ring's line goes past its frame.
            .padding(.leading, part == .time ? 0 : 2.5)
        }
    }
}

/// Keeps the last alert on screen while the island closes over it.
struct AlertHost: View {
    let model: IslandModel
    @State private var last: IslandAlert?
    var body: some View {
        ZStack(alignment: .top) { if let a = model.alert ?? last { AlertView(alert: a, model: model) } }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .onChange(of: model.alert) { _, new in if let new { last = new } }
    }
}

struct AlertView: View {
    let alert: IslandAlert
    let model: IslandModel

    var body: some View {
        switch alert.style {
        case .side:
            HStack(spacing: 0) {
                HStack(spacing: 7) {
                    glyph
                    Text(alert.title).lineLimit(1).minimumScaleFactor(0.85)
                }
                .padding(.horizontal, 10).frame(width: alert.wing)
                Color.clear.frame(width: model.notch.width)
                Group {
                    if let level = alert.level { Meter(value: level, tint: alert.tint).frame(height: 5).padding(.horizontal, 4).accessibilityLabel(alert.value) }
                    else { Text(alert.value).foregroundStyle(alert.tint).lineLimit(1).monospacedDigit() }
                }
                .padding(.horizontal, 10).frame(width: alert.wing)
            }
            .font(.system(size: 12, weight: .semibold)).frame(height: model.notch.height).offset(y: model.showsWorld ? -3 : 0)
        case .below:
            // What it is on the left, how it went on the right, and what it says under the notch.
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    glyph.frame(width: alert.belowWing)
                    Color.clear.frame(width: model.notch.width)
                    Group {
                        if let badge = alert.badge { Text(badge).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(alert.tint).lineLimit(1) }
                        else { Equalizer(isPlaying: true, color: model.media.accent).frame(width: 16, height: 13) }
                    }
                    .frame(width: alert.belowWing)
                }
                .frame(height: model.notch.height)
                HStack(spacing: 5) {
                    Text(alert.title).fontWeight(.semibold).layoutPriority(1)
                    Text(alert.value).foregroundStyle(.white.opacity(0.6))
                }
                .font(.system(size: 12)).lineLimit(1).padding(.horizontal, 18).frame(height: IslandAlert.belowHeight - 6)
                .frame(width: model.notch.width + 2 * alert.belowWing)
            }
        }
    }

    @ViewBuilder private var glyph: some View {
        if let image = alert.image { Artwork(image: image, side: 21, radius: 5.5) }
        else { Image(systemName: alert.icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(alert.tint).symbolRenderingMode(.hierarchical) }
    }
}

struct Artwork: View {
    let image: NSImage?
    let side: CGFloat
    let radius: CGFloat
    var isLoading = false
    var body: some View {
        ZStack {
            if isLoading { Skeleton(radius: radius).transition(.opacity) }
            else if let image { Image(nsImage: image).resizable().interpolation(.high).scaledToFill().transition(.opacity) }
            else {
                Rectangle().fill(.white.opacity(0.12))
                Image(systemName: "music.note").font(.system(size: side * 0.42, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
            }
        }
        .frame(width: side, height: side).clipShape(.rect(cornerRadius: radius, style: .continuous))
        .animation(.smooth(duration: 0.3), value: image)
        .animation(.smooth(duration: 0.3), value: isLoading)
    }
}

// MARK: Open

struct PageFrame<Content: View>: View {
    let tab: IslandTab
    var extra: CGFloat = 0
    @ViewBuilder let content: Content
    var body: some View {
        content.padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 14).frame(height: tab.contentHeight + extra).coordinateSpace(.named("page"))
    }
}

struct HeaderView: View {
    let model: IslandModel
    let controller: IslandController
    @Namespace private var tabs

    private var addOns: [IslandTab] { AddOns.shared.tabs.map { .addOn($0.id) } }
    /// As many as fit there. With more, the ones around the tab you are on.
    private var room: Int { Updates.shared.available == nil ? 3 : 1 }
    private var first: Int { (addOns.firstIndex(of: model.tab) ?? 0) / room * room }
    private var added: [IslandTab] { addOns.count > room ? Array(addOns[first..<min(addOns.count, first + room)]) : addOns }

    private func bar(_ list: [IslandTab]) -> some View {
        HStack(spacing: 2) {
            ForEach(list) { tab in
                Button { model.tab = tab } label: {
                    Image(systemName: tab.icon).font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(model.tab == tab ? .white : .white.opacity(0.5))
                        .frame(width: 30, height: 23)
                        .background { if model.tab == tab { Capsule().fill(.white.opacity(0.18)).matchedGeometryEffect(id: "tab", in: tabs) } }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain).hint(tab.title).accessibilityLabel(tab.title)
                .accessibilityAddTraits(model.tab == tab ? .isSelected : [])
            }
        }
        .disabled(model.isEditingHome).opacity(model.isEditingHome ? 0.3 : 1)
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: model.tab)
    }

    var body: some View {
        HStack(spacing: 0) {
            bar(IslandTab.own).padding(.leading, 14).frame(width: (IslandModel.openWidth - model.notch.width) / 2, alignment: .leading)
            Color.clear.frame(width: model.notch.width)
            // What people added is on the other side of the notch.
            bar(added).padding(.leading, 8)
            if addOns.count > room { IconButton(icon: "chevron.right", label: "More add-ons", size: 10, box: 22, tint: .white.opacity(0.5), hasHint: true) { model.tab = addOns[(first + room) % addOns.count] }.disabled(model.isEditingHome) }
            Spacer(minLength: 0)
            if model.tab == .home {
                IconButton(icon: model.isEditingHome ? "checkmark" : "square.grid.2x2.fill", label: model.isEditingHome ? "Done" : "Edit widgets", box: 24,
                           tint: model.isEditingHome ? .green : .white.opacity(0.6), hasHint: !model.isEditingHome) { model.isEditingHome.toggle() }
                    .padding(.trailing, 4).transition(.opacity)
            }
            UpdateButton().disabled(model.isEditingHome).opacity(model.isEditingHome ? 0.3 : 1).padding(.trailing, 4)
            IconButton(icon: "gearshape.fill", label: "Settings", box: 24, tint: .white.opacity(0.6)) { controller.close(); SettingsWindow.show() }
                .overlay(alignment: .topTrailing) { UpdateDot().padding(1.5).background(.black, in: .circle).offset(x: 0.5, y: -0.5).allowsHitTesting(false) }
                .disabled(model.isEditingHome).opacity(model.isEditingHome ? 0.3 : 1)
                .padding(.trailing, 14)
        }
    }
}
