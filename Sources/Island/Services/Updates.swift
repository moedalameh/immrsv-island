// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import AppKit

/// Asks GitHub once a day which version of Island is newest, and installs it when you press Update, never by itself.
/// The question is one small file, the Info.plist of the newest release. It says nothing about you or this Mac, but GitHub sees your IP address.
@MainActor @Observable
final class Updates {
    static let shared = Updates()
    static let page = URL(string: "https://github.com/moedalameh/immrsv-island/releases/latest")!
    /// A test can point `ISLAND_UPDATES` at a folder with the files of a release (`scripts/release.sh`).
    private static let test = ProcessInfo.processInfo.environment["ISLAND_UPDATES"].map { URL(filePath: $0) }
    private static let files = test ?? page.appending(path: "download")
    private static let plist = files.appending(path: "Info.plist"), zip = files.appending(path: "Island.zip")

    enum Stage: Equatable { case idle, checking, installing, failed(String) }
    private(set) var stage = Stage.idle
    private(set) var checkedAt: Date?
    private var newest: Release?
    let current = Release(Bundle.main.infoDictionary ?? [:]) ?? Release(version: "1.0", build: 0)

    /// A newer version than this one, if there is one.
    var available: Release? { newest.flatMap { $0.build > current.build ? $0 : nil } }
    var isInstalling: Bool { stage == .installing }

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let store = UserDefaults.standard

    private init() {
        checkedAt = store.object(forKey: "updateCheckedAt") as? Date
        newest = store.data(forKey: "updateFound").flatMap { try? JSONDecoder().decode(Release.self, from: $0) }
    }

    /// Off, it asks nothing and forgets what it found.
    func watch(_ on: Bool) {
        guard on != (task != nil) else { return }
        task?.cancel(); task = nil
        guard on else { remember(nil, at: nil); if stage == .checking { stage = .idle }; return }
        task = Task { [weak self] in
            // The network is not up yet right after login.
            try? await Task.sleep(for: .seconds(Self.test == nil ? 20 : 1))
            while !Task.isCancelled {
                if let self, Release.isDue(last: self.checkedAt) { await self.check() }
                // Without an answer it tries again, which only happens while this Mac is offline.
                try? await Task.sleep(for: .seconds(3600), tolerance: .seconds(300))
            }
        }
    }

    func check() async {
        guard stage != .checking, stage != .installing else { return }
        stage = .checking
        let found = await Self.ask()
        guard stage == .checking else { return }
        stage = .idle
        if let found { remember(found, at: .now) }
    }

    private func remember(_ r: Release?, at: Date?) {
        newest = r; checkedAt = at
        store.set(r.flatMap { try? JSONEncoder().encode($0) }, forKey: "updateFound")
        store.set(at, forKey: "updateCheckedAt")
    }

    private nonisolated static func ask() async -> Release? {
        var r = URLRequest(url: await plist, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        // The usual name has the version of macOS in it, which GitHub does not need to know.
        r.setValue("Island", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (d, answer) = try? await session.data(for: r), (answer as? HTTPURLResponse)?.statusCode ?? 200 == 200, d.count < 100_000 else { return nil }
        return Release(plist: d)
    }

    // MARK: Installing

    /// Where this copy is. macOS runs an app that was never moved out of Downloads or the disk image from a hidden place that nobody can write to.
    private static let bundle = Bundle.main.bundleURL.resolvingSymlinksInPath()

    /// Downloads the new app, checks it, puts it in the place of this one and starts it. If anything goes wrong, this copy stays as it is.
    func install() {
        guard let new = available, !isInstalling else { return }
        guard FileManager.default.isWritableFile(atPath: Self.bundle.deletingLastPathComponent().path), !Self.bundle.path.contains("/AppTranslocation/"), !Self.bundle.path.hasPrefix("/Volumes/") else {
            NSWorkspace.shared.open(Self.page); return
        }
        guard !Self.isChanged || Self.mayReplace(new) else { return }
        stage = .installing
        let at = Self.bundle, from = Self.zip
        Task {
            do {
                try await Task.detached { try await Self.replace(at, with: from, build: new.build) }.value
                Self.restart(at)
            } catch {
                stage = .failed((error as? Failure)?.text ?? "The update could not be installed: \(error.localizedDescription)")
            }
        }
    }

    /// This copy was built from code that someone changed (`scripts/is-changed.sh`). The update is the official Island, without that.
    static let isChanged = Bundle.main.object(forInfoDictionaryKey: "IslandChanged") as? Bool ?? false
    private static func mayReplace(_ new: Release) -> Bool {
        let a = NSAlert()
        a.messageText = "Your changes to Island's code are not in this update"
        a.informativeText = "Island \(new.version) would replace the one you built. Your add-ons, settings and pets stay, and so does your copy of the code. To keep the changes, get the new code there and run ./setup.sh again, or move them to an add-on."
        a.addButton(withTitle: "Keep Mine"); a.addButton(withTitle: "Replace It")
        NSApp.activate()
        return a.runModal() == .alertSecondButtonReturn
    }

    private struct Failure: Error { let text: String; init(_ t: String) { text = t } }

    private nonisolated static func replace(_ old: URL, with zip: URL, build: Int) async throws {
        let files = FileManager.default
        var r = URLRequest(url: zip, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        r.setValue("Island", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (file, answer) = try? await session.download(for: r), (answer as? HTTPURLResponse)?.statusCode ?? 200 == 200 else { throw Failure("GitHub could not be reached. Check your internet connection.") }
        // On the same disk as the app, so that putting it in place is one step.
        let room = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: old, create: true)
        defer { try? files.removeItem(at: room); try? files.removeItem(at: file) }
        guard run("/usr/bin/ditto", "-x", "-k", file.path, room.path).ok else { throw Failure("The download is damaged. Try again.") }
        let new = room.appending(path: "Island.app")
        // Only a whole and newer Island, and from the same developer if this one has a developer's signature.
        guard let info = NSDictionary(contentsOf: new.appending(path: "Contents/Info.plist")) as? [String: Any], info["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
              let its = Release(info), its.build >= build, run("/usr/bin/codesign", "--verify", "--strict", "--deep", new.path).ok else { throw Failure("The download is not the version that was expected. Try again later.") }
        let team = developer(old)
        guard team == nil || team == developer(new) else { throw Failure("This copy is signed with a certificate that the new version does not have. Update it the way you installed it, or get the new one from the website.") }
        // Without what macOS noted on the old one, such as that it came from the internet, or it would ask about the new one again.
        do { _ = try files.replaceItemAt(old, withItemAt: new, options: .usingNewMetadataOnly) }
        catch { throw Failure("macOS did not let Island replace itself. Get the new version from the website instead.") }
    }

    /// Who signed an app, if it was a developer known to Apple.
    private nonisolated static func developer(_ app: URL) -> String? {
        run("/usr/bin/codesign", "-dvv", app.path).said.split(separator: "\n").first { $0.hasPrefix("TeamIdentifier=") }.map { String($0.dropFirst(15)) }.flatMap { $0 == "not set" ? nil : $0 }
    }
    private nonisolated static func run(_ tool: String, _ arguments: String...) -> (ok: Bool, said: String) {
        let p = Process(), out = Pipe()
        p.executableURL = URL(filePath: tool); p.arguments = arguments; p.standardOutput = out; p.standardError = out; p.standardInput = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return (false, "") }
        let said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        return (p.terminationStatus == 0, said)
    }

    /// Something else has to start the new copy, once this one has ended.
    private static func restart(_ app: URL) {
        let p = Process()
        p.executableURL = URL(filePath: "/bin/sh")
        p.arguments = ["-c", "while kill -0 $1 2>/dev/null; do sleep 0.2; done; /usr/bin/open -g \"$2\"", "island-update", String(ProcessInfo.processInfo.processIdentifier), app.path]
        do { try p.run() } catch { shared.stage = .failed("The update is installed. Quit Island and open it again."); return }
        NSApp.terminate(nil)
    }
}
