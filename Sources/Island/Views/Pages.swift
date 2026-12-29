// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

struct PageHeader<Trailing: View>: View {
    let title: String
    var detail = ""
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 13, weight: .semibold))
            Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            Spacer()
            trailing
        }
        .padding(.leading, 6).frame(height: 24)
    }
}

struct TextButton: View {
    let title: String
    var tint: Color = .white
    var hint = ""
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(tint).padding(.horizontal, 10).frame(height: 24)
        }
        .buttonStyle(IslandButtonStyle(radius: 12, fill: 0.1)).hint(hint)
    }
}

/// A row that highlights under the pointer and reveals its actions there.
struct HoverRow<Content: View>: View {
    @ViewBuilder let content: (Bool) -> Content
    @State private var hovering = false
    var body: some View {
        content(hovering)
            .padding(.horizontal, 8).frame(height: 38)
            .background(.white.opacity(hovering ? 0.1 : 0), in: .rect(cornerRadius: 11, style: .continuous))
            .contentShape(.rect).onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.1), value: hovering)
    }
}

// MARK: Clipboard

struct ClipboardPage: View {
    let model: IslandModel
    let controller: IslandController

    var body: some View {
        let store = model.clipboard
        VStack(spacing: 6) {
            PageHeader(title: "Clipboard", detail: model.isPinned && !store.items.isEmpty ? "⌃⌥1 to 9 copies" : "") {
                if store.items.contains(where: { !$0.isPinned }) { TextButton(title: "Clear", hint: "Remove everything that is not pinned") { store.clear() } }
            }
            if !Settings.shared.clipboardEnabled {
                TurnOnPage(permission: .clipboard)
            } else if store.items.isEmpty {
                EmptyState(icon: "doc.on.clipboard", title: "Nothing copied yet", detail: "Copy text, links, images or files and they appear here.\nHistory stays in memory and clears when Island quits.")
            } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(store.items.enumerated()), id: \.element.id) { i, item in
                                row(item, number: model.isPinned && i < 9 ? i + 1 : nil)
                                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                            }
                        }
                        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: store.items.map(\.id))
                    }
                    .scrollIndicators(.never)
                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
            }
        }
    }

    private func row(_ item: ClipItem, number: Int?) -> some View {
        HoverRow { hovering in
            HStack(spacing: 10) {
                Button { controller.copyClip(item) } label: {
                    HStack(spacing: 10) {
                        if let number { Text("\(number)").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.45)).frame(width: 10) }
                        glyph(item).frame(width: 26, height: 26)
                        Text(item.title).font(.system(size: 12, weight: .medium)).lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: 0)
                    }
                    .frame(maxHeight: .infinity).contentShape(.rect)
                }
                .buttonStyle(.plain)
                if hovering {
                    IconButton(icon: item.isPinned ? "pin.slash.fill" : "pin.fill", label: item.isPinned ? "Unpin" : "Pin", size: 11, box: 24) { model.clipboard.togglePin(item) }
                    IconButton(icon: "xmark", label: "Remove", size: 11, box: 24) { model.clipboard.remove(item) }
                } else {
                    if item.isPinned { Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(.yellow) }
                    if let icon = item.sourceIcon { Image(nsImage: icon).resizable().frame(width: 16, height: 16).accessibilityLabel(item.sourceName ?? "") }
                    Text(Format.ago(item.date)).font(.system(size: 10)).monospacedDigit().foregroundStyle(.white.opacity(0.5)).frame(width: 26, alignment: .trailing)
                }
            }
        }
    }

    @ViewBuilder private func glyph(_ item: ClipItem) -> some View {
        switch item.content {
        case .text: symbol("text.alignleft")
        case .link: symbol("link")
        case .color(_, let c): RoundedRectangle(cornerRadius: 7, style: .continuous).fill(c).stroke(.white.opacity(0.2))
        case .image(_, _, let thumb, _): Image(nsImage: thumb).resizable().scaledToFill().frame(width: 26, height: 26).clipShape(.rect(cornerRadius: 7, style: .continuous))
        case .files(let f): Image(nsImage: NSWorkspace.shared.icon(forFile: f[0].path)).resizable()
        }
    }
    private func symbol(_ s: String) -> some View {
        Image(systemName: s).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
            .frame(width: 26, height: 26).background(.white.opacity(0.1), in: .rect(cornerRadius: 7, style: .continuous))
    }
}

// MARK: Shelf

struct ShelfPage: View {
    let model: IslandModel
    var body: some View {
        let shelf = model.shelf
        VStack(spacing: 8) {
            PageHeader(title: "Shelf", detail: shelf.items.isEmpty ? "" : "Drag files out to drop them anywhere") {
                if !shelf.items.isEmpty {
                    TextButton(title: "AirDrop", hint: "Send these files with AirDrop") { shelf.airDrop() }
                    TextButton(title: "Clear", hint: "Empty the shelf. The files stay where they are.") { withAnimation(.smooth(duration: 0.25)) { shelf.clear() } }
                }
            }
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(model.isDropTarget ? Color.down.opacity(0.16) : .white.opacity(0.05))
                    .strokeBorder(model.isDropTarget ? Color.down : .white.opacity(0.16), style: .init(lineWidth: 1.25, dash: shelf.items.isEmpty ? [5, 4] : []))
                if shelf.items.isEmpty {
                    EmptyState(icon: "tray.and.arrow.down", title: "Drop files here", detail: model.settings.shelfOnDrag ? "Drag a file to the notch and the shelf opens." : "Open this page, then drag a file here.")
                } else {
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 6) { ForEach(shelf.items) { ShelfTile(item: $0, shelf: shelf).transition(.scale(scale: 0.8).combined(with: .opacity)) } }
                            .padding(.horizontal, 8)
                    }
                    .scrollIndicators(.never)
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: model.isDropTarget)
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: shelf.items)
        .onChange(of: model.isShowing(.shelf)) { _, on in if on { shelf.prune() } }
    }
}

private struct ShelfTile: View {
    let item: ShelfStore.Item
    let shelf: ShelfStore
    @State private var hovering = false
    var body: some View {
        VStack(spacing: 3) {
            Image(nsImage: item.icon).resizable().frame(width: 46, height: 46)
            Text(item.url.lastPathComponent).font(.system(size: 10, weight: .medium)).lineLimit(1).truncationMode(.middle).frame(width: 74)
        }
        .padding(6)
        .background(.white.opacity(hovering ? 0.12 : 0), in: .rect(cornerRadius: 11, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if hovering { IconButton(icon: "xmark.circle.fill", label: "Remove from shelf", size: 13, box: 22) { withAnimation(.smooth(duration: 0.2)) { shelf.remove(item) } } }
        }
        .contentShape(.rect).onHover { hovering = $0 }.animation(.easeOut(duration: 0.1), value: hovering)
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(item.url) }
    }
}

// MARK: Network

struct NetworkPage: View {
    let model: IslandModel
    @State private var copiedIP = false

    var body: some View {
        let net = model.network
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    big("Download", model.speed.down, .down)
                    Spacer()
                    big("Upload", model.speed.up, .up)
                }
                .padding(.horizontal, 14).padding(.top, 12)
                HStack(spacing: 10) {
                    Text("This Mac is using").foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    using("arrow.down", \.down, .down)
                    using("arrow.up", \.up, .up)
                }
                .font(.system(size: 11, weight: .medium)).padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 4)
                SpeedGraph(network: net, isRunning: model.isShowing(.network))
                HStack(spacing: 6) {
                    Image(systemName: net.isOnline ? "wifi" : "wifi.slash").foregroundStyle(net.isOnline ? .green : .red)
                    Text(net.isOnline ? net.interfaceName : "Offline").fontWeight(.semibold).loading(!net.isReady || Loading.isHeld)
                    Spacer()
                    if let ip = net.localIP {
                        Button {
                            model.clipboard.copyText(ip)
                            copiedIP = true
                            Task { try? await Task.sleep(for: .seconds(1.2)); copiedIP = false }
                        } label: {
                            HStack(spacing: 4) {
                                Text(ip).monospacedDigit()
                                Image(systemName: copiedIP ? "checkmark" : "doc.on.doc").contentTransition(.symbolEffect(.replace))
                            }
                            .foregroundStyle(copiedIP ? .green : .white.opacity(0.7)).padding(.horizontal, 7).frame(height: 22)
                        }
                        .buttonStyle(IslandButtonStyle(radius: 8)).accessibilityLabel("Copy this Mac's address, \(ip)")
                    }
                }
                .font(.system(size: 11)).padding(.leading, 14).padding(.trailing, 7).frame(height: 32)
                .background(.white.opacity(0.05))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.tile).clipShape(.rect(cornerRadius: 16, style: .continuous))

            VStack(spacing: 10) {
                usage(net).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).card()
                SpeedTestCard(speed: model.speed, isShowing: model.isShowing(.network))
            }
            .frame(width: 236)
        }
        .onChange(of: model.isShowing(.network)) { _, on in net.watchApps(on); model.speed.watch("page", on) }
    }

    private func big(_ name: String, _ v: Double?, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) { Circle().fill(c).frame(width: 6, height: 6); Text(name).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.6)) }
            MeasuredSpeed(mbps: v, isWaiting: model.speed.isWaiting, size: 22, unitSize: 12)
        }
    }

    private func using(_ icon: String, _ v: KeyPath<NetworkMonitor, Double>, _ c: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9, weight: .heavy)).foregroundStyle(c)
            LiveSpeed(network: model.network, value: v, isLive: model.isShowing(.network), size: 12, unitSize: 9)
        }
    }

    @ViewBuilder private func usage(_ net: NetworkMonitor) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Using the network").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.6))
            if let apps = net.apps, !Loading.isHeld {
                if apps.isEmpty { Text("Nothing right now").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)) }
                ForEach(apps) { a in
                    HStack {
                        Text(a.id).font(.system(size: 12, weight: .medium)).lineLimit(1)
                        Spacer()
                        SpeedText(bytes: a.down + a.up, size: 11)
                    }
                    .transition(.opacity)
                }
            } else {
                ForEach(0..<4, id: \.self) { i in HStack { Skeleton().frame(width: [92, 70, 104, 60][i], height: 9); Spacer(); Skeleton().frame(width: 38, height: 9) }.frame(height: 16) }
            }
        }
        .animation(.smooth(duration: 0.3), value: net.apps?.map(\.id))
    }
}

/// When the speed was last checked, and a button for a thorough test.
struct SpeedTestCard: View {
    let speed: InternetSpeed
    let isShowing: Bool
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Ping").font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
                Text(speed.ping.map { "\(Int($0.rounded())) ms" } ?? "–").font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit()
                    .frame(minWidth: 34, alignment: .leading).loading(speed.isWaiting || speed.stage == .ping || Loading.isHeld)
            }
            .frame(width: 66, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text("Checked").font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
                TimelineView(.periodic(from: .now, by: isShowing ? 5 : 3600)) { c in
                    Text(status(c.date)).font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(speed.hasFailed ? .orange : .white).lineLimit(1)
                }
                .frame(minWidth: 50, alignment: .leading).loading(speed.isWaiting || Loading.isHeld)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { speed.test() } label: {
                Group {
                    if speed.isRunning { Spinner(color: .white).frame(width: 13, height: 13) } else { Text("Test").font(.system(size: 11, weight: .semibold)) }
                }
                .frame(width: 46, height: 30)
            }
            .buttonStyle(IslandButtonStyle(radius: 15, fill: 0.12)).disabled(speed.isRunning).hint("A longer, more exact test. Uses up to about 80 MB.")
        }
        .padding(.leading, 12).padding(.trailing, 9).frame(height: 54)
        .background(Color.tile, in: .rect(cornerRadius: 16, style: .continuous))
    }
    private func status(_ now: Date) -> String {
        if speed.stage == .down { return "Download…" }
        if speed.stage == .up { return "Upload…" }
        guard let at = speed.checkedAt else { return speed.hasFailed ? "No answer" : "Not yet" }
        if speed.hasFailed { return "No answer" }
        let s = now.timeIntervalSince(at)
        return s < 10 ? "Just now" : s < 60 ? "\(Int(s / 5) * 5) s ago" : "\(Int(s / 60)) min ago"
    }
}

// MARK: Dev servers

struct ServersPage: View {
    let model: IslandModel
    @State private var confirming: String?

    var body: some View {
        VStack(spacing: 6) {
            PageHeader(title: "Dev servers", detail: "Listening on this Mac") {}
            if !model.settings.listsServers {
                EmptyState(icon: "server.rack", title: "Dev servers are off", detail: "Turn them on in Settings, under Privacy.")
            } else if let list = model.servers.servers, !Loading.isHeld {
                if list.isEmpty {
                    EmptyState(icon: "server.rack", title: "No servers running", detail: "Start one and it shows up here within a few seconds.")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) { ForEach(list) { row($0).transition(.opacity) } }
                            .animation(.spring(response: 0.32, dampingFraction: 0.86), value: list)
                    }
                    .scrollIndicators(.never).clipShape(.rect(cornerRadius: 14, style: .continuous))
                }
            } else {
                SkeletonRows(count: 4)
            }
        }
        .onChange(of: model.isShowing(.servers) && model.settings.listsServers) { _, on in
            model.servers.watch(on)
            if !on { confirming = nil }
        }
    }

    private func row(_ s: ServerMonitor.Server) -> some View {
        HoverRow { hovering in
            HStack(spacing: 10) {
                Circle().fill(.green).frame(width: 7, height: 7).padding(.leading, 4)
                Text(s.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Text(s.process).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                Spacer(minLength: 4)
                if confirming == s.id {
                    Text("Stop this server?").font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
                    TextButton(title: "Cancel", hint: "Leave it running") { confirming = nil }
                    TextButton(title: "Stop", tint: .red, hint: "Stops this server") { model.servers.stop(s); confirming = nil }
                } else {
                    if hovering {
                        if s.isPublic, let ip = s.host == "localhost" ? model.network.localIP : s.host {
                            IconButton(icon: "iphone", label: "Copy address for other devices: http://\(ip):\(s.port)", size: 11, box: 24, hasHint: true) { model.clipboard.copyText("http://\(ip):\(s.port)") }
                        }
                        IconButton(icon: "doc.on.doc", label: "Copy URL", size: 11, box: 24) { model.clipboard.copyText(s.url.absoluteString) }
                        IconButton(icon: "arrow.up.right", label: "Open in browser", size: 11, box: 24) { NSWorkspace.shared.open(s.url) }
                        if s.canStop { IconButton(icon: "stop.fill", label: "Stop server", size: 10, box: 24, tint: .red) { confirming = s.id } }
                    }
                    Text(":" + String(s.port)).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(Color.down)
                }
            }
        }
    }
}
