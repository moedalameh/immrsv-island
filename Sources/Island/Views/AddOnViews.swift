// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI
import WebKit

extension Color {
    /// The colours an add-on can name, or its own as #RRGGBB.
    static func addOn(_ name: String?) -> Color? {
        switch name {
        case "blue": .down
        case "purple": .up
        case "green": .green
        case "orange": .orange
        case "red": .red
        case "pink": .pink
        case "yellow": .yellow
        case "teal": .teal
        case "gray", "grey": .gray
        case "white": .white
        case let n? where n.hasPrefix("#") && n.count == 7: UInt32(n.dropFirst(), radix: 16).map { Color(red: Double($0 >> 16) / 255, green: Double($0 >> 8 & 255) / 255, blue: Double($0 & 255) / 255) }
        default: nil
        }
    }
}

// MARK: On the island

/// The tab of an add-on: what its program printed, or its own web page.
struct AddOnPage: View {
    let model: IslandModel
    let id: String
    var body: some View {
        if let a = AddOns.shared.find(id) {
            Group {
                if let page = a.tab?.page.flatMap(a.file) { AddOnWeb(addOn: a, page: page, isShowing: model.isShowing(.addOn(id))) }
                else if let c = AddOns.shared.shown[id], !c.tab.isEmpty { ScrollView { AddOnBlocks(addOn: a, blocks: c.tab).padding(.vertical, 1) }.scrollIndicators(.never) }
                else if let why = AddOns.shared.failures[id] { EmptyState(icon: "exclamationmark.triangle", title: "\(a.name) does not work", detail: why) }
                else { EmptyState(icon: a.icon, title: a.name, detail: "Nothing here yet.") }
            }
            .onChange(of: model.isShowing(.addOn(id)), initial: true) { _, on in if on { AddOns.shared.opened(id) } }
        }
    }
}

struct AddOnTile: View {
    let id: String
    let isLarge: Bool
    var body: some View {
        Group {
            if let a = AddOns.shared.find(id) {
                if let c = AddOns.shared.shown[id], !c.widget.isEmpty { AddOnBlocks(addOn: a, blocks: Array(c.widget.prefix(isLarge ? 8 : 2)), spacing: 5, isTile: true) }
                else { quiet(AddOns.shared.failures[id] == nil ? a.name : "\(a.name) does not work", a.icon) }
            } else {
                Button { SettingsWindow.showAddOns() } label: { quiet("The add-on “\(id)” is off", "puzzlepiece.extension").contentShape(.rect) }.buttonStyle(.plain)
            }
        }
        // It keeps its size on Home, however much the program prints.
        .padding(.horizontal, 12).padding(.vertical, 5).frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity).background(Color.widget).clipShape(.rect(cornerRadius: 16, style: .continuous))
    }
    private func quiet(_ t: String, _ icon: String) -> some View {
        Label(t, systemImage: icon).font(.system(size: 12, weight: .medium)).lineLimit(1).foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Beside the notch.
struct AddOnNote: View {
    let note: AddOnContent.Note
    var body: some View {
        HStack(spacing: 5) {
            if let i = note.icon { Image(systemName: i).font(.system(size: 11, weight: .semibold)) }
            if !note.text.isEmpty { Text(note.text).font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit() }
        }
        .foregroundStyle(Color.addOn(note.tint) ?? .white).lineLimit(1)
    }
}

struct AddOnBlocks: View {
    let addOn: AddOn
    let blocks: [AddOnContent.Block]
    var spacing: CGFloat = 7
    var isTile = false
    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { ForEach(blocks.indices, id: \.self) { block(blocks[$0]) } }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func press(_ b: AddOnContent.Block, _ more: String...) {
        if let l = b.link { NSWorkspace.shared.open(l) }
        if let a = b.action { more.isEmpty ? AddOns.shared.press(addOn, a) : AddOns.shared.press(addOn, a, more[0]) }
    }
    private func isActive(_ b: AddOnContent.Block) -> Bool { b.action != nil || b.link != nil }
    private func tint(_ b: AddOnContent.Block) -> Color { .addOn(b.tint) ?? .down }

    @ViewBuilder private func block(_ b: AddOnContent.Block) -> some View {
        switch b.kind {
        case .title: Text(b.text).font(.system(size: isTile ? 13 : 15, weight: .semibold)).foregroundStyle(Color.addOn(b.tint) ?? .white).lineLimit(2)
        case .text: Text(b.text).font(.system(size: 12)).foregroundStyle(Color.addOn(b.tint) ?? .white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
        case .row:
            if isActive(b) { Button { press(b) } label: { row(b) }.buttonStyle(IslandButtonStyle(radius: 10)) } else { row(b) }
        case .button:
            Button { press(b) } label: {
                HStack(spacing: 6) {
                    if let i = b.icon { Image(systemName: i) }
                    if !b.text.isEmpty { Text(b.text).lineLimit(1) }
                }
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.addOn(b.tint) ?? .white).frame(maxWidth: .infinity).frame(height: isTile ? 22 : 28)
            }
            .buttonStyle(IslandButtonStyle(radius: 9, fill: 0.09)).disabled(!isActive(b)).accessibilityLabel(b.text.isEmpty ? b.action ?? "" : b.text)
        case .toggle:
            Button { press(b, b.isOn ? "off" : "on") } label: {
                HStack(spacing: 9) {
                    words(b); Spacer(minLength: 8)
                    Capsule().fill(b.isOn ? Color.addOn(b.tint) ?? .green : .white.opacity(0.18)).frame(width: 30, height: 18)
                        .overlay(alignment: b.isOn ? .trailing : .leading) { Circle().fill(.white).padding(2) }.animation(.snappy(duration: 0.2), value: b.isOn)
                }
                .padding(.horizontal, 10).padding(.vertical, 7)
            }
            .buttonStyle(IslandButtonStyle(radius: 10, fill: 0.045)).accessibilityLabel(b.text).accessibilityValue(b.isOn ? "On" : "Off")
        case .bar:
            VStack(alignment: .leading, spacing: 5) {
                if !b.text.isEmpty || !b.value.isEmpty {
                    HStack { Text(b.text).fontWeight(.semibold); Spacer(minLength: 8); Text(b.value).monospacedDigit().foregroundStyle(.white.opacity(0.6)) }.font(.system(size: 12)).lineLimit(1)
                }
                Meter(value: b.level, tint: tint(b)).frame(height: 5)
            }
            .accessibilityElement(children: .combine).accessibilityValue("\(Int(b.level * 100))%")
        case .chart: AddOnChart(values: b.values, tint: tint(b)).frame(height: isTile ? 26 : 54)
        case .image:
            if let f = b.image.flatMap(addOn.file), let i = NSImage(contentsOf: f) {
                Image(nsImage: i).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: isTile ? 60 : 200).clipShape(.rect(cornerRadius: 10, style: .continuous)).accessibilityLabel(b.text)
            }
        case .columns:
            HStack(alignment: .top, spacing: 8) { ForEach(b.columns.indices, id: \.self) { AnyView(AddOnBlocks(addOn: addOn, blocks: b.columns[$0], spacing: spacing, isTile: isTile)) } }
        case .space: Color.clear.frame(height: 6)
        }
    }
    private func row(_ b: AddOnContent.Block) -> some View {
        HStack(spacing: 9) {
            words(b); Spacer(minLength: 8)
            if !b.value.isEmpty { Text(b.value).font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(Color.addOn(b.tint) ?? .white.opacity(0.75)) }
        }
        .lineLimit(1).padding(.horizontal, isTile ? 0 : 10).padding(.vertical, isTile ? 1 : 7)
        .background(Color.white.opacity(isTile ? 0 : 0.045), in: .rect(cornerRadius: 10, style: .continuous)).accessibilityElement(children: .combine)
    }
    @ViewBuilder private func words(_ b: AddOnContent.Block) -> some View {
        if let i = b.icon { Image(systemName: i).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint(b)).frame(width: 18) }
        VStack(alignment: .leading, spacing: 1) {
            Text(b.text).font(.system(size: 12, weight: .semibold))
            if !b.detail.isEmpty { Text(b.detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)) }
        }
        .lineLimit(1)
    }
}

private struct AddOnChart: View {
    let values: [Double]
    let tint: Color
    var body: some View {
        GeometryReader { g in
            let top = max(values.max() ?? 0, 0.0001), n = CGFloat(max(1, values.count)), gap: CGFloat = n > 40 ? 1 : 3, w = max(1, (g.size.width - gap * (n - 1)) / n)
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(values.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: min(3, w / 2), style: .continuous).fill(tint.opacity(i == values.count - 1 ? 1 : 0.45)).frame(width: w, height: max(2, g.size.height * max(0, values[i]) / top))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}

/// A page of the add-on's own. It is only there while its tab shows, and for a while after: a web page takes 50 MB or more.
private struct AddOnWeb: NSViewRepresentable {
    let addOn: AddOn
    let page: URL
    let isShowing: Bool

    func makeNSView(context: Context) -> Box { Box(addOn: addOn, page: page) }
    func updateNSView(_ v: Box, context: Context) { v.show(isShowing) }

    @MainActor final class Box: NSView, WKNavigationDelegate, WKScriptMessageHandlerWithReply {
        private let addOn: AddOn, page: URL
        private var web: WKWebView?
        private var leaving: Task<Void, Never>?
        init(addOn: AddOn, page: URL) { self.addOn = addOn; self.page = page; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError() }

        func show(_ on: Bool) {
            leaving?.cancel()
            if on { if web == nil { load() }; return }
            guard web != nil else { return }
            leaving = Task { [weak self] in
                try? await Task.sleep(for: .seconds(90))
                if !Task.isCancelled { self?.web?.removeFromSuperview(); self?.web = nil }
            }
        }
        private func load() {
            let c = WKWebViewConfiguration()
            // `await island.run("anything")` runs the add-on's program with "press" and these words, and gives back what it printed.
            c.userContentController.addUserScript(.init(source: "window.island={run:(...a)=>webkit.messageHandlers.island.postMessage(a.map(String))}", injectionTime: .atDocumentStart, forMainFrameOnly: true))
            c.userContentController.addScriptMessageHandler(Weak(self), contentWorld: .page, name: "island")
            let w = WKWebView(frame: bounds, configuration: c)
            w.autoresizingMask = [.width, .height]; w.navigationDelegate = self; w.underPageBackgroundColor = .clear
            w.setValue(false, forKey: "drawsBackground")
            addSubview(w); web = w
            w.loadFileURL(page, allowingReadAccessTo: addOn.folder.resolvingSymlinksInPath())
        }
        /// The page stays its own. Links go to the browser.
        func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let u = a.request.url else { return .cancel }
            if a.targetFrame?.isMainFrame == false || u.isFileURL { return .allow }
            if a.navigationType == .linkActivated, ["https", "http"].contains(u.scheme ?? "") { NSWorkspace.shared.open(u) }
            return .cancel
        }
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) async -> (Any?, String?) {
            // Not from a page inside the page, which can come from anywhere.
            guard m.frameInfo.isMainFrame, m.frameInfo.request.url?.isFileURL == true, let words = m.body as? [String] else { return (nil, "Not allowed") }
            guard addOn.run != nil else { return (nil, "addon.json names no program") }
            guard let d = await AddOns.shared.run(addOn, ["press"] + words) else { return (nil, AddOns.shared.failures[addOn.id] ?? "It did not run") }
            return ((try? JSONSerialization.jsonObject(with: d)) ?? String(decoding: d, as: UTF8.self), nil)
        }
    }
    /// The web view keeps its handler, which would keep the web view.
    @MainActor private final class Weak: NSObject, WKScriptMessageHandlerWithReply {
        weak var box: Box?
        init(_ b: Box) { box = b }
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) async -> (Any?, String?) { await box?.userContentController(c, didReceive: m) ?? (nil, "Closed") }
    }
}

// MARK: In Settings

struct AddOnSettings: View {
    @Bindable private var s = Settings.shared
    private let addOns = AddOns.shared
    @State private var hasCopied = false
    var body: some View {
        Section {
            ForEach(addOns.found) { a in
                HStack(spacing: 10) {
                    IconTile(icon: a.icon, tint: .purple)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(a.name)
                        if let why = addOns.failures[a.id] { Text(why).font(.caption).foregroundStyle(.red) }
                        else { Text([a.about, places(a)].filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Toggle(a.name, isOn: Binding(get: { s.addOns.contains(a.id) }, set: { on in s.addOns.removeAll { $0 == a.id }; if on { s.addOns.append(a.id) } })).labelsHidden()
                }
            }
            ForEach(addOns.problems.sorted { $0.key < $1.key }, id: \.key) { folder, why in
                HStack(spacing: 10) {
                    IconTile(icon: "exclamationmark.triangle.fill", tint: .gray)
                    VStack(alignment: .leading, spacing: 1) { Text(folder); Text(why).font(.caption).foregroundStyle(.red) }
                }
            }
            if addOns.found.isEmpty && addOns.problems.isEmpty { Text("Nothing here yet.").foregroundStyle(.secondary) }
        } footer: {
            Text("Your own tabs, widgets and alerts. Updates never touch them. An add-on is a program and can do what any program on your Mac can, so only turn on one that you trust.")
        }
        Section {
            LabeledContent {
                Button(hasCopied ? "Copied" : "Copy the request") {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(AddOns.prompt + " ", forType: .string)
                    hasCopied = true
                }
            } label: { Text("Have your AI agent make one"); Text("Paste it to Claude, Codex or another agent, and say what you want.") }
            LabeledContent { Button("Open") { addOns.showFolder() } } label: { Text("Add-ons folder"); Text("With the guide, and an example to start from.") }
        }
        .onAppear { addOns.makeFolder() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in addOns.look() }
    }
    private func places(_ a: AddOn) -> String {
        [a.tab != nil ? "tab" : nil, a.hasWidget ? "Home widget" : nil].compactMap { $0 }.joined(separator: " and ").capitalizedFirst
    }
}
private extension String { var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() } }
