// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import AppKit
import Darwin

/// Local servers that are listening on a TCP port, with the project folder each was started from.
@MainActor @Observable
final class ServerMonitor {
    struct Server: Identifiable, Equatable {
        let pid: Int32
        let port: Int
        let name: String
        let process: String
        let host: String        // "localhost", or the one address it is bound to
        let isPublic: Bool      // reachable from other devices on the network
        let canStop: Bool
        var id: String { "\(pid):\(port)" }
        var url: URL { URL(string: "http://\(host):\(port)")! }
    }

    private(set) var servers: [Server]?
    @ObservationIgnored private var task: Task<Void, Never>?

    func watch(_ on: Bool) {
        task?.cancel(); task = nil
        guard on else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    func refresh() async {
        let out = await Shell.run("/usr/sbin/lsof", ["-nP", "-iTCP", "-sTCP:LISTEN", "-Fpcn"])
        let found = await Task.detached { Self.parse(out) }.value
        if found != servers { servers = found }
    }

    func stop(_ s: Server) {
        // The port may have changed hands since the list was drawn.
        Task {
            await refresh()
            guard s.canStop, servers?.contains(s) == true else { return }
            kill(s.pid, SIGTERM)
            try? await Task.sleep(for: .milliseconds(600))
            await refresh()
        }
    }

    /// Default ports of the Supabase CLI, which arrive through a container port forward.
    private nonisolated static let known: [Int: String] = [
        54321: "Supabase API", 54322: "Supabase Postgres", 54323: "Supabase Studio", 54324: "Supabase Mail", 54327: "Supabase Analytics",
        5432: "Postgres", 3306: "MySQL", 6379: "Redis", 27017: "MongoDB",
    ]

    private nonisolated static func parse(_ out: String) -> [Server] {
        var result: [Int: Server] = [:]
        var pid: Int32 = 0, cmd = ""
        for line in out.split(separator: "\n") {
            let v = String(line.dropFirst())
            switch line.first {
            case "p": pid = Int32(v) ?? 0
            case "c": cmd = v
            case "n":
                guard let colon = v.lastIndex(of: ":"), let port = Int(v[v.index(after: colon)...]), port >= 1024 else { continue }
                let addr = String(v[..<colon])
                let path = path(pid)
                let isForward = ["ssh", "limactl"].contains(cmd)
                if isForward && known[port] == nil && port > 49151 { continue }
                // Desktop apps are not dev servers, but macOS runs python3 from inside a Python.app.
                let isDesktopApp = path.contains(".app/Contents/") && !path.contains("/Python.app/")
                if ["/System/", "/usr/libexec/", "/usr/sbin/"].contains(where: path.hasPrefix) || isDesktopApp || cmd == "adb" { continue }
                let loopback = ["127.0.0.1", "[::1]"].contains(addr)
                let wildcard = ["*", "0.0.0.0", "[::]"].contains(addr)
                let dir = cwd(pid)
                let home = NSHomeDirectory()
                let folder = dir.hasPrefix(home + "/") ? (dir as NSString).lastPathComponent : nil
                result[port] = Server(pid: pid, port: port, name: known[port] ?? folder ?? cmd, process: isForward ? "container" : cmd,
                                      host: loopback || wildcard ? "localhost" : addr, isPublic: !loopback, canStop: !isForward)
            default: break
            }
        }
        return result.values.sorted { ($0.canStop ? 0 : 1, $0.port) < ($1.canStop ? 0 : 1, $1.port) }
    }

    private nonisolated static func path(_ pid: Int32) -> String {
        var b = [CChar](repeating: 0, count: 4096)
        return proc_pidpath(pid, &b, 4096) > 0 ? String(cString: b) : ""
    }

    private nonisolated static func cwd(_ pid: Int32) -> String {
        var i = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &i, size) == size else { return "" }
        return withUnsafePointer(to: &i.pvi_cdir.vip_path) { $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) } }
    }
}
