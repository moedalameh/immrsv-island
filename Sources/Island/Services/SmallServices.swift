// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import AppKit
import SwiftUI
import IOKit.ps
import CoreAudio
import AudioToolbox

// MARK: Timer

@MainActor @Observable
final class TimerModel {
    private(set) var total = 0.0
    private(set) var end: Date? { didSet { keep() } }
    private(set) var pausedLeft: Double? { didSet { keep() } }
    @ObservationIgnored var onFinish: (() -> Void)?
    @ObservationIgnored private var task: Task<Void, Never>?

    /// It goes on where it was after a restart. One that ended in the last hour still tells you; an older one is no news.
    init() {
        let store = UserDefaults.standard
        guard let t = store.dictionary(forKey: "timer") as? [String: Double], let all = t["total"] else { return }
        if let l = t["left"] { total = all; pausedLeft = l }
        else if let e = t["end"], e > Date().timeIntervalSince1970 - 3600 { total = all; run(until: Date(timeIntervalSince1970: e)) }
        else { store.removeObject(forKey: "timer") }
    }
    private func keep() {
        let t = ["total": total, "end": end?.timeIntervalSince1970, "left": pausedLeft].compactMapValues { $0 }
        if isActive { UserDefaults.standard.set(t, forKey: "timer") } else { UserDefaults.standard.removeObject(forKey: "timer") }
    }

    var isActive: Bool { end != nil || pausedLeft != nil }
    var isPaused: Bool { pausedLeft != nil }
    func left(at date: Date) -> Double { pausedLeft ?? max(0, end?.timeIntervalSince(date) ?? 0) }

    func start(minutes: Double) { total = minutes * 60; run(total) }
    func add(minutes: Double) {
        let l = left(at: Date()) + minutes * 60
        total = max(total, l)
        if isPaused { pausedLeft = l } else { run(l) }
    }
    func toggle() {
        if let p = pausedLeft { run(p) }
        else { pausedLeft = left(at: Date()); end = nil; task?.cancel() }
    }
    func cancel() { task?.cancel(); end = nil; pausedLeft = nil }

    private func run(_ seconds: Double) { run(until: Date().addingTimeInterval(seconds)) }
    private func run(until e: Date) {
        end = e
        pausedLeft = nil
        task?.cancel()
        task = Task { [weak self] in
            // Wall-clock deadline, so a timer that ends while the Mac sleeps still fires on wake.
            while Date() < e {
                try? await Task.sleep(for: .seconds(min(1, max(0.02, e.timeIntervalSinceNow))))
                if Task.isCancelled { return }
            }
            self?.end = nil
            self?.onFinish?()
        }
    }
}

// MARK: Power

@MainActor @Observable
final class PowerMonitor {
    private(set) var level = 100
    private(set) var isCharging = false
    private(set) var isPlugged = false
    private(set) var hasBattery = false
    private(set) var minutesLeft: Int?
    @ObservationIgnored var onPlug: ((Bool) -> Void)?
    @ObservationIgnored var onLow: ((Int) -> Void)?
    @ObservationIgnored var onFull: (() -> Void)?
    @ObservationIgnored var onChange: (() -> Void)?

    init() {
        read(notify: false)
        let me = Unmanaged.passUnretained(self).toOpaque()
        if let src = IOPSNotificationCreateRunLoopSource({ ctx in
            let me = Unmanaged<PowerMonitor>.fromOpaque(ctx!).takeUnretainedValue()
            MainActor.assumeIsolated { me.read(notify: true) }
        }, me)?.takeRetainedValue() { CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes) }
    }

    private func read(notify: Bool) {
        let blob = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let list = IOPSCopyPowerSourcesList(blob).takeRetainedValue() as [CFTypeRef]
        for s in list {
            guard let d = IOPSGetPowerSourceDescription(blob, s)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            hasBattery = true
            let new = d[kIOPSCurrentCapacityKey] as? Int ?? level
            let plugged = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            isCharging = d[kIOPSIsChargingKey] as? Bool ?? false
            let mins = d[plugged ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int ?? -1
            minutesLeft = mins > 0 ? mins : nil
            let old = level
            level = new
            if plugged != isPlugged { isPlugged = plugged; if notify { onPlug?(plugged) } }
            if notify, plugged, old < 100, new == 100 { onFull?() }
            if notify, !plugged { for mark in [20, 10, 5] where old > mark && new <= mark { onLow?(new) } }
        }
        onChange?()
    }
}

// MARK: CPU and memory, sampled only while the island is open

@MainActor @Observable
final class SystemStats {
    private(set) var cpu = 0.0
    /// The load is a difference between two readings, so the first one alone says nothing.
    private(set) var hasCPU = false
    private(set) var memory = 0.0
    @ObservationIgnored private var ticks: (busy: UInt32, total: UInt32)?
    @ObservationIgnored private var timer: Timer?

    func setActive(_ on: Bool) {
        guard on != (timer != nil) else { return }
        timer?.invalidate(); timer = nil
        guard on else { return }
        sample()
        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.sample() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        // A first reading soon after opening instead of a long blank.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in if self?.timer != nil { self?.sample() } }
    }

    private func sample() {
        var c = host_cpu_load_info()
        var n = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / 4)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        if withUnsafeMutablePointer(to: &c, { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &n) } }) == KERN_SUCCESS {
            let busy = c.cpu_ticks.0 &+ c.cpu_ticks.1 &+ c.cpu_ticks.3
            let total = busy &+ c.cpu_ticks.2
            if let t = ticks, total &- t.total > 0 { cpu = Double(busy &- t.busy) / Double(total &- t.total); if !hasCPU { hasCPU = true } }
            ticks = (busy, total)
        }
        var v = vm_statistics64()
        n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / 4)
        if withUnsafeMutablePointer(to: &v, { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(host, HOST_VM_INFO64, $0, &n) } }) == KERN_SUCCESS {
            // Same sum as Activity Monitor's "Memory Used": app memory + wired + compressed.
            let pages = Double(v.internal_page_count) - Double(v.purgeable_count) + Double(v.wire_count) + Double(v.compressor_page_count)
            memory = min(1, max(0, pages * Double(getpagesize()) / Double(ProcessInfo.processInfo.physicalMemory)))
        }
    }
}

// MARK: Audio output

@MainActor
final class AudioMonitor {
    var onDevice: ((String, String) -> Void)?
    private var device = AudioDeviceID(0)
    init() {
        var a = Self.address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.deviceChanged(notify: true) }
        }
        deviceChanged(notify: false)
    }

    private static func address(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        .init(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func get<T>(_ id: AudioObjectID, _ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, _ initial: T) -> T? {
        var a = address(s, scope), v = initial, size = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &v) { AudioObjectGetPropertyData(id, &a, 0, nil, &size, $0) } == noErr ? v : nil
    }

    private func deviceChanged(notify: Bool) {
        guard let new: AudioDeviceID = Self.get(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, 0),
              new != 0, new != device else { return }
        device = new
        guard notify else { return }
        let name = (Self.get(new, kAudioObjectPropertyName, kAudioObjectPropertyScopeGlobal, "" as CFString) ?? "Speakers" as CFString) as String
        let transport: UInt32 = Self.get(new, kAudioDevicePropertyTransportType, kAudioObjectPropertyScopeGlobal, 0) ?? 0
        let n = name.lowercased()
        let icon = n.contains("airpods pro") ? "airpods.pro" : n.contains("airpods max") ? "airpods.max" : n.contains("airpods") ? "airpods"
            : transport == kAudioDeviceTransportTypeBluetooth || n.contains("headphone") ? "headphones"
            : transport == kAudioDeviceTransportTypeBuiltIn ? "laptopcomputer" : "hifispeaker.fill"
        onDevice?(name, icon)
    }
}

// MARK: Shelf

@MainActor @Observable
final class ShelfStore {
    struct Item: Identifiable, Equatable {
        let url: URL
        let icon: NSImage
        var id: URL { url }
    }
    private(set) var items: [Item] = [] { didSet { UserDefaults.standard.set(items.map(\.url.path), forKey: "shelf") } }

    init() { items = (UserDefaults.standard.stringArray(forKey: "shelf") ?? []).map { Item(url: URL(filePath: $0), icon: NSWorkspace.shared.icon(forFile: $0)) } }

    /// Keeps references only: files stay where they are. When it is full, the ones that are there longest leave.
    func add(_ urls: [URL]) {
        for u in urls where u.isFileURL && !items.contains(where: { $0.url == u }) {
            items.append(Item(url: u, icon: NSWorkspace.shared.icon(forFile: u.path)))
        }
        if items.count > Cap.shelf { items.removeFirst(items.count - Cap.shelf) }
    }
    func remove(_ item: Item) { items.removeAll { $0 == item } }
    func clear() { items = [] }
    /// Drops files that were moved or deleted since they were added.
    func prune() { items.removeAll { !FileManager.default.fileExists(atPath: $0.url.path) } }

    func airDrop() {
        guard !items.isEmpty else { return }
        NSSharingService(named: .sendViaAirDrop)?.perform(withItems: items.map(\.url))
    }
}
