// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import AppKit
import SwiftUI

struct ClipItem: Identifiable {
    enum Content {
        case text(String), link(URL), color(String, Color), image(Data, NSPasteboard.PasteboardType, NSImage, CGSize), files([URL])
    }
    var id = UUID()
    let content: Content
    let sourceName: String?
    let sourceIcon: NSImage?
    /// Its bundle identifier, to find the icon again.
    var sourceApp: String?
    var date = Date()
    var isPinned = false

    var title: String {
        switch content {
        case .text(let s): String(s.prefix(300)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        case .link(let u): u.absoluteString
        case .color(let hex, _): hex
        case .image(_, _, _, let size): "Image \(Int(size.width)) × \(Int(size.height))"
        case .files(let f): f.count == 1 ? f[0].lastPathComponent : "\(f.count) files"
        }
    }

    func matches(_ o: ClipItem) -> Bool {
        switch (content, o.content) {
        case (.text(let a), .text(let b)): a == b
        case (.link(let a), .link(let b)): a == b
        case (.color(let a, _), .color(let b, _)): a == b
        case (.image(let a, _, _, _), .image(let b, _, _, _)): a == b
        case (.files(let a), .files(let b)): a == b
        default: false
        }
    }
}

extension ClipItem {
    /// What it holds, as it is saved.
    var data: Data {
        switch content {
        case .text(let s): Data(s.utf8)
        case .link(let u): Data(u.absoluteString.utf8)
        case .color(let hex, _): Data(hex.utf8)
        case .image(let d, _, _, _): d
        case .files(let f): (try? JSONEncoder().encode(f.map(\.path))) ?? Data()
        }
    }
    var bytes: Int {
        switch content { case .text(let s): s.utf8.count; case .image(let d, _, _, _): d.count; default: 0 }
    }
    var clip: ClipFolder.Clip {
        var type: String?
        let kind: ClipFolder.Clip.Kind = switch content {
        case .text: .text
        case .link: .link
        case .color: .color
        case .image(_, let t, _, _): { type = t.rawValue; return .image }()
        case .files: .files
        }
        return .init(id: id, kind: kind, type: type, source: sourceName, app: sourceApp, date: date, isPinned: isPinned)
    }
    init?(_ c: ClipFolder.Clip, _ d: Data) {
        let s = String(decoding: d, as: UTF8.self), content: Content
        switch c.kind {
        case .text: content = .text(s)
        case .link: guard let u = URL(string: s) else { return nil }; content = .link(u)
        case .color: guard let v = Self.color(s) else { return nil }; content = .color(s, v)
        case .image: guard let i = Self.image(d, .init(c.type ?? "")) else { return nil }; content = i
        case .files: guard let f = try? JSONDecoder().decode([String].self, from: d), !f.isEmpty else { return nil }; content = .files(f.map { URL(filePath: $0) })
        }
        let app = c.app.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
        self.init(id: c.id, content: content, sourceName: c.source, sourceIcon: app.map { NSWorkspace.shared.icon(forFile: $0.path).thumbnail(18) }, sourceApp: c.app, date: c.date, isPinned: c.isPinned)
    }
    static func image(_ d: Data, _ type: NSPasteboard.PasteboardType) -> Content? {
        guard let img = NSImage(data: d) else { return nil }
        let px = img.representations.first.map { CGSize(width: $0.pixelsWide, height: $0.pixelsHigh) } ?? img.size
        return .image(d, type, img.thumbnail(64), px)
    }
    static func color(_ s: String) -> Color? {
        guard s.count == 7, s.hasPrefix("#"), s.dropFirst().allSatisfy(\.isHexDigit), let v = UInt32(s.dropFirst(), radix: 16) else { return nil }
        return Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
}

/// Clipboard history, only while you allow it. It is saved on this Mac, so it is still there after an update or a restart (`ClipFolder`),
/// and gone the moment you turn it off. `Cap` says how much of it there is.
@MainActor @Observable
final class ClipboardStore {
    private(set) var items: [ClipItem] = [] { didSet { save() } }
    @ObservationIgnored var onCopy: ((ClipItem) -> Void)?
    @ObservationIgnored private let pb = NSPasteboard.general
    @ObservationIgnored private var count = 0
    @ObservationIgnored private var timer: Timer?

    /// `ISLAND_CLIPBOARD` is another place, for a test. Only the real Island uses the real one.
    @ObservationIgnored private let folder = ClipFolder(ProcessInfo.processInfo.environment["ISLAND_CLIPBOARD"].map { URL(filePath: $0) }
        ?? (Bundle.main.bundleIdentifier == "com.moe.island" ? URL.applicationSupportDirectory.appending(path: "Island/Clipboard") : URL.temporaryDirectory.appending(path: "Island-clipboard-\(ProcessInfo.processInfo.processIdentifier)")))
    @ObservationIgnored private var keeps = false
    /// What is on disk has been read. Nothing is written before that, or it would be lost.
    @ObservationIgnored private var hasLoaded = false
    @ObservationIgnored private var saved: Set<UUID> = []
    @ObservationIgnored private var isSaving = false

    private static let maxImageBytes = 20_000_000
    /// Password managers mark secrets with these types (nspasteboard.org).
    private static let hidden: Set<String> = [
        "org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "org.nspasteboard.AutoGeneratedType",
        "com.agilebits.onepassword", "com.apple.is-remote-clipboard.concealed",
    ]
    private static let ignoredApps: Set<String> = ["com.bitwarden.desktop", "com.apple.Passwords", "com.apple.keychainaccess", "com.1password.1password"]

    /// `keeps`: also after Island quits.
    func watch(_ on: Bool, keeps wanted: Bool) {
        let keep = on && wanted
        if keep != keeps || !keep {
            keeps = keep; saved = []; hasLoaded = false
            if keep { load() } else { folder.erase() }
        }
        guard on != (timer != nil) else { return }
        timer?.invalidate(); timer = nil
        guard on else { items = []; return }
        // What was copied before is not part of it.
        count = pb.changeCount
        let t = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.poll() } }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func load() {
        let folder = folder
        Task {
            // Pictures take a moment.
            let old = await Task.detached { folder.load().compactMap { c, d in ClipItem(c, d) } }.value
            guard keeps, !hasLoaded else { return }
            saved = Set(old.map(\.id)); hasLoaded = true
            // What was copied in the meantime is newer.
            let all = items + old.filter { o in !items.contains { $0.matches(o) } }
            items = all.filter(\.isPinned) + all.filter { !$0.isPinned }
            trim()
        }
    }

    /// Once for everything that changes in one go: an item that moves is out of the list for a moment, and must not lose its file.
    private func save() {
        guard keeps, hasLoaded, !isSaving else { return }
        isSaving = true
        DispatchQueue.main.async { MainActor.assumeIsolated { self.write() } }
    }
    private func write() {
        isSaving = false
        guard keeps, hasLoaded else { return }
        let new = items.filter { !saved.contains($0.id) }
        saved = Set(items.map(\.id))
        folder.save(items.map(\.clip), new: Dictionary(uniqueKeysWithValues: new.map { ($0.id, $0.data) }))
    }
    /// Island quits.
    func finish() { if isSaving { write() }; folder.finish() }

    private func trim() {
        let gone = Cap.over(items.map { .init(date: $0.date, isPinned: $0.isPinned, bytes: $0.bytes) })
        if !gone.isEmpty { items = items.indices.filter { !gone.contains($0) }.map { items[$0] } }
    }

    private func poll() {
        guard pb.changeCount != count else { return }
        count = pb.changeCount
        let types = pb.types ?? []
        guard !types.contains(where: { Self.hidden.contains($0.rawValue) }) else { return }
        let app = NSWorkspace.shared.frontmostApplication
        if let id = app?.bundleIdentifier, Self.ignoredApps.contains(id) { return }
        guard let content = read(types) else { return }
        let item = ClipItem(content: content, sourceName: app?.localizedName, sourceIcon: app?.icon?.thumbnail(18), sourceApp: app?.bundleIdentifier)
        insert(item)
        onCopy?(item)
    }

    private func read(_ types: [NSPasteboard.PasteboardType]) -> ClipItem.Content? {
        if types.contains(.fileURL),
           let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            return .files(urls)
        }
        if let s = pb.string(forType: .string) {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty, s.utf8.count < 1_000_000 else { return nil }
            if let c = ClipItem.color(t) { return .color(t, c) }
            if t.hasPrefix("http://") || t.hasPrefix("https://"), !t.contains(where: \.isWhitespace), let u = URL(string: t) { return .link(u) }
            return .text(s)
        }
        for type in [NSPasteboard.PasteboardType.png, .tiff] where types.contains(type) {
            if let d = pb.data(forType: type), d.count < Self.maxImageBytes, let i = ClipItem.image(d, type) { return i }
        }
        return nil
    }

    private func insert(_ item: ClipItem) {
        var item = item
        if let i = items.firstIndex(where: { $0.matches(item) }) { item.isPinned = items.remove(at: i).isPinned }
        items.insert(item, at: item.isPinned ? 0 : pinnedCount)
        trim()
    }

    private var pinnedCount: Int { items.prefix(while: \.isPinned).count }

    func copy(_ item: ClipItem) {
        pb.clearContents()
        switch item.content {
        case .text(let s): pb.setString(s, forType: .string)
        case .link(let u): pb.setString(u.absoluteString, forType: .string)
        case .color(let hex, _): pb.setString(hex, forType: .string)
        case .image(let d, let type, _, _): pb.setData(d, forType: type)
        case .files(let urls): pb.writeObjects(urls as [NSURL])
        }
        count = pb.changeCount
        if var moved = items.first(where: { $0.id == item.id }), !moved.isPinned {
            items.removeAll { $0.id == item.id }
            moved.date = Date()
            items.insert(moved, at: pinnedCount)
        }
    }

    func copyText(_ s: String) {
        pb.clearContents()
        pb.setString(s, forType: .string)
        count = pb.changeCount
    }

    func togglePin(_ item: ClipItem) {
        guard let i = items.firstIndex(where: { $0.id == item.id }) else { return }
        var it = items.remove(at: i)
        it.isPinned.toggle()
        items.insert(it, at: pinnedCount)
    }

    func remove(_ item: ClipItem) { items.removeAll { $0.id == item.id } }
    func clear() { items.removeAll { !$0.isPinned } }
}
