// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

/// What can be on the Home page. Each fills the space it gets, half a column or a whole one, and can be expanded or collapsed there.
enum HomeWidget: Hashable, Identifiable, RawRepresentable {
    case media, mac, pet, network, timer, agents, usage, clock, clipboard, devices
    /// One that a person added (`AddOns`), by its folder's name. It keeps its place on Home while the add-on is off.
    case addOn(String)
    static let own: [HomeWidget] = [.media, .mac, .pet, .network, .timer, .agents, .usage, .clock, .clipboard, .devices]
    @MainActor static var all: [HomeWidget] { own + AddOns.shared.widgets.map { .addOn($0.id) } }
    /// As it is saved.
    var rawValue: String { if case .addOn(let id) = self { "addon." + id } else { "\(self)" } }
    init?(rawValue: String) {
        if rawValue.hasPrefix("addon.") { self = .addOn(String(rawValue.dropFirst(6))); return }
        guard let w = Self.own.first(where: { $0.rawValue == rawValue }) else { return nil }
        self = w
    }
    var id: String { rawValue }
    static let standard: [HomeWidget] = [.media, .network, .timer]

    /// In lists saved without sizes.
    var standardSize: Int { switch self { case .media, .mac, .pet: 2; default: 1 } }
    @MainActor var name: String {
        switch self {
        case .media: "Now Playing"
        case .mac: "Mac status"
        case .pet: Settings.shared.pet?.name ?? "Pet"
        case .network: "Network"
        case .timer: "Timer"
        case .agents: "Agents"
        case .usage: "AI usage"
        case .clock: "Clock"
        case .clipboard: "Last copied"
        case .devices: "Devices and storage"
        case .addOn(let id): AddOns.shared.find(id)?.name ?? id
        }
    }
    @MainActor var icon: String {
        switch self {
        case .media: "music.note"
        case .mac: "gauge.with.dots.needle.50percent"
        case .pet: Settings.shared.pet == .putchy ? "dog.fill" : "cat.fill"
        case .network: "arrow.up.arrow.down"
        case .timer: "timer"
        case .agents: "sparkles"
        case .usage: "chart.bar.fill"
        case .clock: "clock.fill"
        case .clipboard: "doc.on.clipboard.fill"
        case .devices: "externaldrive.connected.to.line.below.fill"
        case .addOn(let id): AddOns.shared.find(id)?.icon ?? "puzzlepiece.extension.fill"
        }
    }
}

/// The widgets on Home. While editing, they stay as they are, can be dragged around and removed, and the others wait below,
/// each in its own container.
struct HomeBoard: View {
    let model: IslandModel
    let isEditing: Bool
    let isLive: Bool
    /// In Settings, Home is a black box of its own and the other widgets are on the window below it.
    var isInWindow = false

    static let width: CGFloat = IslandModel.openWidth - 28, height: CGFloat = 136, gap: CGFloat = 10
    static let galleryHeight: CGFloat = 130
    static let windowPadding: CGFloat = 16
    private static let move = Animation.spring(response: 0.34, dampingFraction: 0.8)

    /// The widget under the pointer. Its place follows the pointer; `draft` is how Home looks if you let go now.
    private struct Drag: Equatable { let widget: HomeWidget; var at: CGPoint; var grab: CGSize }
    @State private var drag: Drag?
    @State private var draft: HomeLayout?

    var body: some View {
        let layout = draft ?? model.settings.home
        VStack(alignment: .leading, spacing: isInWindow ? 26 : Self.gap) {
            board(layout).frame(width: Self.width, height: Self.height)
                .foregroundStyle(.white).environment(\.colorScheme, .dark)
                .padding(inset).background { if isInWindow { RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.black) } }
                .zIndex(1)
            if isEditing {
                gallery.frame(width: Self.width + 2 * inset, alignment: .leading).frame(height: isInWindow ? nil : Self.galleryHeight, alignment: .top).transition(.opacity)
            }
        }
        .coordinateSpace(.named("home"))
        .animation(Self.move, value: isEditing)
        .animation(Self.move, value: model.settings.home)
        .onChange(of: isEditing) { drag = nil; draft = nil }
    }

    private var inset: CGFloat { isInWindow ? Self.windowPadding : 0 }

    private func board(_ layout: HomeLayout) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            if isEditing {
                ForEach(0..<4, id: \.self) { i in
                    let p = HomeLayout.Place(column: i / 2, row: i % 2), isFree = i % 2 >= layout.columns[i / 2].reduce(0) { $0 + layout.size(of: $1) }
                    let r = spot(p)
                    RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(isFree ? 0.22 : 0), style: .init(lineWidth: 1, dash: [4, 4]))
                        .frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY)
                }
                if let w = drag?.widget, let r = frame(w, in: layout) {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.1)).frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY)
                }
            } else if layout.all.isEmpty {
                EmptyState(icon: "square.grid.2x2", title: "Nothing here yet", detail: "Use the grid button at the top right to add widgets.")
            }
            ForEach((HomeWidget.own + layout.all.filter { !HomeWidget.own.contains($0) } + [drag?.widget].compactMap { $0 }.filter { !HomeWidget.own.contains($0) && !layout.contains($0) }).filter { layout.contains($0) || drag?.widget == $0 }) { tile($0, layout) }
        }
    }

    private func tile(_ w: HomeWidget, _ layout: HomeLayout) -> some View {
        let held = drag?.widget == w ? drag : nil
        let home = model.settings.home
        let own = Self.size(layout.contains(w) ? layout.size(of: w) : home.contains(w) ? home.size(of: w) : max(1, home.free)), r = frame(w, in: layout) ?? CGRect(origin: .zero, size: own)
        // A small widget that fills a whole column shows what the large one does.
        return WidgetView(widget: w, model: model, isLarge: (held == nil ? r.height : own.height) == Self.height, isLive: isLive, isPreview: isEditing)
            .frame(width: held == nil ? r.width : own.width, height: held == nil ? r.height : own.height)
            .background(.black, in: .rect(cornerRadius: 16, style: .continuous))
            .allowsHitTesting(!isEditing)
            .overlay { if isEditing { Color.clear.contentShape(.rect).gesture(dragging(w, r)).accessibilityLabel(w.name).accessibilityAction(named: "Remove") { remove(w) } } }
            .overlay(alignment: .topTrailing) { if isEditing, held == nil { corner("xmark", "Remove \(w.name)") { $0.remove(w) }.offset(x: 9, y: -9) } }
            .overlay(alignment: .bottomLeading) {
                if isEditing, held == nil {
                    let isLarge = layout.size(of: w) == 2
                    corner(isLarge ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", isLarge ? "Collapse \(w.name)" : "Expand \(w.name)") { isLarge ? $0.collapse(w) : $0.expand(w) }
                        .offset(x: -9, y: 9)
                }
            }
            .scaleEffect(held == nil ? 1 : 1.04).shadow(color: .black.opacity(held == nil ? 0 : 0.6), radius: 14, y: 6)
            .position(x: held.map { $0.at.x - $0.grab.width } ?? r.midX, y: held.map { $0.at.y - $0.grab.height } ?? r.midY)
            .zIndex(held == nil ? 0 : 1)
            .transition(.scale(scale: 0.85).combined(with: .opacity))
    }

    /// A round button on the corner of a widget.
    private func corner(_ icon: String, _ label: String, _ change: @escaping (inout HomeLayout) -> Void) -> some View {
        Button { withAnimation(Self.move) { change(&model.settings.home) } } label: {
            Image(systemName: icon).font(.system(size: 9, weight: .heavy)).foregroundStyle(.white).contentTransition(.symbolEffect(.replace))
                .frame(width: 20, height: 20).background(Color(white: 0.32), in: .circle).overlay { Circle().strokeBorder(.black, lineWidth: 2).padding(-2) }
                .padding(6).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityLabel(label).transition(.scale.combined(with: .opacity))
    }
    private func remove(_ w: HomeWidget) { withAnimation(Self.move) { model.settings.home.remove(w) } }

    // MARK: Places

    private static func size(_ n: Int) -> CGSize { CGSize(width: (width - gap) / 2, height: n == 2 ? height : (height - gap) / 2) }
    private func spot(_ p: HomeLayout.Place) -> CGRect {
        let s = CGSize(width: (Self.width - Self.gap) / 2, height: (Self.height - Self.gap) / 2)
        return CGRect(x: CGFloat(p.column) * (s.width + Self.gap), y: CGFloat(p.row) * (s.height + Self.gap), width: s.width, height: s.height)
    }
    private func frame(_ w: HomeWidget, in l: HomeLayout) -> CGRect? {
        guard let c = l.columns.firstIndex(where: { $0.contains(w) }), let row = l.columns[c].firstIndex(of: w) else { return nil }
        var r = spot(.init(column: c, row: row))
        if l.size(of: w) == 2 { r.size.height = Self.height }
        // Nothing stays empty once you are done: a lonely widget takes the space beside it.
        if !isEditing {
            if l.columns[1 - c].isEmpty { r.origin.x = 0; r.size.width = Self.width }
            if l.columns[c].count == 1 { r.size.height = Self.height }
        }
        return r
    }

    // MARK: Dragging

    private func dragging(_ w: HomeWidget, _ r: CGRect?) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("home"))
            .onChanged { g in
                // From the corner of the board.
                let at = CGPoint(x: g.location.x - inset, y: g.location.y - inset)
                if drag == nil {
                    withAnimation(Self.move) { drag = Drag(widget: w, at: at, grab: r.map { CGSize(width: g.startLocation.x - inset - $0.midX, height: g.startLocation.y - inset - $0.midY) } ?? .zero) }
                    HintModel.shared.clear()
                } else { drag?.at = at }
                let base = model.settings.home
                let isOver = at.y < Self.height + 14 && at.y > -40
                let next = isOver ? base.placing(w, at: .init(column: at.x < Self.width / 2 ? 0 : 1, row: at.y < Self.height / 2 ? 0 : 1)) : base.removing(w)
                guard next != draft ?? base || draft == nil else { return }
                if next != draft, draft != nil { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
                withAnimation(Self.move) { draft = next }
            }
            .onEnded { _ in
                withAnimation(Self.move) {
                    if let draft { model.settings.home = draft }
                    drag = nil; draft = nil
                }
            }
    }

    // MARK: Gallery

    private static let scale: CGFloat = 0.48, windowScale: CGFloat = 0.44, gridHeight: CGFloat = 220
    private var gallery: some View {
        VStack(alignment: .leading, spacing: isInWindow ? 10 : 7) {
            if isInWindow {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add a widget").font(.headline)
                    Text(model.settings.home.free > 0 ? "Drag one up to your Home, or click to add it. It fills the free space, and you can expand or collapse it there." : "Home is full. Collapse or remove a widget to make room, or drop one on a widget to replace it.").font(.callout).foregroundStyle(.secondary)
                }
                .padding(.leading, 4)
            } else {
                Text(model.settings.home.free > 0 ? "Drag a widget to Home, or click to add it" : "Home is full. Collapse or remove a widget to make room.").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).padding(.leading, 4)
            }
            if isInWindow {
                // A grid that scrolls past two rows, so the window never grows.
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(Self.size(2).width * Self.windowScale + 16), spacing: 10), count: 4), alignment: .leading, spacing: 10) { options }
                }
                .frame(maxHeight: Self.gridHeight)
            } else {
                ScrollView(.horizontal) { HStack(spacing: 10) { options } }
                    .scrollIndicators(.never).scrollClipDisabled()
            }
        }
    }

    private var options: some View {
        ForEach(HomeWidget.all.filter { !model.settings.home.contains($0) }) { option($0) }
    }

    /// One widget you can add, alone in its container. All containers are the same size, whatever is in them.
    private func option(_ w: HomeWidget) -> some View {
        // Shows the design it would get. All of them, when Home is full.
        let free = model.settings.home.free, fits = free > 0, isLarge = free != 1, s = Self.size(isLarge ? 2 : 1), k = isInWindow ? Self.windowScale : Self.scale
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(spacing: 6) {
            WidgetView(widget: w, model: model, isLarge: isLarge, isLive: isLive, isPreview: true)
                .foregroundStyle(.white).environment(\.colorScheme, .dark)
                .frame(width: s.width, height: s.height).background(.black, in: .rect(cornerRadius: 16, style: .continuous)).allowsHitTesting(false)
                .scaleEffect(k).frame(width: s.width * k, height: s.height * k)
                .frame(height: Self.height * k)
            HStack(spacing: 4) {
                Text(w.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
                Button { if fits { withAnimation(Self.move) { model.settings.home.add(w) } } } label: {
                    Image(systemName: "plus.circle.fill").font(.system(size: 14)).symbolRenderingMode(.hierarchical).opacity(fits ? 1 : 0.25).contentShape(.rect)
                }
                .buttonStyle(.plain).disabled(!fits).accessibilityHidden(true)
            }
            .padding(.horizontal, 2)
        }
        .padding(8)
        .background { if isInWindow { shape.fill(.quinary) } else { shape.fill(.white.opacity(0.13)) } }
        .overlay { shape.strokeBorder(.primary.opacity(0.12)) }
        .opacity(drag?.widget == w ? 0.35 : 1)
        .contentShape(shape)
        .onTapGesture { if fits { withAnimation(Self.move) { model.settings.home.add(w) } } }
        .gesture(dragging(w, nil))
        .accessibilityElement(children: .contain).accessibilityLabel("Add \(w.name)").accessibilityAddTraits(.isButton)
        .accessibilityAction { if fits { model.settings.home.add(w) } }
        .transition(.scale(scale: 0.85).combined(with: .opacity))
    }
}

struct HomePage: View {
    let model: IslandModel
    static let galleryHeight: CGFloat = HomeBoard.galleryHeight + HomeBoard.gap
    var body: some View {
        HomeBoard(model: model, isEditing: model.isEditingHome, isLive: model.isShowing(.home)).frame(maxHeight: .infinity, alignment: .top)
    }
}
