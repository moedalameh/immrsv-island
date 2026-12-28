// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import Foundation

/// Where the widgets are: two columns with two spaces each. A large widget fills a column, a small one half of it.
struct HomeLayout: Equatable {
    struct Place: Equatable { var column: Int; var row: Int }
    private(set) var columns: [[HomeWidget]] = [[], []]
    /// Of the widgets on Home. 2 is large and 1 is small.
    private var sizes: [HomeWidget: Int] = [:]

    var all: [HomeWidget] { columns.flatMap { $0 } }
    func contains(_ w: HomeWidget) -> Bool { all.contains(w) }
    func size(of w: HomeWidget) -> Int { sizes[w] ?? w.standardSize }
    private func used(_ c: Int) -> Int { columns[c].reduce(0) { $0 + size(of: $1) } }

    /// The space the next widget gets: a whole column, half of one, or none.
    var free: Int { 2 - min(used(0), used(1)) }

    /// Puts it in the largest free space and fills that.
    mutating func add(_ w: HomeWidget) {
        guard !contains(w), free > 0 else { return }
        put(w, in: used(0) <= used(1) ? 0 : 1, size: free)
    }
    mutating func remove(_ w: HomeWidget) {
        for c in 0..<2 { columns[c].removeAll { $0 == w } }
        sizes[w] = nil
    }
    private mutating func put(_ w: HomeWidget, in c: Int, at row: Int = 2, size: Int) {
        sizes[w] = size
        columns[c].insert(w, at: min(row, columns[c].count))
    }
    /// Moves something that lost its place into what is free in a column. Without room it goes back to the others.
    private mutating func rehome(_ w: HomeWidget, size: Int, in c: Int) {
        let room = 2 - used(c)
        if room > 0 { put(w, in: c, size: min(size, room)) }
    }

    /// Takes the whole column. A neighbour moves across if there is room.
    mutating func expand(_ w: HomeWidget) {
        guard size(of: w) == 1, let c = columns.firstIndex(where: { $0.contains(w) }) else { return }
        let neighbours = columns[c].filter { $0 != w }
        for n in neighbours { remove(n) }
        sizes[w] = 2
        for n in neighbours { rehome(n, size: 1, in: 1 - c) }
    }
    /// Leaves half of its column free.
    mutating func collapse(_ w: HomeWidget) { if contains(w) { sizes[w] = 1 } }

    /// The layout after dropping `w` on a place. It takes the space that is there. What was there trades places with it,
    /// moves over if there is room, or leaves when `w` is new and Home is full.
    func placing(_ w: HomeWidget, at p: Place) -> HomeLayout {
        var n = self
        let t = p.column, other = 1 - t
        let row = columns[other].firstIndex(of: w), own = size(of: w)
        let there = columns[t].filter { $0 != w }
        // From the other column onto something large, or large itself: the columns trade places.
        if row != nil, own == 2 || there.contains(where: { size(of: $0) == 2 }) { n.columns.swapAt(0, 1); return n }
        n.remove(w)
        guard let first = there.first else { n.put(w, in: t, size: contains(w) ? own : 2); return n }
        if there.count == 1, size(of: first) == 1 { n.put(w, in: t, at: p.row, size: 1); return n }
        // Full.
        let at = there.count == 1 ? 0 : p.row, displaced = there[at], space = size(of: displaced)
        n.remove(displaced)
        n.put(w, in: t, at: at, size: space)
        if let row { n.put(displaced, in: other, at: row, size: 1) } else { n.rehome(displaced, size: space, in: other) }
        return n
    }
    func removing(_ w: HomeWidget) -> HomeLayout { var n = self; n.remove(w); return n }

    // Stored as a flat list with a bar between the columns, and one before the sizes that are not the usual ones ("network:2").
    // Lists from before that have no bar and fill up in order.
    var stored: [String] {
        let own = all.filter { size(of: $0) != $0.standardSize }.map { "\($0.rawValue):\(size(of: $0))" }
        return columns[0].map(\.rawValue) + ["|"] + columns[1].map(\.rawValue) + ["|"] + own
    }
    init(stored: [String]) {
        defer { for w in all { sizes[w] = size(of: w) }; sizes = sizes.filter { contains($0.key) } }
        let parts = stored.split(separator: "|", omittingEmptySubsequences: false)
        if parts.count > 2 {
            for p in parts[2].map({ $0.split(separator: ":") }) where p.count == 2 {
                if let w = HomeWidget(rawValue: String(p[0])), let n = Int(p[1]), n == 1 || n == 2 { sizes[w] = n }
            }
        }
        guard parts.count > 1 else {
            for w in stored.compactMap(HomeWidget.init) where !contains(w) { if let c = (0..<2).first(where: { used($0) + size(of: w) <= 2 }) { columns[c].append(w) } }
            return
        }
        for c in 0..<2 {
            for w in parts[c].compactMap(HomeWidget.init) where !contains(w) && used(c) + size(of: w) <= 2 { columns[c].append(w) }
        }
    }
}
