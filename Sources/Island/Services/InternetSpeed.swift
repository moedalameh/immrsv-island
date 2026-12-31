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
    @ObservationIgnored private var recent: [(down: Double, up: Double?)] = []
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
        ping = r.ping ?? ping
        // The middle of the last three, so that one odd check does not show.
        recent = (recent + [(r.down, r.up)]).suffix(3)
        func middle(_ v: [Double]) -> Double? { let s = v.sorted(); return s.isEmpty ? nil : s.count == 2 ? (s[0] + s[1]) / 2 : s[s.count / 2] }
        record(middle(recent.map(\.down)) ?? r.down, middle(recent.compactMap(\.up)))
    }

    /// Without an upload, the download still counts.
    private func record(_ d: Double, _ u: Double?) {
        down = d; up = u; checkedAt = .now; hasFailed = false
    }

    // MARK: The small check

    /// At most about 7 MB, on a fast line; much less on a slow one. Many lines are fast for the first megabytes after a pause,
    /// so the download goes on for 2.5 seconds, unless it is done before, and only its last part counts.
    private static func quick() async -> (down: Double, up: Double?, ping: Double?)? {
        let d = await Download.run(bytes: 5_000_000, seconds: 2.5, isQuick: true) { _ in }
        guard d > 0 else { return nil }
        let u = await Uplink.measure(most: 1_500_000, seconds: 0, total: 2_100_000) { _ in }
        return (d, u.speed, u.trip.map { $0 * 1000 })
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
                r.timeoutInterval = 10
                guard (try? await URLSession.shared.data(for: r)) != nil else { stage = .failed; return }
                best = min(best, Date().timeIntervalSince(t) * 1000)
            }
            ping = best
            stage = .down
            let d = await Download.run(bytes: 50_000_000, seconds: 6, isQuick: false) { self.down = $0 }
            guard d > 0 else { stage = .failed; return }
            down = d
            stage = .up
            let u = await Uplink.measure(most: 5_000_000, seconds: 6, total: 25_000_000) { self.up = $0 }.speed
            recent = Array(repeating: (d, u), count: 2); attempt = .now
            record(d, u)
            stage = u == nil ? .failed : .done
        }
    }

    // State is confined to the session's serial delegate queue.
    private final class Download: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        private var got: [(at: Date, total: Int)] = []
        private var lastReport = Date.distantPast
        private var done: CheckedContinuation<Double, Never>?
        private let isQuick: Bool
        private var seconds = 0.0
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
                d.seconds = seconds
                // Connecting is not part of it, but it has to end some time.
                q.schedule(after: .init(Date().addingTimeInterval(seconds + 8))) { task.cancel() }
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
            if got.isEmpty { OperationQueue.current?.schedule(after: .init(now.addingTimeInterval(seconds))) { dataTask.cancel() } }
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

/// How fast this Mac can send. It counts only what the server has confirmed: bytes that merely reached the socket buffer would make a slow line look fast.
enum Uplink {
    /// Begins with a piece that a very slow line can carry, and sends larger ones while they are over too soon to tell. Then it goes on for
    /// `seconds`. When a piece does not arrive in time, what was measured before it stands. `speed` is in Mbps, and `trip` in seconds.
    static func measure(to url: URL = URL(string: "https://speed.cloudflare.com/__up")!, most: Int, seconds: Double, total: Int, isolation: isolated (any Actor)? = #isolation, progress: (Double) -> Void) async -> (speed: Double?, trip: Double?) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10; config.timeoutIntervalForResource = 10
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        func send(_ n: Int) async -> Double? {
            let t = Date()
            guard let (_, a) = try? await session.upload(for: request, from: Data(count: n)), (a as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return Date().timeIntervalSince(t)
        }
        // The first opens the connection, the second is the round trip that every piece also has to make.
        guard await send(1) != nil, let trip = await send(1) else { return (nil, nil) }
        let end = Date().addingTimeInterval(seconds)
        var size = 20_000, all = 0, sent = 0, time = 0.0, speed: Double?
        while all < total, let took = await send(size) {
            // A round trip is never the same twice, so a piece cannot have taken no time at all.
            let carried = max(took - trip, took * 0.1)
            all += size; sent += size; time += carried
            speed = Double(sent) * 8 / time / 1e6
            if carried >= 0.3 { progress(speed!) }
            if carried < 0.8, size < most { size = min(size * 5, most); sent = 0; time = 0 } else if Date() >= end { break }
        }
        return (speed, trip)
    }
}
