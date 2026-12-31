// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import AppKit

/// What people added to Island themselves. It lives in a folder of its own, outside the app and its source, so an update never touches it.
/// An add-on is a program, so each one is off until the person turns it on in Settings.
@MainActor @Observable
final class AddOns {
    static let shared = AddOns()
    /// `ISLAND_ADDONS` is another folder, for a test.
    static let folder = ProcessInfo.processInfo.environment["ISLAND_ADDONS"].map { URL(filePath: $0) } ?? URL.applicationSupportDirectory.appending(path: "Island/Add-ons")
    private static let own = Bundle.main.resourceURL?.appending(path: "add-ons")

    private(set) var found: [AddOn] = []
    /// By folder, what keeps an add-on from being used.
    private(set) var problems: [String: String] = [:]
    /// What went wrong the last time a program ran.
    private(set) var failures: [String: String] = [:]
    private(set) var shown: [String: AddOnContent] = [:]

    @ObservationIgnored private var loops: [String: (addOn: AddOn, task: Task<Void, Never>)] = [:]
    @ObservationIgnored private var last: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var alerted: [String: AddOnContent.Alert] = [:]
    @ObservationIgnored var post: ((AddOn, AddOnContent.Alert) -> Void)?
    /// Its tab or widget is on screen.
    @ObservationIgnored var isSeen: ((AddOn) -> Bool)?

    var active: [AddOn] { found.filter { Settings.shared.addOns.contains($0.id) } }
    var tabs: [AddOn] { active.filter { $0.tab != nil } }
    var widgets: [AddOn] { active.filter(\.hasWidget) }
    /// The first that has something to show beside the notch.
    var note: AddOnContent.Note? { active.lazy.compactMap { self.shown[$0.id]?.note }.first }
    func find(_ id: String) -> AddOn? { active.first { $0.id == id } }

    // MARK: The folder

    /// Looks what is in the folder now. Programs are read from disk at every run, so only `addon.json` needs this.
    func look() {
        let files = FileManager.default
        refreshGuide()
        var good: [AddOn] = [], bad: [String: String] = [:]
        for f in (try? files.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? [] {
            guard (try? f.resolvingSymlinksInPath().resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { continue }
            do { good.append(try AddOn(folder: f)) } catch { bad[f.lastPathComponent] = error.text }
        }
        good.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if good != found { found = good }
        if bad != problems { problems = bad }
        follow()
    }

    /// Makes the folder, with the guide for agents and an example that is off.
    func makeFolder() {
        let files = FileManager.default
        guard !files.fileExists(atPath: Self.folder.path) else { return look() }
        try? files.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        if let own = Self.own { try? files.copyItem(at: own.appending(path: "water"), to: Self.folder.appending(path: "water")) }
        look()
    }
    /// The guide belongs to Island and follows its version. Everything else in the folder is the person's.
    private func refreshGuide() {
        guard FileManager.default.fileExists(atPath: Self.folder.path), let own = Self.own, let guide = try? Data(contentsOf: own.appending(path: "AGENTS.md")) else { return }
        let to = Self.folder.appending(path: "AGENTS.md"), claude = Self.folder.appending(path: "CLAUDE.md")
        if (try? Data(contentsOf: to)) != guide { try? guide.write(to: to, options: .atomic) }
        if !FileManager.default.fileExists(atPath: claude.path) { try? Data("@AGENTS.md\n".utf8).write(to: claude) }
    }
    func showFolder() { makeFolder(); NSWorkspace.shared.open(Self.folder) }

    // MARK: Running

    /// Starts what was turned on and stops what was turned off, removed or changed.
    func follow() {
        let now = active
        for (id, loop) in loops where !now.contains(loop.addOn) {
            loop.task.cancel(); loops[id] = nil
            shown[id] = nil; failures[id] = nil; alerted[id] = nil
        }
        for a in now where loops[a.id] == nil && a.run != nil {
            loops[a.id] = (a, Task { [weak self] in
                await self?.run(a, ["start"])
                guard let every = a.every else { return }
                while !Task.isCancelled {
                    // Less often while nobody looks, and when the Mac should do less.
                    let isSeen = self?.isSeen?(a) ?? false, wait = isSeen ? every : max(5, every) * (Resources.shared.level == .full ? 1 : 3)
                    try? await Task.sleep(for: .seconds(wait), tolerance: .seconds(isSeen ? 0 : wait * 0.1))
                    if !Task.isCancelled { await self?.run(a, ["tick"]) }
                }
            })
        }
    }

    func opened(_ id: String) { if let a = find(id), a.run != nil { Task { await run(a, ["open"]) } } }
    func press(_ a: AddOn, _ action: String, _ more: String...) { Task { await run(a, ["press", action] + more) } }

    /// Runs the program once, after the run before it, and shows what it prints.
    @discardableResult
    func run(_ a: AddOn, _ arguments: [String]) async -> Data? {
        guard let command = a.command else { return nil }
        let before = last[a.id]
        var out: Data?
        let task = Task { [weak self] in
            await before?.value
            guard let self, self.active.contains(a) else { return }
            let r = await Self.launch(command.tool, command.arguments + arguments, in: a.folder)
            // Turned off in the meantime.
            guard self.active.contains(a) else { return }
            out = r.printed
            self.take(a, r)
        }
        last[a.id] = task
        await task.value
        return out
    }

    private func take(_ a: AddOn, _ r: Result) {
        var why = r.failure
        // A program with nothing new to say prints nothing, and what was there stays.
        if why == nil, !r.printed.allSatisfy({ $0 <= 32 }) {
            if let c = AddOnContent(printed: r.printed) {
                if c != shown[a.id] { shown[a.id] = c }
                // The same alert again is not news.
                if let new = c.alert, new != alerted[a.id] { post?(a, new) }
                alerted[a.id] = c.alert
            } else { why = "What it printed is not one JSON object." }
        }
        if failures[a.id] != why { failures[a.id] = why }
    }

    struct Result: Sendable { var printed = Data(); var failure: String? }
    private nonisolated static let limit = 20.0, most = 1_000_000

    /// Away from the main thread, with a time limit. A program that started another one that goes on does not hold it up.
    private nonisolated static func launch(_ tool: String, _ arguments: [String], in folder: URL) async -> Result {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .utility).async {
                let p = Process(), out = Pipe(), err = Pipe(), lock = NSLock(), ended = DispatchSemaphore(value: 0), read = DispatchGroup()
                nonisolated(unsafe) var printed = Data(), said = Data()
                p.executableURL = URL(filePath: tool); p.arguments = arguments; p.currentDirectoryURL = folder
                p.standardInput = FileHandle.nullDevice; p.standardOutput = out; p.standardError = err
                var env = ProcessInfo.processInfo.environment
                // An app is started without the places where people install their tools.
                env["PATH"] = ["/opt/homebrew/bin", "/usr/local/bin", NSHomeDirectory() + "/.local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"].joined(separator: ":")
                env["LANG"] = env["LANG"] ?? "en_US.UTF-8"
                p.environment = env
                p.terminationHandler = { _ in ended.signal() }
                for (pipe, isOut) in [(out, true), (err, false)] {
                    read.enter()
                    pipe.fileHandleForReading.readabilityHandler = { h in
                        let d = h.availableData
                        if d.isEmpty { h.readabilityHandler = nil; read.leave(); return }
                        lock.withLock { if isOut { if printed.count < most { printed += d } } else if said.count < 20_000 { said += d } }
                    }
                }
                do { try p.run() } catch {
                    for h in [out, err] { h.fileHandleForReading.readabilityHandler = nil }
                    return cont.resume(returning: Result(failure: "Its program could not be started: \(error.localizedDescription)"))
                }
                var isLate = false
                if ended.wait(timeout: .now() + limit) == .timedOut {
                    isLate = true; p.terminate()
                    if ended.wait(timeout: .now() + 1) == .timedOut { kill(p.processIdentifier, SIGKILL); ended.wait() }
                }
                _ = read.wait(timeout: .now() + 0.5)
                for h in [out, err] { h.fileHandleForReading.readabilityHandler = nil }
                let r = lock.withLock { () -> Result in
                    let last = String(decoding: said, as: UTF8.self).split(separator: "\n").last.map { String($0.prefix(160)) }
                    if isLate { return Result(failure: "Its program took longer than \(Int(limit)) seconds and was stopped.") }
                    if p.terminationStatus != 0 { return Result(failure: "Its program stopped with an error" + (last.map { ": \($0)" } ?? " (\(p.terminationStatus)).")) }
                    return Result(printed: printed)
                }
                cont.resume(returning: r)
            }
        }
    }

    // MARK: Asking an agent

    static let prompt = """
    Make an add-on for Island, the app in my MacBook's notch. Add-ons live in “\(folder.path)”. \
    Read AGENTS.md there first and keep to it. Do not change Island itself: an update would undo that. What I want:
    """
}
