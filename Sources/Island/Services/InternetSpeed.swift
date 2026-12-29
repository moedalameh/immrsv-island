// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import CoreGraphics
import Foundation

/// How fast the internet connection is, measured against Cloudflare: a small check every minute while
/// the speed is on screen and every 10 minutes otherwise, and a thorough test when asked.
/// All speeds are in Mbps.
@MainActor @Observable
final class InternetSpeed {
    enum Stage { case idle, ping, down, up, done, failed }
    private(set) var down: Double?
    private(set) var up: Double?
    private(set) var ping: Double?
    private(set) var checkedAt: Date?
    /// Of the thorough test.
    private(set) var stage = Stage.idle
    private(set) var isChecking = false
    /// The last attempt got no answer.
    private(set) var hasFailed = false

    var isRunning: Bool { [.ping, .down, .up].contains(stage) }
    /// A first number is on its way.
    var isWaiting: Bool { down == nil && !hasFailed && (isRunning || !network.isReady || canCheck) }
    private var canCheck: Bool { Settings.shared.checksSpeed && network.isOnline && !network.isMetered }

    @ObservationIgnored private let network: NetworkMonitor
    @ObservationIgnored private var recent: [(down: Double, up: Double)] = []
    @ObservationIgnored private var attempt = Date.distantPast
    @ObservationIgnored private var skipped = 0
    @ObservationIgnored private var watchers: Set<String> = []
    @ObservationIgnored private var place = ""

    init(network: NetworkMonitor) {
        self.network = network
        Task { [weak self] in
            // The network is not known yet right after launch.
            try? await Task.sleep(for: .seconds(2))
            while !Task.isCancelled {
                await self?.checkIfDue()
                try? await Task.sleep(for: .seconds(5), tolerance: .seconds(1))
            }
        }
    }

    /// A view that shows the speed came into view or left it.
    func watch(_ id: String, _ on: Bool) {
        if on { watchers.insert(id); Task { await checkIfDue() } } else { watchers.remove(id) }
    }

    /// Turned off: nothing it measured stays.
    func forget() {
        guard !isRunning else { return }
        recent = []; attempt = .distantPast; down = nil; up = nil; ping = nil; checkedAt = nil; hasFailed = false
    }

    private func checkIfDue() async {
        guard network.isReady, !isRunning, !isChecking else { return }
        // Another network has another speed, and none has no speed.
        let here = network.isOnline ? network.interfaceName + (network.localIP ?? "") : ""
        if here != place { place = here; recent = []; attempt = .distantPast; down = nil; up = nil; ping = nil; checkedAt = nil; hasFailed = false }
        guard canCheck else { return }
        let level = Resources.shared.level, isWatched = !watchers.isEmpty
        guard Date().timeIntervalSince(attempt) >= (isWatched ? 57 : 597) else { return }
        if !isWatched {
            // Nobody would see it: you are away, or the Mac has nothing to spare.
            let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
            guard idle < 300, level < .minimal else { return }
        }
        attempt = .now
        // A busy line would measure only what is left of it, and be slowed down by the check.
        if let down, network.down * 8 / 1e6 > down * 0.5, skipped < 4 { skipped += 1; return }
        skipped = 0
        isChecking = true; network.isChecking = true
        let r = await Self.quick()
        isChecking = false; network.isChecking = false
        guard !isRunning, Settings.shared.checksSpeed else { return }
        guard let r else { hasFailed = true; return }
        ping = r.ping
        // The middle of the last three, so that one odd check does not show.
        recent = (recent + [(r.down, r.up)]).suffix(3)
        func middle(_ v: [Double]) -> Double { let s = v.sorted(); return s.count == 2 ? (s[0] + s[1]) / 2 : s[s.count / 2] }
        record(middle(recent.map(\.down)), middle(recent.map(\.up)))
    }

    private func record(_ d: Double, _ u: Double) {
        down = d; up = u; checkedAt = .now; hasFailed = false
    }

    // MARK: The small check

    /// At most about 7 MB, on a fast line; much less on a slow one. Many lines are fast for the first megabytes after a pause,
    /// so the download goes on for 2.5 seconds, unless it is done before, and only its last part counts.
    private static func quick() async -> (down: Double, up: Double, ping: Double)? {
        let d = await Download.run(bytes: 5_000_000, seconds: 2.5, isQuick: true) { _ in }
        guard d > 0 else { return nil }
        let s = URLSession(configuration: .ephemeral)
        defer { s.invalidateAndCancel() }
        var r = URLRequest(url: URL(string: "https://speed.cloudflare.com/__up")!)
        r.httpMethod = "POST"; r.timeoutInterval = 8
        func send(_ n: Int) async -> Double? {
            let t = Date()
            guard let (_, a) = try? await s.upload(for: r, from: Data(count: n)), (a as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return Date().timeIntervalSince(t)
        }
        // The first opens the connection, the second is the round trip that the third also has to make.
        guard await send(1) != nil, let trip = await send(1) else { return nil }
        var bytes = 400_000
        guard var took = await send(bytes) else { return nil }
        // Too short to tell on a fast line.
        if took < 0.5 { bytes = 1_500_000; guard let t = await send(bytes) else { return nil }; took = t }
        return (d, Double(bytes) * 8 / max(0.005, took - trip) / 1e6, trip * 1000)
    }

    // MARK: The thorough test

    func test() {
        guard !isRunning else { return }
        stage = .ping
        Task {
            var best = Double.infinity
            for _ in 0..<4 {
                let t = Date()
                var r = URLRequest(url: URL(string: "https://speed.cloudflare.com/__down?bytes=0")!)
                r.timeoutInterval = 5
                guard (try? await URLSession.shared.data(for: r)) != nil else { stage = .failed; return }
                best = min(best, Date().timeIntervalSince(t) * 1000)
            }
            ping = best
            stage = .down
            let d = await Download.run(bytes: 50_000_000, seconds: 6, isQuick: false) { self.down = $0 }
            guard d > 0 else { stage = .failed; return }
            down = d
            stage = .up
            let u = await Self.upload { self.up = $0 }
            guard u > 0 else { stage = .failed; return }
            recent = Array(repeating: (d, u), count: 2); attempt = .now
            record(d, u)
            stage = .done
        }
    }

    /// Sends chunks one after another and counts only those the server has confirmed. Bytes that merely
    /// reached the socket buffer would make a slow uplink look fast.
    private static func upload(progress: (Double) -> Void) async -> Double {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 10
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: URL(string: "https://speed.cloudflare.com/__up")!)
        request.httpMethod = "POST"
        var size = 250_000, sent = 0, speed = 0.0
        var start: Date?
        let deadline = Date().addingTimeInterval(6)
        while Date() < deadline, sent < 25_000_000 {
            let began = Date()
            guard let (_, r) = try? await session.upload(for: request, from: Data(count: size)),
                  (r as? HTTPURLResponse)?.statusCode == 200 else { break }
            let now = Date()
            // The first chunk only opens the connection.
            guard let start else { start = now; continue }
            sent += size
            speed = Double(sent) * 8 / now.timeIntervalSince(start) / 1e6
            progress(speed)
            if now.timeIntervalSince(began) < 0.7 { size = min(size * 2, 5_000_000) }
        }
        return speed
    }

    // State is confined to the session's serial delegate queue.
    private final class Download: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        private var got: [(at: Date, total: Int)] = []
        private var lastReport = Date.distantPast
        private var done: CheckedContinuation<Double, Never>?
        private let isQuick: Bool
        private let progress: @MainActor (Double) -> Void
        init(_ quick: Bool, _ p: @escaping @MainActor (Double) -> Void) { isQuick = quick; progress = p }

        /// Cut off after `seconds`, so slow links do not wait for the whole payload.
        static func run(bytes: Int, seconds: Double, isQuick: Bool, progress: @escaping @MainActor (Double) -> Void) async -> Double {
            let d = Download(isQuick, progress)
            let q = OperationQueue(); q.maxConcurrentOperationCount = 1
            let s = URLSession(configuration: .ephemeral, delegate: d, delegateQueue: q)
            defer { s.invalidateAndCancel() }
            return await withCheckedContinuation { c in
                d.done = c
                let task = s.dataTask(with: URL(string: "https://speed.cloudflare.com/__down?bytes=\(bytes)")!)
                task.resume()
                // Connecting is not part of it.
                q.schedule(after: .init(Date().addingTimeInterval(seconds + (isQuick ? 0.4 : 0)))) { task.cancel() }
            }
        }

        private func mbps(settled isSettled: Bool) -> Double {
            guard let a = got.first, let z = got.last, z.at > a.at else { return 0 }
            let settled = a.at.addingTimeInterval(z.at.timeIntervalSince(a.at) * 0.55)
            let from = isSettled ? got.last { $0.at <= settled } ?? a : a
            return Double(z.total - from.total) * 8 / max(0.005, z.at.timeIntervalSince(from.at)) / 1e6
        }
        func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive r: URLResponse) async -> URLSession.ResponseDisposition {
            (r as? HTTPURLResponse)?.statusCode == 200 ? .allow : .cancel
        }
        func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            let now = Date()
            got.append((now, (got.last?.total ?? 0) + data.count))
            guard !isQuick, now.timeIntervalSince(got[0].at) > 0.2, now.timeIntervalSince(lastReport) > 0.1 else { return }
            lastReport = now
            let v = mbps(settled: false)
            Task { @MainActor in progress(v) }
        }
        func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            done?.resume(returning: mbps(settled: true)); done = nil
        }
    }
}
