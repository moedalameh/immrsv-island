// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import Foundation

/// Something a person added to Island: a folder with an `addon.json` and a program or a page. `Resources/add-ons/AGENTS.md` describes the format.
/// People's add-ons depend on it, so it only ever grows: what an older one says keeps its meaning, and what is unknown is left out.
struct AddOn: Equatable, Identifiable, Sendable {
    struct Problem: Error, Equatable { let text: String; init(_ t: String) { text = t } }
    /// `page` is a web page in the folder, in place of what the program prints.
    struct Tab: Equatable, Sendable { var height: Double; var page: String? }

    let id: String
    let folder: URL
    var name: String
    var icon: String
    var about: String
    var run: String?
    /// Seconds between two runs. Without it, the program only runs when something happens.
    var every: Double?
    var tab: Tab?
    var hasWidget: Bool

    static let heights = 100.0...360.0

    init(folder: URL) throws(Problem) {
        id = folder.lastPathComponent
        self.folder = folder
        guard id.count <= 40, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else { throw Problem("Name the folder with letters, digits and dashes only.") }
        guard let data = try? Data(contentsOf: folder.appending(path: "addon.json")) else { throw Problem("There is no addon.json in it.") }
        guard let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { throw Problem("Its addon.json is not valid JSON.") }
        func text(_ k: String) -> String? { (j[k] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        name = String((text("name") ?? id).prefix(30))
        icon = text("icon") ?? "puzzlepiece.extension.fill"
        about = String((text("about") ?? "").prefix(200))
        run = text("run")
        every = (j["every"] as? NSNumber).map { max(1, $0.doubleValue) }
        hasWidget = j["widget"] as? Bool ?? false
        switch j["tab"] {
        case let t as [String: Any]: tab = Tab(height: min(Self.heights.upperBound, max(Self.heights.lowerBound, (t["height"] as? NSNumber)?.doubleValue ?? 158)), page: t["page"] as? String)
        case let on as Bool: tab = on ? Tab(height: 158) : nil
        default: tab = nil
        }
        for f in [run, tab?.page].compactMap({ $0 }) {
            guard let file = Self.file(f, in: folder) else { throw Problem("“\(f)” has to be inside its folder.") }
            guard FileManager.default.fileExists(atPath: file.path) else { throw Problem("“\(f)” is missing.") }
        }
        guard run != nil || tab?.page != nil else { throw Problem("Its addon.json names no program (run) and no page.") }
    }

    /// A file of the add-on, and nothing outside its folder.
    static func file(_ name: String, in folder: URL) -> URL? {
        let base = folder.resolvingSymlinksInPath().path, f = folder.appending(path: name).standardizedFileURL.resolvingSymlinksInPath()
        return !name.hasPrefix("/") && f.path.hasPrefix(base + "/") ? f : nil
    }
    func file(_ name: String) -> URL? { Self.file(name, in: folder) }

    /// How its program is started. One that is not marked as a program is told by its ending: a download loses that mark.
    var command: (tool: String, arguments: [String])? {
        guard let run, let f = file(run) else { return nil }
        if FileManager.default.isExecutableFile(atPath: f.path) { return (f.path, []) }
        let tool = switch f.pathExtension { case "py": "python3"; case "js", "mjs": "node"; case "rb": "ruby"; case "swift": "swift"; case "zsh": "zsh"; default: "bash" }
        return ("/usr/bin/env", [tool, f.path])
    }
}

/// What an add-on's program printed: one JSON object.
struct AddOnContent: Equatable, Sendable {
    /// Beside the notch, where there is room.
    struct Note: Equatable, Sendable { var icon: String?; var text: String; var tint: String? }
    /// Slides out of the notch.
    struct Alert: Equatable, Sendable { var icon: String?; var title: String; var value: String; var tint: String?; var seconds: Double; var glows: Bool }
    var tab: [Block] = []
    var widget: [Block] = []
    var note: Note?
    var alert: Alert?

    /// One thing on a tab or a widget. Which of these it uses depends on its type.
    struct Block: Equatable, Sendable {
        enum Kind: String, Sendable { case title, text, row, button, toggle, bar, chart, image, columns, space }
        var kind: Kind
        var text = "", detail = "", value = ""
        var icon: String?, tint: String?, image: String?
        /// Handed to the program when it is pressed.
        var action: String?
        /// Opened when it is pressed.
        var link: URL?
        var isOn = false
        var level = 0.0
        var values: [Double] = []
        var columns: [[Block]] = []
    }

    init() {}
    init?(printed: Data) {
        func object(_ d: Data) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] }
        // A program may talk before it answers: then the last line counts.
        guard let j = object(printed) ?? printed.split(separator: 10).last(where: { !$0.allSatisfy { $0 == 32 || $0 == 13 } }).flatMap({ object(Data($0)) }) else { return nil }
        tab = Self.blocks(j["tab"], most: 60); widget = Self.blocks(j["widget"], most: 8)
        if let n = j["notch"] as? [String: Any] {
            let t = Self.string(n["text"], 14)
            if !t.isEmpty || n["icon"] is String { note = Note(icon: n["icon"] as? String, text: t, tint: n["tint"] as? String) }
        }
        if let a = j["alert"] as? [String: Any] {
            let t = Self.string(a["title"], 40)
            if !t.isEmpty { alert = Alert(icon: a["icon"] as? String, title: t, value: Self.string(a["value"], 24), tint: a["tint"] as? String, seconds: min(10, max(1.5, Self.number(a["seconds"]) ?? 3)), glows: a["glow"] as? Bool ?? false) }
        }
    }

    private static func string(_ v: Any?, _ most: Int) -> String { String(((v as? String) ?? (v as? NSNumber)?.stringValue ?? "").prefix(most)) }
    private static func number(_ v: Any?) -> Double? { ((v as? NSNumber)?.doubleValue ?? (v as? String).flatMap(Double.init)).flatMap { $0.isFinite ? $0 : nil } }
    private static func blocks(_ v: Any?, most: Int, depth: Int = 0) -> [Block] {
        ((v as? [Any]) ?? []).prefix(most).compactMap { x in
            // Plain words are a line of text.
            if let s = x as? String { return Block(kind: .text, text: String(s.prefix(500))) }
            guard let j = x as? [String: Any], let kind = Block.Kind(rawValue: j["type"] as? String ?? "text") else { return nil }
            var b = Block(kind: kind)
            b.text = string(j["text"], 500); b.detail = string(j["detail"], 300); b.value = string(j["value"], 40)
            b.icon = j["icon"] as? String; b.tint = j["tint"] as? String; b.image = j["image"] as? String
            b.action = (j["action"] as? String).map { String($0.prefix(500)) }
            // Only to the web: nothing on this Mac opens because a program printed its address.
            b.link = (j["open"] as? String).flatMap(URL.init(string:)).flatMap { ["https", "http"].contains($0.scheme?.lowercased()) ? $0 : nil }
            b.isOn = j["on"] as? Bool ?? false
            b.level = min(1, max(0, number(j["level"]) ?? 0))
            b.values = ((j["values"] as? [Any]) ?? []).prefix(200).compactMap(number)
            if kind == .columns, depth == 0 { b.columns = ((j["columns"] as? [Any]) ?? []).prefix(4).map { blocks($0, most: 20, depth: 1) } }
            return b
        }
    }
}
