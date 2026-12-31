// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import Foundation

/// What the person chose, under Settings, General and in the island's own menu.
enum PowerUse: String, CaseIterable, Identifiable {
    case automatic, normal, saving
    var id: String { rawValue }
    var title: String { switch self { case .automatic: "Automatic"; case .normal: "Normal"; case .saving: "Power saving" } }
    var icon: String { switch self { case .automatic: "wand.and.stars"; case .normal: "bolt.fill"; case .saving: "leaf.fill" } }
    var detail: String {
        switch self {
        case .automatic: "Everything on. Does less when your Mac needs it."
        case .normal: "Everything stays on, whatever your Mac is doing."
        case .saving: "Always does less. Good for a long day without a charger."
        }
    }
}

/// How much Island may use right now. When the Mac runs short of something, what is only nice to have stops first;
/// whatever you open or are waiting for keeps working.
@MainActor @Observable
final class Resources {
    enum Level: Int, Comparable {
        case full, light, minimal
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }
    static let shared = Resources()
    private(set) var level = Level.full
    /// Why it is not `full`, for Settings.
    private(set) var reason = ""

    @ObservationIgnored weak var power: PowerMonitor? { didSet { evaluate() } }
    @ObservationIgnored private var ticks: (busy: UInt32, total: UInt32)?
    @ObservationIgnored private var load = 0.0
    @ObservationIgnored private var busyFor = 0
    /// Development aid: ISLAND_RESOURCES=light or minimal holds that level.
    @ObservationIgnored private let held: Level? = ["light": .light, "minimal": .minimal, "full": .full][ProcessInfo.processInfo.environment["ISLAND_RESOURCES"] ?? ""]

    private init() {
        let t = Timer(timeInterval: 15, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.sample(); self?.evaluate() } }
        t.tolerance = 3
        RunLoop.main.add(t, forMode: .common)
        for n in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification] {
            NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.evaluate() } }
        }
        sample(); evaluate()
    }

    func evaluate() {
        let info = ProcessInfo.processInfo
        var causes: [(Level, String)] = []
        if let p = power, p.hasBattery, !p.isPlugged, p.level <= Settings.shared.savesBelow { causes.append((p.level <= 10 ? .minimal : .light, Settings.shared.savesBelow == 100 && p.level > 20 ? "your Mac is on battery" : "the battery is at \(p.level)%")) }
        if info.isLowPowerModeEnabled { causes.append((.light, "Low Power Mode is on")) }
        if info.thermalState == .critical || info.thermalState == .serious { causes.append((info.thermalState == .critical ? .minimal : .light, "your Mac is hot")) }
        let pressure = Self.memoryPressure
        if pressure >= 2 { causes.append((pressure >= 4 ? .minimal : .light, "memory is running low")) }
        if busyFor >= 2 { causes.append((.light, "the processor is busy")) }
        // The first of the strongest causes.
        let worst = causes.reduce(into: (Level.full, "")) { if $1.0 > $0.0 { $0 = $1 } }
        let now = held.map { ($0, "it is held for testing") } ?? {
            switch Settings.shared.powerUse {
            case .automatic: worst
            case .normal: (.full, "")
            // Even less when the Mac is in real trouble.
            case .saving: worst.0 == .minimal ? worst : (.light, "you chose Power saving")
            }
        }()
        if now.0 != level { level = now.0 }
        if now.1 != reason { reason = now.1 }
    }

    /// Two busy readings in a row start it, two calm ones end it, so a short burst of work changes nothing.
    private func sample() {
        var c = host_cpu_load_info()
        var n = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / 4)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        guard withUnsafeMutablePointer(to: &c, { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &n) } }) == KERN_SUCCESS else { return }
        let busy = c.cpu_ticks.0 &+ c.cpu_ticks.1 &+ c.cpu_ticks.3, total = busy &+ c.cpu_ticks.2
        defer { ticks = (busy, total) }
        guard let t = ticks, total &- t.total > 0 else { return }
        load = Double(busy &- t.busy) / Double(total &- t.total)
        if load > 0.8 { busyFor = min(3, busyFor + 1) } else if load < 0.6 { busyFor = max(0, busyFor - 1) }
    }

    /// 1 normal, 2 warning, 4 critical, as the kernel sees it.
    private static var memoryPressure: Int32 {
        var v: Int32 = 1, n = MemoryLayout<Int32>.size
        return sysctlbyname("kern.memorystatus_vm_pressure_level", &v, &n, nil, 0) == 0 ? v : 1
    }
}
