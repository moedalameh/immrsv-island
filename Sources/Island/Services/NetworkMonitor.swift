// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import Foundation
import Network
import Darwin

/// What this Mac is sending and receiving right now, from the kernel's interface counters. Costs no traffic. For how fast the connection is, see `InternetSpeed`.
@MainActor @Observable
final class NetworkMonitor {
    static let samples = 60

    struct AppUsage: Identifiable { let id: String; let down: Double; let up: Double }

    private(set) var down = 0.0
    private(set) var up = 0.0
    /// The last minute, one value a second.
    private(set) var downHistory = [Double](repeating: 0, count: samples)
    private(set) var upHistory = [Double](repeating: 0, count: samples)
    private(set) var tick = 0
    /// The connection has been checked at least once.
    private(set) var isReady = false
    /// Speeds are a difference between two readings a second apart.
    private(set) var hasSpeeds = false
    private(set) var isOnline = true
    /// A phone's hotspot, or Low Data Mode.
    private(set) var isMetered = false
    private(set) var interfaceName = "Wi-Fi"
    private(set) var localIP: String?
    private(set) var apps: [AppUsage]?

    @ObservationIgnored var onReachability: ((Bool) -> Void)?
    /// From one kind of network to another while online, and a VPN that goes on or off.
    @ObservationIgnored var onSwitch: ((String) -> Void)?
    @ObservationIgnored var onVPN: ((Bool) -> Void)?
    private(set) var hasVPN = false
    @ObservationIgnored private var last: (rx: UInt64, tx: UInt64, at: TimeInterval)?
    @ObservationIgnored private var timer: Timer?
    /// While Island checks the internet speed, its own traffic would hide what you use, so the last reading holds.
    @ObservationIgnored var isChecking = false { didSet { if isChecking { isTainted = true } } }
    @ObservationIgnored private var isTainted = false
    @ObservationIgnored private let path = NWPathMonitor()
    @ObservationIgnored private var appTask: Task<Void, Never>?

    init() {
        sample()
        tick(every: 1)

        var first = true
        path.pathUpdateHandler = { [weak self] p in
            DispatchQueue.main.async {
                guard let self else { return }
                let online = p.status == .satisfied
                let kinds = p.availableInterfaces, was = self.interfaceName, wasOnline = self.isOnline
                let vpn = kinds.contains { i in ["utun", "ipsec", "ppp"].contains { i.name.hasPrefix($0) } }
                self.interfaceName = p.usesInterfaceType(.wifi) ? "Wi-Fi" : p.usesInterfaceType(.wiredEthernet) ? "Ethernet"
                    : p.usesInterfaceType(.cellular) ? "Hotspot" : online ? kinds.contains { $0.type == .wifi } ? "Wi-Fi" : "Network" : "Offline"
                self.localIP = Self.ipAddress()
                self.isMetered = p.isExpensive || p.isConstrained
                self.isReady = true
                if online != self.isOnline || first {
                    self.isOnline = online
                    if !first || !online { self.onReachability?(online) }
                }
                if vpn != self.hasVPN {
                    self.hasVPN = vpn
                    if !first, online { self.onVPN?(vpn) }
                } else if !first, online, wasOnline, was != self.interfaceName { self.onSwitch?(self.interfaceName) }
                first = false
            }
        }
        path.start(queue: .global(qos: .utility))
    }

    /// Every second while the speeds are on screen, rarely otherwise.
    func tick(every seconds: Double) {
        guard timer?.timeInterval != seconds else { return }
        timer?.invalidate()
        let t = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.sample() } }
        t.tolerance = seconds * 0.05
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func sample() {
        let now = ProcessInfo.processInfo.systemUptime
        let c = Self.counters()
        defer { last = (c.rx, c.tx, now) }
        guard let last, now > last.at else { return }
        let dt = now - last.at
        // Counters restart when an interface reappears; a gap after sleep would read as a spike.
        let ok = dt < 12 && c.rx >= last.rx && c.tx >= last.tx
        if !isTainted {
            down = ok ? Double(c.rx - last.rx) / dt : 0
            up = ok ? Double(c.tx - last.tx) / dt : 0
        }
        // The first reading after a check still has some of it.
        isTainted = isChecking
        // A rarer reading stands for all the seconds since the last one.
        let seconds = min(Self.samples, max(1, Int(dt.rounded())))
        downHistory = (downHistory + Array(repeating: down, count: seconds)).suffix(Self.samples)
        upHistory = (upHistory + Array(repeating: up, count: seconds)).suffix(Self.samples)
        tick += 1
        if !hasSpeeds { hasSpeeds = true }
    }

    /// Sums physical interfaces (en*). VPN tunnels are skipped: their traffic already passes through these.
    private static func counters() -> (rx: UInt64, tx: UInt64) {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var len = 0
        guard sysctl(&mib, 6, nil, &len, nil, 0) == 0, len > 0 else { return (0, 0) }
        len += 1024
        let buf = UnsafeMutableRawPointer.allocate(byteCount: len, alignment: 8)
        defer { buf.deallocate() }
        guard sysctl(&mib, 6, buf, &len, nil, 0) == 0 else { return (0, 0) }
        var rx: UInt64 = 0, tx: UInt64 = 0, off = 0
        while off + MemoryLayout<if_msghdr>.size <= len {
            let h = buf.loadUnaligned(fromByteOffset: off, as: if_msghdr.self)
            guard h.ifm_msglen > 0 else { break }
            if Int32(h.ifm_type) == RTM_IFINFO2, off + MemoryLayout<if_msghdr2>.size <= len {
                let m = buf.loadUnaligned(fromByteOffset: off, as: if_msghdr2.self)
                var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                if if_indextoname(UInt32(m.ifm_index), &name) != nil, String(cString: name).hasPrefix("en") {
                    rx += m.ifm_data.ifi_ibytes
                    tx += m.ifm_data.ifi_obytes
                }
            }
            off += Int(h.ifm_msglen)
        }
        return (rx, tx)
    }

    private static func ipAddress() -> String? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0 else { return nil }
        defer { freeifaddrs(head) }
        var found: [String: String] = [:]
        var p = head
        while let i = p?.pointee {
            if let sa = i.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: i.ifa_name)
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if name.hasPrefix("en"), getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    found[name] = String(cString: host)
                }
            }
            p = i.ifa_next
        }
        return found.sorted { $0.key < $1.key }.first?.value
    }

    /// Per-app usage is only read while the Network page is on screen.
    func watchApps(_ on: Bool) {
        appTask?.cancel()
        appTask = nil
        guard on else { return }
        appTask = Task { [weak self] in
            while !Task.isCancelled {
                let out = await Shell.run("/usr/bin/nettop", ["-P", "-d", "-x", "-J", "bytes_in,bytes_out", "-L", "2", "-s", "2"])
                guard !Task.isCancelled else { return }
                self?.apps = Self.parse(out, seconds: 2)
                if Resources.shared.level > .full { try? await Task.sleep(for: .seconds(4)) }
            }
        }
    }

    private static func parse(_ out: String, seconds: Double) -> [AppUsage] {
        var blocks = 0
        var sums: [String: (Double, Double)] = [:]
        for line in out.split(separator: "\n") {
            let c = line.split(separator: ",", omittingEmptySubsequences: false)
            if line.contains("bytes_in") { blocks += 1; continue }
            // The first block is totals since boot; the second is the change since then.
            guard blocks == 2, c.count >= 4, let i = Double(c[2]), let o = Double(c[3]), i + o > 0 else { continue }
            var name = String(c[1])
            if let dot = name.lastIndex(of: ".") { name = String(name[..<dot]) }
// nettop cuts names at 15 characters, so "Google Chrome Helper" arrives as "Google Chrome H".
            if let r = name.range(of: " H(e(l(p(er.*)?)?)?)?$", options: .regularExpression) { name = String(name[..<r.lowerBound]) }
            if name.hasPrefix("com.apple.WebKi") { name = "Safari" }
            sums[name, default: (0, 0)].0 += i
            sums[name, default: (0, 0)].1 += o
        }
        return sums.map { AppUsage(id: $0.key, down: $0.value.0 / seconds, up: $0.value.1 / seconds) }
            .sorted { $0.down + $0.up > $1.down + $1.up }
            .prefix(4).map { $0 }
    }
}
