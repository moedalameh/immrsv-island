// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import AppKit

/// Follows AI agents by reading the files they keep on this Mac and seeing which run in a terminal, only while you allow it.
/// Nothing is changed or sent. Only `ClaudeUsage` goes online, through Claude's own command, and it has its own switch.
@MainActor @Observable
final class AgentMonitor {
    private(set) var agents: [Agent]?
    /// Sessions that started waiting for you, or ended their turn waiting, since you last looked.
    private(set) var waiting: [Agent] = []
    private(set) var usage: [AgentUsage] = []
    /// Usage has been read at least once.
    private(set) var hasUsage = false
    static let metered = Agent.Kind.metered.filter(isInstalled)
    /// Whether Claude's command may be asked how much of the plan is used.
    @ObservationIgnored var asksClaude = false { didSet { if !asksClaude { answer = nil; asked = .distantPast } } }
    /// Someone is looking at the usage, so it should be fresh.
    @ObservationIgnored var isUsageSeen: () -> Bool = { false }
    @ObservationIgnored private var answer: AgentUsage?
    @ObservationIgnored private var asked = Date.distantPast
    @ObservationIgnored private var asking: Task<Void, Never>?
    @ObservationIgnored var onAlert: ((Agent) -> Void)?
    @ObservationIgnored private var seen: Set<String> = []
    @ObservationIgnored private var ending: [String: Date] = [:]
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var reader = AgentReader()

    var working: [Agent] { agents?.filter { $0.state == .working } ?? [] }

    /// Off, it reads nothing and forgets what it read.
    func watch(_ on: Bool) {
        guard on != (task != nil) else { return }
        task?.cancel(); task = nil
        guard on else {
            reader = AgentReader()
            seen = []; ending = [:]
            asking?.cancel(); asking = nil; answer = nil; asked = .distantPast
            update(\.agents, nil); update(\.waiting, []); update(\.usage, []); update(\.hasUsage, false)
            return
        }
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                let pause: Double = switch Resources.shared.level { case .full: 2; case .light: 5; case .minimal: 10 }
                try? await Task.sleep(for: .seconds(pause), tolerance: .milliseconds(500))
            }
        }
    }

    /// Opening the Agents tab or the session itself counts as having seen it.
    func markSeen() {
        for a in agents ?? [] where a.state != .working { seen.insert(key(a)) }
        update(\.waiting, waiting.filter(\.isBlocked))
    }

    func open(_ a: Agent) {
        seen.insert(key(a))
        update(\.waiting, waiting.filter { $0.id != a.id || $0.isBlocked })
        // Where it runs comes first: a session in a terminal can have a page in the agent's app as well.
        if let app = a.window {
            NSWorkspace.shared.openApplication(at: app, configuration: .init())
            if let id = Bundle(url: app)?.bundleIdentifier, let t = a.terminal, let script = AgentTools.tabScript(id, t) {
                Task { _ = await Shell.run("/usr/bin/osascript", ["-e", script]) }
            }
        } else if let link = a.link { NSWorkspace.shared.open(link) }
    }

    /// Ends the session's process. The conversation is kept by the app and carries on if you write in it again.
    func end(_ a: Agent) {
        // The app records the stop a moment later; that is not news.
        hide(a, for: 15)
        guard let pid = a.pid else { return }
        Task {
            // The process may have changed hands since the list was drawn.
            guard await reader.isSession(pid) else { return }
            kill(pid, SIGTERM)
        }
    }

    /// Takes a session off the list until something new happens in it.
    func hide(_ a: Agent, for grace: Double = 0) {
        hidden = hidden.filter { _, since in since > Date().timeIntervalSince1970 - 7 * 86400 }
        hidden[a.id] = Date().timeIntervalSince1970 + grace
        UserDefaults.standard.set(hidden, forKey: "hiddenAgents")
        update(\.agents, agents?.filter { $0.id != a.id })
        update(\.waiting, waiting.filter { $0.id != a.id })
    }
    @ObservationIgnored private var hidden = UserDefaults.standard.dictionary(forKey: "hiddenAgents") as? [String: Double] ?? [:]

    /// Only apps that are on this Mac. Files left behind by a removed app do not count.
    static func isInstalled(_ k: Agent.Kind) -> Bool {
        let app: String? = switch k { case .claude: "com.anthropic.claudefordesktop"; case .codex: "com.openai.codex"; default: nil }
        if let app, NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) != nil { return true }
        return AgentTools.find(k) != nil
    }

    /// Asks when someone looks and the reading is 2 minutes old, and every 10 minutes while Claude works. Without an answer
    /// (not signed in, or an older version) it waits half an hour.
    private func askClaude(now: Bool = false) async {
        guard asksClaude, asking == nil else { await asking?.value; return }
        let age = -asked.timeIntervalSinceNow, failed = asked != .distantPast && answer == nil
        let isDue = now ? age > 10 : failed ? age > 1800 : age > 600 && !working.filter { $0.kind == .claude }.isEmpty || age > 120 && isUsageSeen() || asked == .distantPast
        guard isDue, now || Resources.shared.level != .minimal, let tool = await reader.claudeTool() else { return }
        asked = .now
        let ask = Task {
            let new = await ClaudeUsage.ask(tool)
            guard !Task.isCancelled, asksClaude else { return }
            if new != nil || now { answer = new ?? answer }
            asking = nil
        }
        asking = ask
        // Only the refresh button waits; the list goes on without it.
        if now { await ask.value }
    }

    private func key(_ a: Agent) -> String { "\(a.id) \(Int(a.since.timeIntervalSince1970))" }

    private func update<T: Equatable>(_ path: ReferenceWritableKeyPath<AgentMonitor, T>, _ new: T) {
        if self[keyPath: path] != new { self[keyPath: path] = new }
    }

    private(set) var isRefreshing = false
    /// Reads everything again right now, for the refresh button.
    func refreshNow() async {
        guard !isRefreshing, task != nil else { return }
        isRefreshing = true
        await reader.forgetUsage()
        await askClaude(now: true)
        await refresh()
        isRefreshing = false
    }

    private func refresh() async {
        let codexRuns = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.openai.codex").isEmpty
        let kinds = Agent.Kind.metered.filter(Self.isInstalled)
        let new = await reader.read(kinds, codexRuns: codexRuns).filter { a in
            hidden[a.id].map { a.since.timeIntervalSince1970 > $0 } ?? true
        }
        await askClaude()
        var used = await reader.usage(kinds)
        // Whichever is newer: what the Claude app saved, or what the command said.
        if let answer, answer.asOf > used.first(where: { $0.kind == .claude })?.asOf ?? .distantPast {
            used = [answer.current] + used.filter { $0.kind != .claude }
        }
        // Turned off while it was reading.
        guard task != nil, !Task.isCancelled else { return }
        update(\.usage, used)
        update(\.hasUsage, true)
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        // The session on screen in Claude is the one focused last.
        let onScreen = front == "com.anthropic.claudefordesktop" ? new.filter { $0.kind == .claude }.max { $0.focused < $1.focused }?.id : nil

        if let old = agents {
            let before = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            for a in new {
                let was = before[a.id]
                if a.isBlocked, was?.isBlocked != true || was?.detail != a.detail, a.id != onScreen { onAlert?(a) }
                if a.state == .working || a.isBlocked { ending[a.id] = nil; continue }
                // The summary follows the end of a turn by a moment; wait for it, but not for long.
                if was?.state == .working || was?.isBlocked == true { ending[a.id] = .now + 8 }
                if let deadline = ending[a.id], a.isSettled || .now > deadline {
                    ending[a.id] = nil
                    // The answer is already on screen, or came back before you could look away.
                    if a.id == onScreen { seen.insert(key(a)) } else if a.worked >= 10 { onAlert?(a) }
                }
            }
        } else {
            for a in new where a.state != .working { seen.insert(key(a)) }
        }
        update(\.agents, new)
        update(\.waiting, new.filter { $0.state == .needsYou && ($0.isBlocked || !seen.contains(key($0)) && $0.focused < $0.since) })
    }
}

/// Reads the session files off the main thread and re-reads only what changed.
actor AgentReader {
    private let home = URL(fileURLWithPath: UserDefaults.standard.string(forKey: "agentsHome") ?? NSHomeDirectory())
    private let recent: TimeInterval = 3 * 86400
    private let decoder = JSONDecoder()

    func isSession(_ pid: Int32) -> Bool { AgentTools.kind(pid) == .claude || home.path != NSHomeDirectory() }
    func claudeTool() -> String? { AgentTools.find(.claude, home: home.path) }

    private var running: (at: Date, all: [TerminalAgent]) = (.distantPast, [])
    private var windows: [Int32: URL?] = [:]
    private func window(_ pid: Int32) -> URL? {
        if let w = windows[pid] { return w }
        let w = AgentTools.window(of: pid)
        windows[pid] = .some(w)
        return w
    }

    // MARK: Usage

    private var usageRead: (at: Date, value: [AgentUsage]) = (.distantPast, [])
    private var claudeSaved: Date?
    private var claudeFile: URL { home.appending(path: "Library/Application Support/Claude/plan-usage-history.json") }
    func forgetUsage() { usageRead.at = .distantPast }

    func usage(_ kinds: [Agent.Kind]) -> [AgentUsage] {
        // What Claude saves shows right away. The Codex reading means searching a large file, so that one can wait.
        let saved = kinds.contains(.claude) ? modified(claudeFile) : nil
        if usageRead.at.timeIntervalSinceNow < -20 || saved != claudeSaved {
            claudeSaved = saved
            usageRead = (.now, kinds.compactMap { $0 == .claude ? claudeUsage() : codexUsage() })
        }
        return usageRead.value
    }

    private func claudeUsage() -> AgentUsage? {
        struct History: Decodable { struct Sample: Decodable { var t: Double, u: [String: Double] }; var samples: [Sample] }
        guard let d = try? Data(contentsOf: claudeFile), let s = (try? decoder.decode(History.self, from: d))?.samples.last else { return nil }
        let age = -date(s.t).timeIntervalSinceNow
        return AgentUsage(kind: .claude, windows: [
            .init(name: "5 hours", used: age < 5 * 3600 ? s.u["fh"].map { $0 / 100 } : nil),
            .init(name: "Week", used: age < 7 * 86400 ? s.u["sd"].map { $0 / 100 } : nil),
        ], asOf: date(s.t))
    }

    private func codexUsage() -> AgentUsage? {
        struct Event: Decodable {
            struct Limit: Decodable { var used_percent: Double, window_minutes: Double?, resets_at: Double? }
            struct Limits: Decodable { var primary: Limit?, secondary: Limit? }
            struct Payload: Decodable { var rate_limits: Limits? }
            var timestamp: String, payload: Payload
        }
        let newest = files(home.appending(path: ".codex/sessions")).flatMap(files).flatMap(files).flatMap(files)
            .filter { $0.pathExtension == "jsonl" }.compactMap { f in modified(f).map { (f, $0) } }.sorted { $0.1 > $1.1 }
        // A file can be touched long after its last turn, so compare the readings themselves.
        var best: AgentUsage?
        for (f, _) in newest.prefix(8) {
            guard let size = size(f), let d = bytes(f, size > 2 << 20 ? size - 2 << 20 : 0, size),
                  let at = d.range(of: Data("\"rate_limits\":{".utf8), options: .backwards)?.lowerBound else { continue }
            let a = d[..<at].lastIndex(of: 10).map { $0 + 1 } ?? d.startIndex, b = d[at...].firstIndex(of: 10) ?? d.endIndex
            guard let e = try? decoder.decode(Event.self, from: d[a..<b]), let l = e.payload.rate_limits else { continue }
            let windows = [l.primary, l.secondary].compactMap { $0 }.map { w in
                let resets = w.resets_at.map { Date(timeIntervalSince1970: $0) }, hours = (w.window_minutes ?? 0) / 60
                // Once a window has reset, nothing has been used in the new one on this Mac.
                return AgentUsage.Window(name: hours >= 168 ? "Week" : "\(Int(hours)) hours", used: resets.map { $0 < .now } == true ? 0 : w.used_percent / 100,
                                         resets: resets.flatMap { $0 > .now ? $0 : nil })
            }
            let read = parse(e.timestamp) ?? .distantPast
            if read > best?.asOf ?? .distantPast { best = AgentUsage(kind: .codex, windows: windows, asOf: read) }
        }
        return best
    }

    // MARK: Sessions

    func read(_ kinds: [Agent.Kind], codexRuns: Bool) -> [Agent] {
        if running.at.timeIntervalSinceNow < -4 {
            running = (.now, AgentTools.running())
            windows = windows.filter { kill($0.key, 0) == 0 }
        }
        let open = Set(running.all.map(\.kind))
        let all = (kinds.contains(.claude) || open.contains(.claude) ? claude() : [])
            + (kinds.contains(.codex) || open.contains(.codex) ? codex(isRunning: codexRuns || open.contains(.codex)) : []) + gemini() + others()
        return all.sorted { ($0.state.rawValue, $1.since) < ($1.state.rawValue, $0.since) }
    }

    // MARK: Claude

    /// ~/.claude/sessions: one small file per running session, with whether it is busy.
    private struct Live: Decodable {
        var pid: Int32, sessionId: String, cwd: String, status: String?, name: String?, hostSessionId: String?
        var startedAt: Double?, promptedAt: Double?, statusUpdatedAt: Double?
    }

    /// The Claude app's own record of a session: title, and how the last turn ended.
    private struct Record: Decodable {
        struct Summary: Decodable { var status_category: String?, status_detail: String?, needs_action: String? }
        struct WrapUp: Decodable { var description: String?, needsUser: String? }
        var sessionId: String, cwd: String, title: String?, isArchived: Bool?
        var lastActivityAt: Double?, lastTurnEdgeAt: Double?, lastFocusedAt: Double?
        var postTurnSummary: Summary?, turnWrapUp: WrapUp?, postTurnSummaryFor: String?, lastAssistantUuid: String?
    }

    private var records: [String: (changed: Date, record: Record?)] = [:]

    private func claude() -> [Agent] {
        var live: [String: Live] = [:]
        for f in files(home.appending(path: ".claude/sessions")) where f.pathExtension == "json" {
            guard let d = try? Data(contentsOf: f), let l = try? decoder.decode(Live.self, from: d), kill(l.pid, 0) == 0, !AgentTools.isOwn(l.pid) else { continue }
            live[l.hostSessionId ?? l.sessionId] = l
        }
        readLog()

        var found: [Agent] = []
        let cutoff = Date().addingTimeInterval(-recent)
        let root = home.appending(path: "Library/Application Support/Claude/claude-code-sessions")
        for f in files(root).flatMap(files).flatMap(files) where f.lastPathComponent.hasPrefix("local_") && f.pathExtension == "json" {
            let id = f.deletingPathExtension().lastPathComponent
            guard let changed = modified(f), changed > cutoff || live[id] != nil else { continue }
            if records[id]?.changed != changed {
                // A record can be caught half written; keep the last good one until the next pass.
                let new = (try? Data(contentsOf: f)).flatMap { try? decoder.decode(Record.self, from: $0) }
                records[id] = (new == nil ? .distantPast : changed, new ?? records[id]?.record)
            }
            guard let r = records[id]?.record, r.isArchived != true else { continue }
            if let a = agent(id, r, live.removeValue(forKey: id)), a.state == .working || a.isBlocked || a.since > cutoff { found.append(a) }
        }
        // Sessions in a terminal have no record in the app.
        for (id, l) in live where l.hostSessionId == nil {
            let busy = l.status == "busy"
            found.append(Agent(id: id, kind: .claude, title: l.name ?? folder(l.cwd), folder: folder(l.cwd),
                               state: busy ? .working : l.status == "waiting" ? .needsYou : .done,
                               since: date((busy ? l.promptedAt : l.statusUpdatedAt) ?? l.startedAt),
                               worked: worked(l.promptedAt, l.statusUpdatedAt), isBlocked: l.status == "waiting", pid: l.pid, window: window(l.pid), terminal: AgentTools.terminal(of: l.pid)))
        }
        return found
    }

    private func agent(_ id: String, _ r: Record, _ live: Live?) -> Agent? {
        var a = Agent(id: id, kind: .claude, title: r.title ?? folder(r.cwd), folder: folder(r.cwd), state: .done,
                      since: date(r.lastTurnEdgeAt ?? r.lastActivityAt), focused: date(r.lastFocusedAt),
                      link: URL(string: "claude://claude.ai/epitaxy/\(id)"), pid: live?.pid)
        if let live, live.status != nil, live.status != "idle" {
            a.since = date(live.promptedAt ?? live.statusUpdatedAt)
            if let ask = asks[id], ask.at >= a.since {
                a.state = .needsYou; a.isBlocked = true; a.since = ask.at
                a.detail = ask.tool == "AskUserQuestion" ? "Has a question for you" : "Asks to use " + ask.tool.replacing("_", with: " ").replacing(":", with: ": ")
            } else {
                a.state = .working
            }
            return a
        }
        // The same reading of these two fields as the app's own sidebar.
        let isFresh = r.postTurnSummaryFor == nil || r.postTurnSummaryFor == r.lastAssistantUuid
        let summary = isFresh ? r.postTurnSummary : nil
        let failed = summary?.status_category == "failed"
        let ask = r.turnWrapUp != nil && !failed ? r.turnWrapUp?.needsUser
            : ["blocked", "need_input"].contains(summary?.status_category) ? summary?.needs_action ?? summary?.status_detail : nil
        a.state = failed || ask != nil ? .needsYou : .done
        a.detail = line(ask ?? (failed ? summary?.status_detail ?? "Stopped with an error" : r.turnWrapUp?.description ?? summary?.status_detail) ?? "")
        a.worked = worked(live?.promptedAt, live?.statusUpdatedAt)
        a.isSettled = (r.lastTurnEdgeAt ?? 0) >= (live?.promptedAt ?? 0) && (r.turnWrapUp != nil || summary != nil)
        return a
    }

    /// The app's log is the only place that shows a session waiting on an approval or a question mid-turn.
    private var asks: [String: (request: String, tool: String, at: Date)] = [:]
    private var logOffset: UInt64?
    private let stamp: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; return f
    }()

    private func readLog() {
        let f = home.appending(path: "Library/Logs/Claude/main.log")
        guard let size = size(f) else { return }
        var from = logOffset ?? (size > 512_000 ? size - 512_000 : 0)
        if from > size { from = 0 }  // rotated
        guard size > from, let text = bytes(f, from, size) else { return }
        // Leave a half-written last line for the next pass.
        guard let end = text.lastIndex(of: 10) else { return }
        logOffset = from + UInt64(end - text.startIndex) + 1
        for l in String(decoding: text[...end], as: UTF8.self).split(separator: "\n") {
            if let m = l.firstMatch(of: #/Emitted tool permission request (\S+) for (.+) in session (local_\S+)/#) {
                // Log times are whole seconds, so allow for the one that was cut off.
                asks[String(m.3)] = (String(m.1), String(m.2), (stamp.date(from: String(l.prefix(19))) ?? .distantPast) + 1)
            } else if let m = l.firstMatch(of: #/Received permission response for ([^\s:]+):/#) {
                asks = asks.filter { $0.value.request != m.1 }
            }
        }
    }

    // MARK: Codex

    private struct Thread {
        var offset: UInt64 = 0
        var isMain = false
        /// Started with the `codex` command, not in the app or an editor.
        var isCommand = false
        var cwd = ""
        var last: (state: Agent.State, at: Date, worked: Double, detail: String)?
        var started = Date.distantPast
    }
    private struct Meta: Decodable {
        struct Payload: Decodable {
            var cwd: String?, thread_source: String?, parent_thread_id: String?, originator: String?
        }
        var payload: Payload
    }
    private struct Turn: Decodable {
        struct Payload: Decodable { var last_agent_message: String?, duration_ms: Double? }
        var timestamp: String, payload: Payload
    }

    private var threads: [String: Thread] = [:]
    private var names: (changed: Date, byID: [String: String]) = (.distantPast, [:])

    /// Codex appends every event of a session to one file. Only turn starts and ends matter here.
    private func codex(isRunning: Bool) -> [Agent] {
        let root = home.appending(path: ".codex")
        let cutoff = Date().addingTimeInterval(-recent)
        var found: [Agent] = []
        // Newest first: each open terminal belongs to the last session that was written to from its folder.
        var terminals = running.all.filter { $0.kind == .codex }
        let all = files(root.appending(path: "sessions")).flatMap(files).flatMap(files).flatMap(files).filter { $0.pathExtension == "jsonl" }
            .compactMap { f in modified(f).map { (f, $0) } }.filter { $0.1 > cutoff }.sorted { $0.1 > $1.1 }
        for (f, changed) in all {
            guard let size = size(f) else { continue }
            let id = String(f.deletingPathExtension().lastPathComponent.suffix(36))
            var t = threads[id] ?? firstLine(f)
            if t.isMain, size != t.offset { readTurns(f, &t, size) }
            threads[id] = t
            guard t.isMain, var last = t.last else { continue }
            // A turn that never ended belongs to an app that quit.
            if last.state == .working, !(isRunning && changed.timeIntervalSinceNow > -3600), changed.timeIntervalSinceNow < -600 {
                last = (.done, changed, 0, "Stopped before it finished")
            }
            let own = t.isCommand ? terminals.firstIndex { same($0.folder, t.cwd) && changed > $0.since }.map { terminals.remove(at: $0) } : nil
            found.append(Agent(id: id, kind: .codex, title: name(id, root) ?? folder(t.cwd), folder: folder(t.cwd), state: last.state,
                               detail: last.detail, since: last.at, worked: last.worked, link: URL(string: "codex://threads/\(id)"),
                               window: own.flatMap { window($0.pid) }, terminal: own.flatMap { AgentTools.terminal(of: $0.pid) }))
        }
        return found
    }

    private func firstLine(_ f: URL) -> Thread {
        var t = Thread()
        guard let d = bytes(f, 0, 1_000_000), let end = d.firstIndex(of: 10),
              let m = try? decoder.decode(Meta.self, from: d[..<end]) else { return t }
        t.cwd = m.payload.cwd ?? ""
        t.isCommand = ["codex_cli", "codex-tui", "codex_exec"].contains { m.payload.originator?.hasPrefix($0) == true }
        // Helpers that Codex starts for itself are not sessions of yours.
        t.isMain = m.payload.parent_thread_id == nil && [nil, "user"].contains(m.payload.thread_source)
        return t
    }

    private func readTurns(_ f: URL, _ t: inout Thread, _ size: UInt64) {
        let isFirst = t.offset == 0 || size < t.offset
        // These files reach 80 MB, so on the first look search backwards from the end.
        for window: UInt64 in isFirst ? [1 << 20, 1 << 24] : [size - t.offset] {
            let from = size > window ? size - window : 0
            guard let d = bytes(f, from, size), let end = d.lastIndex(of: 10) else { return }
            t.offset = from + UInt64(end - d.startIndex) + 1
            let turns = ["task_started", "task_complete", "turn_aborted"].compactMap { kind in
                d[..<end].range(of: Data("\"type\":\"\(kind)\"".utf8), options: .backwards).map { (kind, $0.lowerBound) }
            }
            guard let (kind, at) = turns.max(by: { $0.1 < $1.1 }) else { if from == 0 { return }; continue }
            let a = d[..<at].lastIndex(of: 10).map { $0 + 1 } ?? d.startIndex, b = d[at...].firstIndex(of: 10) ?? d.endIndex
            guard let turn = try? decoder.decode(Turn.self, from: d[a..<b]) else { return }
            let when = parse(turn.timestamp) ?? .now
            let took = (turn.payload.duration_ms ?? 0) / 1000
            t.last = switch kind {
            case "task_started": (.working, when, 0, "")
            case "task_complete": (.done, when, took > 0 ? took : when.timeIntervalSince(t.last?.at ?? when), line(turn.payload.last_agent_message ?? ""))
            default: (.done, when, 0, "Stopped")
            }
            return
        }
    }

    private func name(_ id: String, _ root: URL) -> String? {
        struct Entry: Decodable { var id: String, thread_name: String }
        let f = root.appending(path: "session_index.jsonl")
        if let changed = modified(f), changed != names.changed, let d = try? Data(contentsOf: f) {
            let all = d.split(separator: 10).compactMap { try? decoder.decode(Entry.self, from: $0) }
            names = (changed, Dictionary(all.map { ($0.id, $0.thread_name) }, uniquingKeysWith: { $1 }))
        }
        return names.byID[id]
    }

    // MARK: Gemini

    private struct Chat {
        var changed = Date.distantPast
        var title: String?
        var last: (state: Agent.State, at: Date, worked: Double, detail: String)?
    }
    private var chats: [URL: Chat] = [:]

    /// Gemini CLI appends every message of a chat to one file, in a folder for each project.
    private func gemini() -> [Agent] {
        let cutoff = Date().addingTimeInterval(-recent)
        var found: [Agent] = []
        for dir in files(home.appending(path: ".gemini/tmp")) {
            let all = files(dir.appending(path: "chats")).filter { $0.lastPathComponent.hasPrefix("session-") && $0.pathExtension == "jsonl" }
                .compactMap { f in modified(f).map { (f, $0) } }.filter { $0.1 > cutoff }.sorted { $0.1 > $1.1 }
            guard !all.isEmpty else { continue }
            let root = (try? String(contentsOf: dir.appending(path: ".project_root"), encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? dir.lastPathComponent
            let process = running.all.first { $0.kind == .gemini && same($0.folder, root) }
            for (i, (f, changed)) in all.enumerated() {
                if chats[f]?.changed != changed { chats[f] = chat(f, changed, chats[f]?.title) }
                guard let c = chats[f], var last = c.last else { continue }
                // Only the newest chat can be the one in the open window.
                let isOpen = i == 0 && process.map { changed > $0.since } == true
                if last.state == .working, !isOpen { last = (.done, changed, 0, "Stopped before it finished") }
                found.append(Agent(id: f.lastPathComponent, kind: .gemini, title: c.title ?? folder(root), folder: folder(root), state: last.state, detail: last.detail,
                                   since: last.at, worked: last.worked, window: isOpen ? process.flatMap { window($0.pid) } : nil, terminal: isOpen ? process.flatMap { AgentTools.terminal(of: $0.pid) } : nil))
            }
        }
        return found
    }

    private func chat(_ f: URL, _ changed: Date, _ title: String?) -> Chat {
        var c = Chat(changed: changed, title: title)
        guard let size = size(f) else { return c }
        func lines(_ from: UInt64, _ to: UInt64) -> [[String: Any]] {
            (bytes(f, from, to) ?? Data()).split(separator: 10).compactMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        }
        func text(_ v: Any?) -> String {
            switch v {
            case let s as String: s
            case let d as [String: Any]: d["text"] as? String ?? ""
            case let a as [Any]: a.map(text).joined()
            default: ""
            }
        }
        if c.title == nil {
            c.title = lines(0, min(size, 200_000)).first { $0["type"] as? String == "user" && !text($0["content"]).isEmpty }.map { line(text($0["displayContent"] ?? $0["content"])) }
        }
        var asked: Date?
        for l in lines(size > 1 << 20 ? size - 1 << 20 : 0, size) {
            if let s = (l["$set"] as? [String: Any])?["summary"] as? String, !s.isEmpty { c.title = line(s) }
            guard let type = l["type"] as? String, let at = (l["timestamp"] as? String).flatMap(parse) else { continue }
            let said = text(l["content"])
            switch type {
            case "user": asked = at; c.last = (.working, at, 0, "")
            // With tools to run, its turn goes on. Between tools the clock keeps counting from your message.
            case "gemini" where (l["toolCalls"] as? [Any])?.isEmpty == false: c.last = (.working, asked ?? at, 0, "")
            case "gemini": c.last = (.done, at, asked.map { at.timeIntervalSince($0) } ?? 0, line(said))
            case "error": c.last = (.done, at, 0, "Stopped with an error")
            case "info" where said.localizedCaseInsensitiveContains("cancelled"): c.last = (.done, at, 0, "Stopped")
            default: break
            }
        }
        return c
    }

    // MARK: Others

    /// Agents whose files Island cannot read. That they are open, where and since when is all there is to say.
    private func others() -> [Agent] {
        running.all.compactMap { p in
            guard p.kind != .claude, p.kind != .codex else { return nil }
            if p.kind == .gemini, chats.contains(where: { $0.value.changed > p.since && $0.value.last != nil }) { return nil }
            return Agent(id: "\(p.kind.rawValue) \(p.pid)", kind: p.kind, title: p.kind.rawValue, folder: folder(p.folder), state: .open, since: p.since, window: window(p.pid), terminal: AgentTools.terminal(of: p.pid))
        }
    }

    // MARK: Helpers

    private func same(_ a: String, _ b: String) -> Bool { URL(filePath: a).resolvingSymlinksInPath().path == URL(filePath: b).resolvingSymlinksInPath().path }
    private func parse(_ s: String) -> Date? { try? Date(s, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true)) }
    private func files(_ dir: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
    }
    private func attributes(_ f: URL) -> stat? { var s = stat(); return stat(f.path, &s) == 0 ? s : nil }
    private func modified(_ f: URL) -> Date? {
        attributes(f).map { Date(timeIntervalSince1970: Double($0.st_mtimespec.tv_sec) + Double($0.st_mtimespec.tv_nsec) / 1e9) }
    }
    private func size(_ f: URL) -> UInt64? { attributes(f).map { UInt64($0.st_size) } }
    private func bytes(_ f: URL, _ from: UInt64, _ to: UInt64) -> Data? {
        guard let h = try? FileHandle(forReadingFrom: f) else { return nil }
        defer { try? h.close() }
        try? h.seek(toOffset: from)
        return try? h.read(upToCount: Int(to - from))
    }
    private func date(_ ms: Double?) -> Date { ms.map { Date(timeIntervalSince1970: $0 / 1000) } ?? .distantPast }
    private func worked(_ a: Double?, _ b: Double?) -> TimeInterval { a.flatMap { a in b.map { max(0, ($0 - a) / 1000) } } ?? 0 }
    private func folder(_ path: String) -> String { path.contains("/scratch-workspaces/") ? "No project" : (path as NSString).lastPathComponent }
    /// The first line that says something, without Markdown marks.
    private func line(_ s: String) -> String {
        let first = s.split(separator: "\n").first { $0.contains(where: \.isLetter) } ?? ""
        return String(first.replacing(#/\[([^\]]+)\]\([^)]*\)/#) { $0.1 }.replacing(#/[*`\#]+/#, with: "").trimmingCharacters(in: .whitespaces).prefix(240))
    }
}
