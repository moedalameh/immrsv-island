// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import Foundation
import Darwin

extension Agent.Kind {
    /// What the command is called, and what the path of its program contains when it runs under another name, such as `node`.
    fileprivate var tool: (names: [String], marks: [String]) {
        switch self {
        case .claude: (["claude"], ["/claude/versions/", "/claude-code/"])
        case .codex: (["codex"], ["/@openai/codex"])
        case .gemini: (["gemini"], ["/gemini-cli/"])
        case .cursor: (["cursor-agent"], ["/cursor-agent/"])
        case .copilot: (["copilot"], ["/@github/copilot"])
        case .opencode: (["opencode"], ["/opencode-ai/"])
        case .qwen: (["qwen"], ["/qwen-code/"])
        case .amp: (["amp"], ["/@sourcegraph/amp"])
        }
    }
}

/// An agent that is open in a terminal window.
struct TerminalAgent: Equatable, Sendable {
    let kind: Agent.Kind
    let pid: Int32
    let folder: String
    let since: Date
}

/// Finds the agents' commands on this Mac and the ones that are running. Looks only at your own processes.
enum AgentTools {
    // MARK: Installed

    /// Where installers and Node version managers put commands. An app does not get the PATH a terminal has.
    static func places(_ home: String) -> [String] {
        let nvm = home + "/.nvm/versions/node"
        let node = ((try? FileManager.default.contentsOfDirectory(atPath: nvm)) ?? []).sorted { $0.compare($1, options: .numeric) == .orderedDescending }
        return [".local/bin", ".claude/local", ".npm-global/bin", ".bun/bin", ".volta/bin", ".asdf/shims", ".local/share/mise/shims", "Library/pnpm"].map { "\(home)/\($0)" }
            + ["/opt/homebrew/bin", "/usr/local/bin"] + node.map { "\(nvm)/\($0)/bin" }
    }
    static func find(_ k: Agent.Kind, home: String = NSHomeDirectory()) -> String? {
        places(home).lazy.flatMap { dir in k.tool.names.map { "\(dir)/\($0)" } }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    // MARK: Running

    /// One for each terminal window: some agents start themselves a second time.
    static func running() -> [TerminalAgent] {
        var pids = [Int32](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let n = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size)))
        var found: [String: TerminalAgent] = [:]
        for pid in pids.prefix(max(0, n)) where pid > 0 {
            guard let i = info(pid), i.pbi_uid == getuid(), i.e_tdev != 0, i.e_tdev != UInt32.max, let kind = kind(pid) else { continue }
            let a = TerminalAgent(kind: kind, pid: pid, folder: folder(pid), since: Date(timeIntervalSince1970: Double(i.pbi_start_tvsec)))
            let key = "\(kind) \(i.e_tdev)"
            if found[key].map({ $0.since > a.since }) ?? true { found[key] = a }
        }
        return found.values.sorted { $0.pid < $1.pid }
    }

    static func kind(_ pid: Int32) -> Agent.Kind? {
        let program = path(pid)
        guard !program.isEmpty else { return nil }
        if let k = kind(program) { return k }
        // A script shows as the program that runs it, with the script as the first argument.
        guard ["node", "bun", "deno"].contains((program as NSString).lastPathComponent) else { return nil }
        return arguments(pid).prefix(3).lazy.compactMap(kind).first
    }
    private static func kind(_ path: String) -> Agent.Kind? {
        let name = (path as NSString).lastPathComponent
        return Agent.Kind.allCases.first { k in k.tool.names.contains(name) || k.tool.marks.contains { path.contains($0) } }
    }

    /// Started by Island itself, to ask about usage.
    static func isOwn(_ pid: Int32) -> Bool { info(pid).map { $0.pbi_ppid == UInt32(getpid()) } ?? false }

    /// The app whose window a command runs in: Terminal, iTerm, an editor.
    static func window(of pid: Int32) -> URL? {
        var p = info(pid)?.pbi_ppid ?? 0
        for _ in 0..<12 where p > 1 {
            let at = path(Int32(p))
            // The outermost app: an editor runs its terminals from a helper app inside it.
            if let end = at.range(of: ".app/Contents/") { return URL(filePath: String(at[..<end.lowerBound]) + ".app") }
            p = info(Int32(p))?.pbi_ppid ?? 0
        }
        return nil
    }

    /// The terminal a command runs in, such as "/dev/ttys003". Terminal and iTerm know their tabs by it.
    static func terminal(of pid: Int32) -> String? {
        guard let i = info(pid), i.e_tdev != 0, i.e_tdev != UInt32.max, let name = devname(dev_t(bitPattern: i.e_tdev), S_IFCHR) else { return nil }
        let s = String(cString: name)
        return s.hasPrefix("tty") ? "/dev/" + s : nil
    }

    /// Brings the tab with this terminal to the front, in the apps that can be asked to. The first time, macOS asks the person if Island may.
    static func tabScript(_ app: String, _ terminal: String) -> String? {
        guard terminal.wholeMatch(of: #//dev/tty[a-z0-9]+/#) != nil else { return nil }
        switch app {
        case "com.apple.Terminal":
            return """
            tell application id "com.apple.Terminal"
                repeat with w in windows
                    try
                        repeat with t in tabs of w
                            if tty of t is "\(terminal)" then
                                set selected of t to true
                                set miniaturized of w to false
                                set index of w to 1
                                return "found"
                            end if
                        end repeat
                    end try
                end repeat
            end tell
            """
        case "com.googlecode.iterm2":
            return """
            tell application id "com.googlecode.iterm2"
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with s in sessions of t
                            if tty of s is "\(terminal)" then
                                tell w to select
                                tell t to select
                                tell s to select
                                return "found"
                            end if
                        end repeat
                    end repeat
                end repeat
            end tell
            """
        default: return nil
        }
    }

    private static func info(_ pid: Int32) -> proc_bsdinfo? {
        var i = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &i, size) == size ? i : nil
    }
    private static func path(_ pid: Int32) -> String {
        var b = [CChar](repeating: 0, count: 4096)
        return proc_pidpath(pid, &b, 4096) > 0 ? String(cString: b) : ""
    }
    private static func folder(_ pid: Int32) -> String {
        var i = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &i, size) == size else { return "" }
        return withUnsafePointer(to: &i.pvi_cdir.vip_path) { $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) } }
    }
    private static func arguments(_ pid: Int32) -> [String] {
        var mib = [CTL_KERN, KERN_PROCARGS2, pid], size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return [] }
        var b = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &b, &size, nil, 0) == 0, size > 4 else { return [] }
        // The number of arguments, the program's path, padding, then the arguments. The environment follows; it is not ours to read.
        let count = b.withUnsafeBytes { Int($0.load(as: Int32.self)) }
        return b[4..<size].split(separator: 0).dropFirst().prefix(min(count, 3)).map { String(decoding: $0, as: UTF8.self) }
    }
}

/// How much of a Claude plan is used, from Claude's own command: `/usage` answers with a report and costs no tokens. The command
/// signs in by itself and asks Anthropic, so Island never sees or needs the person's login. Format: `SDKUsageReport` in the docs of the Agent SDK.
enum ClaudeUsage {
    static func ask(_ tool: String) async -> AgentUsage? {
        let out = await Shell.run(tool, ["-p", "/usage", "--output-format", "stream-json", "--verbose", "--no-session-persistence", "--safe-mode"],
                                  environment: ["HOME": NSHomeDirectory(), "USER": NSUserName(), "TERM": "dumb", "DISABLE_AUTOUPDATER": "1",
                                                "PATH": (tool as NSString).deletingLastPathComponent + ":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"],
                                  folder: FileManager.default.temporaryDirectory, limit: 25)
        return parse(out, at: .now)
    }

    static func parse(_ out: String, at now: Date) -> AgentUsage? {
        struct Line: Decodable {
            struct Report: Decodable { var rate_limits: Limits? }
            struct Limits: Decodable { var limits: [Limit]? }
            struct Limit: Decodable { var kind: String, percent: Double, resets_at: String? }
            var usage_report: Report?
        }
        for l in out.split(separator: "\n") where l.contains("\"usage_report\"") {
            guard let all = (try? JSONDecoder().decode(Line.self, from: Data(l.utf8)))?.usage_report?.rate_limits?.limits else { continue }
            let windows = [("session", "5 hours"), ("weekly_all", "Week")].compactMap { kind, name in
                all.first { $0.kind == kind }.map { AgentUsage.Window(name: name, used: $0.percent / 100, resets: $0.resets_at.flatMap(date)) }
            }
            return windows.isEmpty ? nil : AgentUsage(kind: .claude, windows: windows, asOf: now)
        }
        return nil
    }
    private static func date(_ s: String) -> Date? { try? Date(s.replacing(#/\.\d+/#, with: ""), strategy: .iso8601) }
}
