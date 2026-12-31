// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import Foundation

/// A version of Island, as its Info.plist describes it. The build number says which of two is newer.
struct Release: Equatable, Codable, Sendable {
    var version: String
    var build: Int
    /// What is new in it, in a sentence or two.
    var news: String

    init(version: String, build: Int, news: String = "") { self.version = version; self.build = build; self.news = news }
    init?(_ info: [String: Any]) {
        guard let v = info["CFBundleShortVersionString"] as? String, !v.isEmpty, let b = (info["CFBundleVersion"] as? String).flatMap(Int.init) else { return nil }
        self.init(version: String(v.prefix(16)), build: b, news: String((info["IslandNews"] as? String ?? "").prefix(300)))
    }
    init?(plist: Data) {
        guard let info = (try? PropertyListSerialization.propertyList(from: plist, format: nil)) as? [String: Any] else { return nil }
        self.init(info)
    }

    /// Once a day, counted from the last answer. A clock that was set back does not stop it.
    static func isDue(last: Date?, now: Date = .now) -> Bool { last.map { abs(now.timeIntervalSince($0)) >= 86400 } ?? true }
}
