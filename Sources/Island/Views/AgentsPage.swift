// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

extension Agent.State {
    var title: String { switch self { case .needsYou: "Needs you"; case .working: "Working"; case .open: "Open"; case .done: "Done" } }
    var tint: Color { switch self { case .needsYou: .orange; case .working: .down; case .open: .gray; case .done: .green } }
}

struct AgentsPage: View {
    let model: IslandModel
    let controller: IslandController
    @State private var filter: Agent.State?
    @State private var turns = 0.0
    /// Shown for a moment when a refresh finds nothing newer from Claude.
    @State private var tellsWhy = false

    var body: some View {
        if model.settings.watchesAgents { sessions } else { TurnOnPage(permission: .agents) }
    }

    private var sessions: some View {
        let all = model.agents.agents ?? []
        let list = all.filter { filter == nil || $0.state == filter }
        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                Text("Agents").font(.system(size: 13, weight: .semibold)).padding(.leading, 6)
                Spacer()
                ForEach([Agent.State.needsYou, .working, .done], id: \.self) { s in
                    StatusChip(state: s, count: all.count { $0.state == s }, isOn: filter == s) { filter = filter == s ? nil : s }
                        .loading(model.agents.agents == nil || Loading.isHeld, radius: 12)
                }
                Button(action: refresh) {
                    Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.8)).rotationEffect(.degrees(turns * 360)).frame(width: 26, height: 24)
                }
                .buttonStyle(IslandButtonStyle(radius: 12, fill: 0.07)).accessibilityLabel("Refresh")
            }
            .frame(height: 24)
            Group {
                if model.agents.agents == nil || Loading.isHeld {
                    SkeletonRows(count: 3, height: 46)
                } else if list.isEmpty {
                    EmptyState(icon: "sparkles", title: filter == nil ? "No recent sessions" : "Nothing here right now",
                               detail: "Sessions from the last three days show up here.")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 5) {
                            ForEach(list) { AgentRow(agent: $0, model: model, open: open).transition(.opacity.combined(with: .scale(scale: 0.96))) }
                        }
                        .animation(.spring(response: 0.34, dampingFraction: 0.84), value: list.map { "\($0.id)\($0.state)" })
                    }
                    .scrollIndicators(.never).clipShape(.rect(cornerRadius: 13, style: .continuous))
                }
            }
            if !model.agents.hasUsage || Loading.isHeld {
                HStack(spacing: 8) { ForEach(AgentMonitor.metered, id: \.self) { UsageLoading(kind: $0) } }.frame(height: 52)
            } else if !model.agents.usage.isEmpty {
                HStack(spacing: 8) { ForEach(model.agents.usage, id: \.kind) { UsageCard(usage: $0, tellsWhy: tellsWhy && $0.kind == .claude && $0.asOf.timeIntervalSinceNow < -16 * 60) } }.frame(height: 52)
            }
        }
        .onChange(of: model.isShowing(.agents)) { _, on in if !on { model.agents.markSeen(); filter = nil; tellsWhy = false } }
        .onChange(of: all.contains { $0.state == filter }) { _, any in if !any { filter = nil } }
    }

    private func refresh() {
        withAnimation(.easeInOut(duration: 0.7)) { turns += 1 }
        Task {
            await model.agents.refreshNow()
            // Claude checks every 5 to 15 minutes, unless its own checks are paused.
            guard let c = model.agents.usage.first(where: { $0.kind == .claude }), c.asOf.timeIntervalSinceNow < -16 * 60 else { return }
            withAnimation(.smooth(duration: 0.25)) { tellsWhy = true }
            try? await Task.sleep(for: .seconds(7))
            withAnimation(.smooth(duration: 0.25)) { tellsWhy = false }
        }
    }
    private func open(_ a: Agent) { model.agents.open(a); controller.close() }
}

/// How many sessions are in a state. Click to see only those.
private struct StatusChip: View {
    let state: Agent.State
    let count: Int
    let isOn: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Circle().fill(state.tint).frame(width: 6, height: 6)
                Text("\(count)").fontWeight(.bold).monospacedDigit()
                Text(state.title).foregroundStyle(.white.opacity(0.7))
            }
            .font(.system(size: 11, weight: .medium)).padding(.horizontal, 9).frame(height: 24)
            .overlay { if isOn { Capsule().strokeBorder(state.tint.opacity(0.8)) } }
        }
        .buttonStyle(IslandButtonStyle(radius: 12, fill: isOn ? 0.16 : 0.07))
        .opacity(count == 0 ? 0.4 : 1).disabled(count == 0)
    }
}

private struct AgentRow: View {
    let agent: Agent
    let model: IslandModel
    let open: (Agent) -> Void
    @State private var hovering = false
    @State private var confirming = false

    var body: some View {
        HStack(spacing: 10) {
            AgentIcon(kind: agent.kind, size: 28)
                .overlay(alignment: .bottomTrailing) {
                    // The state sits on the icon, like a badge.
                    AgentGlyph(state: agent.state, color: agent.kind.color, size: 11).padding(2).background(.black, in: .circle).offset(x: 6, y: 5)
                }
                .padding(.trailing, 3)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(agent.title).font(.system(size: 12, weight: .semibold))
                    Text(agent.folder).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.45))
                }
                .lineLimit(1)
                Text(line).font(.system(size: 11)).foregroundStyle(agent.state == .needsYou ? .white.opacity(0.95) : .white.opacity(0.6))
                    .lineLimit(agent.state == .needsYou ? 2 : 1).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            trailing
        }
        .padding(.leading, 10).padding(.trailing, 8).padding(.vertical, 7).frame(minHeight: 46)
        .background { background }
        .contentShape(.rect)
        .onTapGesture { if agent.canOpen, !confirming { open(agent) } }
        .onHover { hovering = $0; if !$0 { confirming = false } }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .animation(.easeOut(duration: 0.12), value: confirming)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(agent.title), \(agent.kind.rawValue), \(agent.state.title), \(line)")
    }

    @ViewBuilder private var background: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        switch agent.state {
        case .needsYou: shape.fill(.orange.opacity(hovering ? 0.26 : 0.18)).overlay { shape.strokeBorder(.orange.opacity(0.45)) }
        case .working: shape.fill(.white.opacity(hovering ? 0.15 : 0.09))
        case .open, .done: shape.fill(.white.opacity(hovering ? 0.1 : 0.035))
        }
    }

    @ViewBuilder private var trailing: some View {
        if confirming {
            Text(agent.state == .working ? "Stop it mid-work?" : "End session?").font(.system(size: 11)).foregroundStyle(.white.opacity(0.75))
            TextButton(title: "Keep") { confirming = false }
            TextButton(title: "End", tint: .red, hint: "Ends the session. The chat stays in \(agent.kind.rawValue).") { model.agents.end(agent) }
        } else {
            if hovering {
                if agent.pid != nil {
                    IconButton(icon: "stop.fill", label: "End this session", size: 10, box: 26, tint: .red, hasHint: true) { confirming = true }
                } else if agent.state != .working {
                    IconButton(icon: "xmark", label: "Remove from this list", size: 10, box: 26, hasHint: true) { model.agents.hide(agent) }
                }
                if agent.canOpen, agent.state != .needsYou {
                    IconButton(icon: "arrow.up.right", label: agent.window == nil ? "Open in \(agent.kind.rawValue)" : "Go to its terminal", size: 11, box: 26) { open(agent) }
                }
            }
            if agent.state == .needsYou, agent.canOpen {
                Button { open(agent) } label: {
                    Text("Answer").font(.system(size: 11, weight: .semibold)).foregroundStyle(.black).padding(.horizontal, 11).frame(height: 24)
                        .background(.orange, in: .capsule)
                }
                .buttonStyle(IslandButtonStyle(radius: 12))
            } else if !hovering || agent.state == .working {
                if model.isShowing(.agents) {
                    TimelineView(.periodic(from: .now, by: agent.state == .working ? 1 : 30)) { c in time(c.date) }
                } else {
                    time(.now)
                }
            }
        }
    }

    private var line: String {
        switch agent.state {
        case .working: "Working"
        case .needsYou: agent.detail.isEmpty ? "Waiting for you" : agent.detail
        case .open: "Open in a terminal"
        case .done: agent.detail.isEmpty ? "Finished" : agent.detail
        }
    }

    private func time(_ now: Date) -> some View {
        Text(agent.state == .working ? Format.clock(now.timeIntervalSince(agent.since)) : Format.ago(agent.since))
            .font(.system(size: 11, weight: .medium, design: .rounded)).monospacedDigit()
            .foregroundStyle(agent.state == .working ? agent.state.tint : .white.opacity(0.5)).padding(.trailing, 4)
    }
}

/// Plan limits, as the app last recorded them.
struct UsageCard: View {
    let usage: AgentUsage
    /// Says how to get a newer reading, in place of the numbers.
    var tellsWhy = false
    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 2) {
                AgentIcon(kind: usage.kind, size: 22)
                // The apps save this only now and then, so always say how old it is.
                TimelineView(.periodic(from: .now, by: 30)) { _ in
                    Text(usage.asOf.timeIntervalSinceNow > -60 ? "now" : "\(Format.ago(usage.asOf)) ago").font(.system(size: 9)).foregroundStyle(.white.opacity(0.5)).fixedSize()
                }
            }
            .frame(minWidth: 36)
            if tellsWhy {
                Text("Nothing newer from Claude. Click its menu bar icon to update.")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.8)).lineLimit(2).minimumScaleFactor(0.9).frame(maxWidth: .infinity, alignment: .leading).transition(.opacity)
            } else { ForEach(usage.windows, id: \.name) { w in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 4) {
                        Text(w.name).foregroundStyle(.white.opacity(0.6))
                        Spacer(minLength: 0)
                        Text(w.used.map { "\(Int(($0 * 100).rounded()))%" } ?? "–").fontWeight(.semibold).monospacedDigit()
                    }
                    .font(.system(size: 10.5))
                    Capsule().fill(.white.opacity(0.14)).frame(height: 4)
                        .overlay(alignment: .leading) {
                            GeometryReader { g in Capsule().fill(tint(w.used ?? 0)).frame(width: g.size.width * min(1, w.used ?? 0)) }
                        }
                }
                .hint(hint(w))
            } }
        }
        .padding(.horizontal, 11).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.tile, in: .rect(cornerRadius: 14, style: .continuous))
    }
    private func tint(_ v: Double) -> Color { v >= 0.9 ? .red : v >= 0.7 ? .orange : .green }
    private func hint(_ w: AgentUsage.Window) -> String {
        if w.used == nil { return "\(usage.kind.rawValue) last recorded this \(Format.ago(usage.asOf)) ago." + (usage.kind == .claude ? " Click its icon in the menu bar to update it." : "") }
        let reset = w.resets.map { "resets " + $0.formatted(.relative(presentation: .named)) + ", " } ?? ""
        return "\(usage.kind.rawValue) limit: \(reset)recorded \(usage.asOf.timeIntervalSinceNow > -60 ? "just now" : Format.ago(usage.asOf) + " ago")"
    }
}

private struct UsageLoading: View {
    let kind: Agent.Kind
    var body: some View {
        HStack(spacing: 10) {
            AgentIcon(kind: kind, size: 22)
            ForEach(0..<2, id: \.self) { _ in VStack(alignment: .leading, spacing: 7) { Skeleton().frame(width: 60, height: 9); Skeleton(radius: 2).frame(height: 4) } }
        }
        .padding(.horizontal, 11).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.tile, in: .rect(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore).accessibilityLabel("Loading \(kind.rawValue) usage")
    }
}

/// The tool's own mark, so you see at a glance which one it is. They come with Island (Resources/agents) and belong to their owners.
extension Agent.Kind {
    /// The colour of its own logo, so the light around the island says who is working.
    var color: Color {
        func rgb(_ h: UInt32) -> Color { Color(.sRGB, red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255) }
        return switch self {
        case .claude: rgb(0xD97757)
        case .codex: rgb(0x7B7BFF)
        case .gemini: rgb(0x3BA0FF)
        case .cursor: rgb(0xD8D8DC)
        case .copilot: rgb(0xB48CFF)
        case .opencode: rgb(0xC9C2B8)
        case .qwen: rgb(0x615CED)
        case .amp: rgb(0xF34E3F)
        }
    }
}

struct AgentIcon: View {
    let kind: Agent.Kind
    let size: CGFloat
    var body: some View {
        if let image = Self.images[kind] { Image(nsImage: image).resizable().interpolation(.high).frame(width: size, height: size).accessibilityLabel(kind.rawValue) }
        else { Image(systemName: "sparkles").font(.system(size: size * 0.6, weight: .semibold)).frame(width: size, height: size).accessibilityLabel(kind.rawValue) }
    }

    static let images: [Agent.Kind: NSImage] = Agent.Kind.allCases.reduce(into: [:]) { all, kind in
        all[kind] = Bundle.main.url(forResource: "\(kind)", withExtension: "png").flatMap(NSImage.init(contentsOf:))
    }
}

struct AgentGlyph: View {
    let state: Agent.State
    var color = Color.down
    var size: CGFloat = 13
    var body: some View {
        switch state {
        case .working: Spinner(color: color).frame(width: size, height: size)
        case .needsYou: Image(systemName: "exclamationmark.bubble.fill").font(.system(size: size, weight: .semibold)).foregroundStyle(.orange)
        case .open: Image(systemName: "circle.fill").font(.system(size: size * 0.7, weight: .semibold)).foregroundStyle(.gray).frame(width: size, height: size)
        case .done: Image(systemName: "checkmark.circle.fill").font(.system(size: size, weight: .semibold)).foregroundStyle(.green)
        }
    }
}

// MARK: Beside the notch

/// Waiting sessions come first: those are the ones you can do something about.
struct AgentsCompact: View {
    let agents: AgentMonitor
    /// Off when the other side of the notch shows it.
    var showsState = true
    var body: some View {
        let waits = !agents.waiting.isEmpty
        let n = waits ? agents.waiting.count : agents.working.count
        HStack(spacing: 6) {
            // One icon per app that has something going on, three at most.
            HStack(spacing: 3) { ForEach(kinds(waits ? agents.waiting : agents.working), id: \.self) { AgentIcon(kind: $0, size: 16) } }
            if showsState, waits || !Settings.shared.edgeLight { AgentGlyph(state: waits ? .needsYou : .working) }
            if n > 1 { Text("\(n)").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(waits ? .orange : .white.opacity(0.8)) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(waits ? "\(n) agents waiting for you" : "\(n) agents working")
    }
    private func kinds(_ a: [Agent]) -> [Agent.Kind] { Array(Agent.Kind.allCases.filter { k in a.contains { $0.kind == k } }.prefix(3)) }
}

/// How long the longest-running turn has taken, or that someone is waiting.
struct AgentsTime: View {
    let agents: AgentMonitor
    var body: some View {
        HStack(spacing: 6) {
            // The light around the island says that they are working. Without it, this does.
            if !agents.waiting.isEmpty || !Settings.shared.edgeLight { AgentGlyph(state: agents.waiting.isEmpty ? .working : .needsYou) }
            time
        }
    }

    @ViewBuilder private var time: some View {
        if !agents.waiting.isEmpty {
            Text("Waiting").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.orange)
        } else if let start = agents.working.map(\.since).min() {
            TimelineView(.periodic(from: start, by: 60)) { c in
                let m = Int(max(0, c.date.timeIntervalSince(start)) / 60)
                Text(m >= 60 ? "\(m / 60)h \(m % 60)m" : m > 0 ? "\(m)m" : "now")
                    .font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(.white.opacity(0.8))
            }
        }
    }
}

/// A turning arc. Core Animation drives it in the window server, so it costs this app nothing per frame.
struct Spinner: NSViewRepresentable {
    var color: Color

    final class Arc: NSView {
        let track = CAShapeLayer(), arc = CAShapeLayer()
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            for l in [track, arc] { l.fillColor = nil; l.lineWidth = 2.2; l.lineCap = .round; layer?.addSublayer(l) }
            arc.strokeEnd = 0.3
        }
        override func viewDidHide() { super.viewDidHide(); update() }
        override func viewDidUnhide() { super.viewDidUnhide(); update() }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); update() }
        private func update() {
            guard !isHiddenOrHasHiddenAncestor, window != nil else { return arc.removeAnimation(forKey: "spin") }
            // Core Animation drops animations with the window, so ask the layer rather than remember.
            guard arc.animation(forKey: "spin") == nil else { return }
            let a = CABasicAnimation(keyPath: "transform.rotation.z")
            a.fromValue = 0; a.toValue = -2 * Double.pi
            a.duration = 1; a.repeatCount = .infinity; a.isRemovedOnCompletion = false
            // Every spinner is at the same angle at the same moment, so one that gets rebuilt does not jump.
            a.timeOffset = CACurrentMediaTime().truncatingRemainder(dividingBy: 1)
            a.calm()
            arc.add(a, forKey: "spin")
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layout() {
            super.layout()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            for l in [track, arc] { l.frame = bounds; l.path = CGPath(ellipseIn: bounds.insetBy(dx: 1.1, dy: 1.1), transform: nil) }
            CATransaction.commit()
        }
    }
    func makeNSView(context: Context) -> Arc { Arc() }
    func updateNSView(_ v: Arc, context: Context) {
        v.arc.strokeColor = NSColor(color).cgColor
        v.track.strokeColor = NSColor(color).withAlphaComponent(0.25).cgColor
    }
}
