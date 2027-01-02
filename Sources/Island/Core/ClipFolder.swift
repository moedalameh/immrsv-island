// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import Foundation

/// How much is kept. Over it, the oldest goes first.
enum Cap {
    static let clips = 40, bytes = 200_000_000, shelf = 50

    struct Entry { var date: Date; var isPinned: Bool; var bytes: Int }
    /// Which ones have to go. Pinned ones go last, and the newest never does: what you just copied is always there.
    static func over(_ all: [Entry], count: Int = clips, bytes: Int = bytes) -> Set<Int> {
        let newest = all.indices.max { all[$0].date < all[$1].date }
        let order = all.indices.filter { $0 != newest }.sorted { a, b in all[a].isPinned != all[b].isPinned ? !all[a].isPinned : all[a].date < all[b].date }
        var gone = Set<Int>(), n = all.count, size = all.reduce(0) { $0 + $1.bytes }
        for i in order where n > count || size > bytes { gone.insert(i); n -= 1; size -= all[i].bytes }
        return gone
    }
}

/// The clipboard history on disk: a list, and one file for what each item holds. Only this account can read it, and backups leave it out.
final class ClipFolder: @unchecked Sendable {
    struct Clip: Codable, Equatable, Sendable {
        enum Kind: String, Codable, Sendable { case text, link, color, image, files }
        var id: UUID, kind: Kind, type: String?, source: String?, app: String?, date: Date, isPinned: Bool
    }
    let url: URL
    private let queue = DispatchQueue(label: "clipboard", qos: .utility)
    private var list: URL { url.appending(path: "list.json") }
    init(_ url: URL) { self.url = url }

    /// `new` is what the items hold that were not saved before. Files of items that are no longer in the list go.
    func save(_ clips: [Clip], new: [UUID: Data]) {
        queue.async { [self] in
            let files = FileManager.default
            try? files.createDirectory(at: url, withIntermediateDirectories: true)
            try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
            var u = url, r = URLResourceValues(); r.isExcludedFromBackup = true; try? u.setResourceValues(r)
            for (id, d) in new { write(d, to: url.appending(path: id.uuidString)) }
            guard let d = try? JSONEncoder().encode(clips), write(d, to: list) else { return }
            let kept = Set(clips.map(\.id.uuidString) + [list.lastPathComponent])
            for f in (try? files.contentsOfDirectory(atPath: url.path)) ?? [] where !kept.contains(f) { try? files.removeItem(at: url.appending(path: f)) }
        }
    }
    @discardableResult private func write(_ d: Data, to f: URL) -> Bool {
        guard (try? d.write(to: f, options: .atomic)) != nil else { return false }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: f.path)
        return true
    }

    /// An item whose file is missing is left out.
    func load() -> [(Clip, Data)] {
        queue.sync {
            guard let d = try? Data(contentsOf: list), let clips = try? JSONDecoder().decode([Clip].self, from: d) else { return [] }
            return clips.compactMap { c in (try? Data(contentsOf: url.appending(path: c.id.uuidString), options: .mappedIfSafe)).map { (c, $0) } }
        }
    }
    func erase() { queue.async { [self] in try? FileManager.default.removeItem(at: url) } }
    /// Waits until everything is written.
    func finish() { queue.sync {} }
}
