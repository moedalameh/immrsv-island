// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import AppKit
import SwiftUI
import IOKit
import CoreAudio
import AudioToolbox
import CoreMediaIO
import Carbon.HIToolbox

/// Something that is plugged in or connected to this Mac.
struct Device: Equatable, Identifiable {
    enum Kind { case input, usb, display, drive }
    var kind: Kind
    var name: String
    var icon: String
    /// Of a mouse, keyboard or trackpad that tells it, in percent.
    var battery: Int?
    var id: String { "\(kind) \(name)" }
}

/// What happens on this Mac: what gets connected, the volume, the camera and microphone, the keyboard language, and what it runs short of.
/// macOS says when something changes, so between two changes this does nothing. Only storage and the batteries of a mouse or
/// keyboard are looked up, every ten minutes. None of it needs a permission, and nothing is recorded or kept.
@MainActor @Observable
final class MacMonitor {
    /// Each has its own switch in Settings.
    enum Topic { case devices, volume, recording, health, language }

    private(set) var devices: [Device] = []
    /// Free for you to use, in bytes, and all there is.
    private(set) var storage: (free: Int64, total: Int64)?
    @ObservationIgnored var onNews: ((Topic, IslandAlert) -> Void)?

    init() {
        devices = Self.find()
        watchPorts(); watchScreensAndDrives(); watchSound(); watchCameras(); watchHealth(); watchLanguage()
        let t = Timer(timeInterval: 600, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        t.tolerance = 60
        RunLoop.main.add(t, forMode: .common)
        // Low storage is worth saying once after a start.
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in self?.look() }
    }

    private func tell(_ topic: Topic, _ icon: String, _ tint: Color, _ title: String, _ value: String, for seconds: Double = 2.4, level: Double? = nil, glows: Bool = false) {
        let key = switch topic { case .devices: "device"; case .volume: "volume"; case .recording: "recording"; case .health: "health"; case .language: "language" }
        onNews?(topic, .init(icon: icon, tint: tint, title: title, value: value, level: level, duration: seconds, key: key, glows: glows))
    }

    // MARK: Devices

    @ObservationIgnored private var port: IONotificationPortRef?
    @ObservationIgnored private var rescan: Task<Void, Never>?
    /// Right after waking, everything reconnects. That is no news.
    @ObservationIgnored private var quietUntil = Date.distantPast

    private func watchPorts() {
        guard let p = IONotificationPortCreate(kIOMainPortDefault) else { return }
        port = p
        IONotificationPortSetDispatchQueue(p, .main)
        let me = Unmanaged.passUnretained(self).toOpaque()
        for type in ["IOUSBHostDevice", "IOHIDDevice"] {
            for event in [kIOFirstMatchNotification, kIOTerminatedNotification] {
                var it: io_iterator_t = 0
                IOServiceAddMatchingNotification(p, event, IOServiceMatching(type), { ctx, it in
                    MacMonitor.drain(it)
                    let me = Unmanaged<MacMonitor>.fromOpaque(ctx!).takeUnretainedValue()
                    MainActor.assumeIsolated { me.changed() }
                }, me, &it)
                // It only starts to notify once what is there already has been read.
                Self.drain(it)
            }
        }
    }
    private nonisolated static func drain(_ it: io_iterator_t) { while case let s = IOIteratorNext(it), s != 0 { IOObjectRelease(s) } }

    private func watchScreensAndDrives() {
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.changed() } }
        let n = NSWorkspace.shared.notificationCenter
        for e in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            n.addObserver(forName: e, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.changed() } }
        }
        n.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.quietUntil = .distantFuture } }
        n.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.quietUntil = .now + 12 } }
    }

    /// One thing plugged in announces itself several times, so this waits until it has settled.
    private func changed() {
        rescan?.cancel()
        rescan = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.8))
            guard !Task.isCancelled, let self else { return }
            let old = self.devices, new = Self.find()
            guard new != old else { return }
            self.devices = new
            guard Date() > self.quietUntil else { return }
            let came = new.filter { d in !old.contains { $0.id == d.id } }, left = old.filter { d in !new.contains { $0.id == d.id } }
            // A drive is news as a drive, not as the plug it came with.
            if let d = came.first(where: { $0.kind != .usb }) ?? came.first {
                self.tell(.devices, d.icon, .down, d.name, d.battery.map { "\($0)%" } ?? "Connected", for: 2.8)
            } else if let d = left.first(where: { $0.kind != .usb }) ?? left.first {
                self.tell(.devices, d.icon, .white.opacity(0.75), d.name, d.kind == .drive ? "Ejected" : "Disconnected")
            }
        }
    }

    private static func find() -> [Device] {
        var all: [Device] = []
        func add(_ d: Device) { if !d.name.isEmpty, !all.contains(where: { $0.id == d.id || $0.kind != .drive && d.kind == .usb && $0.name == d.name }) { all.append(d) } }
        func services(_ type: String, _ use: ((String) -> Any?) -> Void) {
            var it: io_iterator_t = 0
            guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(type), &it) == KERN_SUCCESS else { return }
            defer { IOObjectRelease(it) }
            while case let s = IOIteratorNext(it), s != 0 {
                use { IORegistryEntryCreateCFProperty(s, $0 as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }
                IOObjectRelease(s)
            }
        }
        var batteries: [String: Int] = [:]
        services("AppleDeviceManagementHIDEventService") { v in if let n = v("Product") as? String, let b = v("BatteryPercent") as? Int { batteries[n] = b } }
        services("IOHIDDevice") { v in
            guard (v("Transport") as? String)?.hasPrefix("Bluetooth") == true, let n = v("Product") as? String else { return }
            add(Device(kind: .input, name: n, icon: icon(n, "dot.radiowaves.left.and.right"), battery: batteries[n]))
        }
        services("IOUSBHostDevice") { v in
            // Hubs, and what a dock adds only to describe itself, are not what you plugged in.
            guard v("Built-In") as? Bool != true, ![9, 17].contains(v("bDeviceClass") as? Int ?? 0), let n = v("USB Product Name") as? String else { return }
            add(Device(kind: .usb, name: n.trimmingCharacters(in: .whitespaces), icon: icon(n, "cable.connector")))
        }
        for s in NSScreen.screens {
            guard let id = s.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID, CGDisplayIsBuiltin(id) == 0 else { continue }
            add(Device(kind: .display, name: s.localizedName, icon: "display"))
        }
        let keys: [URLResourceKey] = [.volumeIsInternalKey, .volumeIsLocalKey, .volumeIsBrowsableKey, .volumeIsRootFileSystemKey]
        for u in FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: .skipHiddenVolumes) ?? [] {
            guard let r = try? u.resourceValues(forKeys: Set(keys)), r.volumeIsRootFileSystem != true, r.volumeIsInternal != true, r.volumeIsBrowsable == true else { continue }
            add(Device(kind: .drive, name: u.lastPathComponent, icon: r.volumeIsLocal == false ? "server.rack" : "externaldrive.fill"))
        }
        return all
    }

    private static func icon(_ name: String, _ other: String) -> String {
        let n = name.lowercased()
        return n.contains("mouse") ? "magicmouse.fill" : n.contains("trackpad") ? "rectangle.and.hand.point.up.left.fill" : n.contains("keyboard") ? "keyboard.fill"
            : n.contains("iphone") ? "iphone" : n.contains("ipad") ? "ipad" : n.contains("controller") || n.contains("dualsense") || n.contains("xbox") ? "gamecontroller.fill"
            : n.contains("camera") || n.contains("webcam") ? "web.camera.fill" : n.contains("microphone") ? "mic.fill" : other
    }

    // MARK: Volume and microphone

    @ObservationIgnored private var output = AudioDeviceID(0)
    @ObservationIgnored private var volume: Float?
    @ObservationIgnored private var isMuted = false
    @ObservationIgnored private var inputs: Set<AudioDeviceID> = []
    @ObservationIgnored private var listener: AudioObjectPropertyListenerBlock?
    @ObservationIgnored private var microphone: Task<Void, Never>?
    @ObservationIgnored private var recorder: String?

    private static func address(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        .init(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static func number<T: Numeric & BitwiseCopyable>(_ id: AudioObjectID, _ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> T? {
        var a = address(s, scope), v: T = 0, size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v) == noErr ? v : nil
    }
    private static func list(_ s: AudioObjectPropertySelector) -> [AudioObjectID] {
        var a = address(s), size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        return AudioObjectGetPropertyData(system, &a, 0, nil, &size, &ids) == noErr ? ids : []
    }

    private func watchSound() {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var a = Self.address(kAudioHardwarePropertyDefaultOutputDevice), b = Self.address(kAudioHardwarePropertyDevices)
        AudioObjectAddPropertyListenerBlock(system, &a, .main) { [weak self] _, _ in MainActor.assumeIsolated { self?.followOutput() } }
        AudioObjectAddPropertyListenerBlock(system, &b, .main) { [weak self] _, _ in MainActor.assumeIsolated { self?.followInputs() } }
        followOutput(); followInputs()
    }

    private func followOutput() {
        guard let new: AudioDeviceID = Self.number(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice), new != 0, new != output else { return }
        let old = output, watched = [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute]
        if let listener { for s in watched { var a = Self.address(s, kAudioObjectPropertyScopeOutput); AudioObjectRemovePropertyListenerBlock(old, &a, .main, listener) } }
        output = new
        (volume, isMuted) = readVolume()
        let l: AudioObjectPropertyListenerBlock = { [weak self] _, _ in MainActor.assumeIsolated { self?.volumeChanged() } }
        listener = l
        for s in watched { var a = Self.address(s, kAudioObjectPropertyScopeOutput); AudioObjectAddPropertyListenerBlock(new, &a, .main, l) }
    }
    private func readVolume() -> (Float?, Bool) {
        let muted: UInt32 = Self.number(output, kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput) ?? 0
        return (Self.number(output, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput), muted != 0)
    }
    private func volumeChanged() {
        let (v, m) = readVolume()
        // One press of a key changes several values.
        guard m != isMuted || abs((v ?? 0) - (volume ?? 0)) > 0.004 else { return }
        volume = v; isMuted = m
        let l = Double(v ?? 0)
        if m || l == 0 { tell(.volume, "speaker.slash.fill", .white.opacity(0.75), "Sound off", "Muted", for: 1.6) }
        else { tell(.volume, l > 0.66 ? "speaker.wave.3.fill" : l > 0.33 ? "speaker.wave.2.fill" : "speaker.wave.1.fill", .white, "Volume", "\(Int((l * 100).rounded()))%", for: 1.6, level: l) }
    }

    private func followInputs() {
        for d in Self.list(kAudioHardwarePropertyDevices) where !inputs.contains(d) {
            var streams = Self.address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput), size: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(d, &streams, 0, nil, &size) == noErr, size > 0 else { continue }
            inputs.insert(d)
            var a = Self.address(kAudioDevicePropertyDeviceIsRunningSomewhere)
            AudioObjectAddPropertyListenerBlock(d, &a, .main) { [weak self] _, _ in MainActor.assumeIsolated { self?.microphoneChanged() } }
        }
    }
    private func microphoneChanged() {
        microphone?.cancel()
        microphone = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.6))
            guard !Task.isCancelled, let self else { return }
            let now = Self.listeningApp()
            guard (now == nil) != (self.recorder == nil) else { return }
            let was = self.recorder
            self.recorder = now
            self.tell(.recording, now == nil ? "mic.slash.fill" : "mic.fill", now == nil ? .white.opacity(0.75) : .orange, now ?? was ?? "Microphone", now == nil ? "Mic off" : "Mic on", for: 2.8)
        }
    }
    /// The app that uses the microphone. macOS itself listens now and then, for "Hey Siri" for example, which is no news.
    private static func listeningApp() -> String? {
        for p in list(kAudioHardwarePropertyProcessObjectList) {
            let isOn: UInt32 = number(p, kAudioProcessPropertyIsRunningInput) ?? 0
            guard isOn != 0, let pid: pid_t = number(p, kAudioProcessPropertyPID) else { continue }
            if let app = AgentTools.window(of: pid) { return app.deletingPathExtension().lastPathComponent }
        }
        return nil
    }

    // MARK: Camera

    @ObservationIgnored private var cameras: Set<CMIOObjectID> = []
    @ObservationIgnored private var isFilming = false

    private static func cameraAddress(_ s: Int) -> CMIOObjectPropertyAddress {
        .init(mSelector: CMIOObjectPropertySelector(s), mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal), mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }
    private func watchCameras() {
        var a = Self.cameraAddress(kCMIOHardwarePropertyDevices)
        CMIOObjectAddPropertyListenerBlock(CMIOObjectID(kCMIOObjectSystemObject), &a, .main) { [weak self] _, _ in MainActor.assumeIsolated { self?.followCameras() } }
        followCameras()
    }
    private func followCameras() {
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        var a = Self.cameraAddress(kCMIOHardwarePropertyDevices), size: UInt32 = 0, used: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(system, &a, 0, nil, &size) == 0, size > 0 else { return }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        guard CMIOObjectGetPropertyData(system, &a, 0, nil, size, &used, &ids) == 0 else { return }
        for d in ids where !cameras.contains(d) {
            cameras.insert(d)
            var r = Self.cameraAddress(kCMIODevicePropertyDeviceIsRunningSomewhere)
            CMIOObjectAddPropertyListenerBlock(d, &r, .main) { [weak self] _, _ in MainActor.assumeIsolated { self?.cameraChanged() } }
        }
    }
    private func cameraChanged() {
        let on = cameras.contains { d in
            var r = Self.cameraAddress(kCMIODevicePropertyDeviceIsRunningSomewhere), v: UInt32 = 0, used: UInt32 = 0
            return CMIOObjectGetPropertyData(d, &r, 0, nil, 4, &used, &v) == 0 && v != 0
        }
        guard on != isFilming else { return }
        isFilming = on
        tell(.recording, on ? "video.fill" : "video.slash.fill", on ? .green : .white.opacity(0.75), "Camera", on ? "On" : "Off", for: 2.8)
    }

    // MARK: Running short

    @ObservationIgnored private var pressure: DispatchSourceMemoryPressure?
    @ObservationIgnored private var wasLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @ObservationIgnored private var wasHot = false
    @ObservationIgnored private var toldMemory = Date.distantPast
    @ObservationIgnored private var toldStorage = Int64.max
    @ObservationIgnored private var toldBattery: [String: Int] = [:]

    private func watchHealth() {
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                let on = ProcessInfo.processInfo.isLowPowerModeEnabled
                guard let self, on != self.wasLowPower else { return }
                self.wasLowPower = on
                self.tell(.health, on ? "battery.50percent" : "bolt.fill", on ? .yellow : .white, "Low Power", on ? "On" : "Off")
            }
        }
        NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                let state = ProcessInfo.processInfo.thermalState, hot = state == .serious || state == .critical
                guard let self, hot != self.wasHot else { return }
                // Between hot and normal is fair: it has not cooled down yet.
                if !hot, state != .nominal { return }
                self.wasHot = hot
                self.tell(.health, hot ? "thermometer.high" : "thermometer.medium", hot ? .red : .green, hot ? "Mac is hot" : "Cooled down", hot ? "Slowing" : "Normal", for: 4, glows: hot)
            }
        }
        let m = DispatchSource.makeMemoryPressureSource(eventMask: .critical, queue: .main)
        m.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self, Date() > self.toldMemory + 1800 else { return }
                self.toldMemory = .now
                self.tell(.health, "memorychip.fill", .red, "Memory full", "Close apps", for: 4, glows: true)
            }
        }
        m.resume()
        pressure = m
    }

    /// Storage and batteries, which nobody announces. Each is said once per step down.
    func look() {
        if let r = try? URL(filePath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]),
           let free = r.volumeAvailableCapacityForImportantUsage, free > 0, let total = r.volumeTotalCapacity {
            storage = (free, Int64(total))
            let gb: Int64 = 1_000_000_000
            if free > 12 * gb { toldStorage = .max }
            if let mark = [2, 5, 10].map({ $0 * gb }).first(where: { free <= $0 }), mark < toldStorage {
                toldStorage = mark
                tell(.health, "internaldrive.fill", .orange, "Storage low", "\(max(1, free / gb)) GB left", for: 5, glows: true)
            }
        }
        let now = Self.find()
        if now.map(\.id) == devices.map(\.id), now != devices { devices = now }
        for d in now {
            guard let b = d.battery else { continue }
            if b > 25 { toldBattery[d.id] = nil }
            if let mark = [5, 10, 20].first(where: { b <= $0 }), mark < toldBattery[d.id] ?? .max {
                toldBattery[d.id] = mark
                tell(.devices, d.icon, .red, d.name, "\(b)%", for: 4, glows: true)
            }
        }
    }

    // MARK: Keyboard language

    @ObservationIgnored private var language = MacMonitor.keyboard()
    private static func keyboard() -> String {
        guard let s = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(), let p = TISGetInputSourceProperty(s, kTISPropertyLocalizedName) else { return "" }
        return Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String
    }
    private func watchLanguage() {
        DistributedNotificationCenter.default().addObserver(forName: .init(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                let new = Self.keyboard()
                guard let self, !new.isEmpty, new != self.language else { return }
                self.language = new
                self.tell(.language, "globe", .down, "Keyboard", new, for: 1.6)
            }
        }
    }
}
