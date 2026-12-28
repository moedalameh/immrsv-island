// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

// MARK: Closed

/// Contents beside the notch. Laid out from the notch outwards, so nothing moves when the island grows.
struct WingsView: View {
    let model: IslandModel

    var body: some View {
        HStack(spacing: 0) {
            leading.frame(width: IslandModel.wing)
            Color.clear.frame(width: model.notch.width)
            trailing.frame(width: IslandModel.wing)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var leading: some View {
        if model.media.isPlaying {
            HStack(spacing: 8) {
                Artwork(image: model.media.artwork, side: 21, radius: 5.5, isLoading: model.media.isLoadingArtwork)
                Equalizer(isPlaying: true, color: model.media.accent).frame(width: 16, height: 13)
            }
        } else if model.timer.isActive {
            TimerCompact(timer: model.timer)
        } else if model.showsAgents {
            AgentsCompact(agents: model.agents)
        } else if model.settings.showSpeeds {
            if model.showsPet { bothSpeeds } else { speed(\.down, "arrow.down", .down) }
        }
    }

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
        } else if model.hasActivity {
            bothSpeeds
        } else {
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
            PetScene(kind: kind, place: .notch(width: model.notch.width, bothSides: model.petHasBothSides), mood: model.petMood, command: model.petCommand,
                     isActive: model.showsPet && model.phase != .open && model.alert == nil && !model.showsScene, isCalm: Resources.shared.level > .full, mind: .shared)
        }
    }
}

/// A holiday scene, across the whole strip.
struct NotchScene: NSViewRepresentable {
    let model: IslandModel
    func makeNSView(context: Context) -> HolidaySceneView { HolidaySceneView() }
    func updateNSView(_ v: HolidaySceneView, context: Context) { v.play(model.showsScene ? model.scene : nil, notch: model.notch) }
}

struct TimerCompact: View {
    let timer: TimerModel
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { c in
            let left = timer.left(at: c.date)
            HStack(spacing: 5) {
                Ring(value: left / max(timer.total, 1), tint: .orange, width: 2.5).frame(width: 13, height: 13)
                Text(Format.clock(left.rounded(.up))).font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(.orange).opacity(timer.isPaused ? 0.5 : 1)
            }
            // The ring's line goes past its frame.
            .padding(.leading, 2.5)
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
                    Text(alert.title).lineLimit(1)
                }
                .padding(.horizontal, 10).frame(width: alert.wing)
                Color.clear.frame(width: model.notch.width)
                Text(alert.value).foregroundStyle(alert.tint).lineLimit(1).monospacedDigit()
                .padding(.horizontal, 10).frame(width: alert.wing)
            }
            .font(.system(size: 12, weight: .semibold)).frame(height: model.notch.height)
        case .below:
            HStack(spacing: 11) {
                mark
                VStack(alignment: .leading, spacing: 2) {
                    Text(alert.title).font(.system(size: 12.5, weight: .semibold))
                    HStack(spacing: 4) {
                        if let badge = alert.badge {
                            Text(badge).fontWeight(.semibold).foregroundStyle(alert.tint).layoutPriority(1)
                            if !alert.value.isEmpty { Text("·").foregroundStyle(.white.opacity(0.4)) }
                        }
                        Text(alert.value).foregroundStyle(.white.opacity(0.6))
                    }
                    .font(.system(size: 11.5))
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                if alert.badge == nil { Equalizer(isPlaying: true, color: model.media.accent).frame(width: 16, height: 13) }
            }
            .padding(.horizontal, 16).frame(width: model.notch.width + 2 * IslandModel.wing, height: IslandAlert.cardHeight - 6)
            .padding(.top, model.notch.height)
        }
    }

    /// What the card is about, with how it went on its corner.
    @ViewBuilder private var mark: some View {
        if let image = alert.image {
            Artwork(image: image, side: 30, radius: 7)
                .overlay(alignment: .bottomTrailing) {
                    if alert.badge != nil {
                        Image(systemName: alert.icon).font(.system(size: 12, weight: .bold)).symbolRenderingMode(.palette).foregroundStyle(.white, alert.tint)
                            .background(.black, in: .circle).offset(x: 4, y: 4)
                    }
                }
        } else {
            Image(systemName: alert.icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(alert.tint)
                .frame(width: 30, height: 30).background(alert.tint.opacity(0.18), in: .circle)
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

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(IslandTab.allCases) { tab in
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
            .padding(.leading, 14)
            Spacer(minLength: model.notch.width)
            if model.tab == .home {
                IconButton(icon: model.isEditingHome ? "checkmark" : "square.grid.2x2.fill", label: model.isEditingHome ? "Done" : "Edit widgets", box: 24,
                           tint: model.isEditingHome ? .green : .white.opacity(0.6), hasHint: !model.isEditingHome) { model.isEditingHome.toggle() }
                    .padding(.trailing, 4).transition(.opacity)
            }
            IconButton(icon: "gearshape.fill", label: "Settings", box: 24, tint: .white.opacity(0.6)) { controller.close(); SettingsWindow.show() }
                .disabled(model.isEditingHome).opacity(model.isEditingHome ? 0.3 : 1)
                .padding(.trailing, 14)
        }
    }
}
