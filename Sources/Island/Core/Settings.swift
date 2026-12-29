// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import Foundation
import ServiceManagement

@MainActor @Observable
final class Settings {
    static let shared = Settings()
    @ObservationIgnored private let store = UserDefaults.standard

    var openOnHover: Bool { didSet { store.set(openOnHover, forKey: "openOnHover") } }
    var showSpeeds: Bool { didSet { store.set(showSpeeds, forKey: "showSpeeds") } }
    var useBits: Bool { didSet { store.set(useBits, forKey: "useBits") } }
    var clipboardEnabled: Bool { didSet { store.set(clipboardEnabled, forKey: "clipboardEnabled") } }
    var copyAlerts: Bool { didSet { store.set(copyAlerts, forKey: "copyAlerts") } }
    var trackAlerts: Bool { didSet { store.set(trackAlerts, forKey: "trackAlerts") } }
    var showAgents: Bool { didSet { store.set(showAgents, forKey: "showAgents") } }
    var agentAlerts: Bool { didSet { store.set(agentAlerts, forKey: "agentAlerts") } }
    /// Light around the notch when something happens.
    var edgeLight: Bool { didSet { store.set(edgeLight, forKey: "edgeLight") } }
    var pet: PetKind? { didSet { store.set(pet?.rawValue ?? "", forKey: "pet"); PetMind.shared.settingsChanged() } }
    /// Names you gave your pets. One that is missing or empty has its own name.
    var petNames: [String: String] { didSet { store.set(petNames, forKey: "petNames") } }
    var petReminders: Bool { didSet { store.set(petReminders, forKey: "petReminders") } }
    var petByNotch: Bool { didSet { store.set(petByNotch, forKey: "petByNotch") } }
    var holidays: Set<Holiday> { didSet { store.set(holidays.map(\.rawValue).sorted(), forKey: "holidays") } }
    var home: HomeLayout { didSet { store.set(home.stored, forKey: "homeWidgets"); PetMind.shared.settingsChanged() } }
    /// Do less while the Mac is short on battery, memory or processor time.
    var savesResources: Bool { didSet { store.set(savesResources, forKey: "savesResources"); Resources.shared.evaluate() } }
    /// Measure the internet speed now and then, without being asked.
    var checksSpeed: Bool { didSet { store.set(checksSpeed, forKey: "checksSpeed") } }
    /// Island has shown who made it.
    var hasSeenIntro: Bool { didSet { store.set(hasSeenIntro, forKey: "hasSeenIntro") } }
    var haptics: Bool { didSet { store.set(haptics, forKey: "haptics") } }

    private init() {
        store.register(defaults: [
            "openOnHover": true, "showSpeeds": true, "useBits": false, "clipboardEnabled": true,
            "copyAlerts": true, "trackAlerts": true, "haptics": true, "showAgents": true, "agentAlerts": true,
            "edgeLight": true, "pet": "", "petByNotch": true, "petReminders": true, "savesResources": true, "checksSpeed": true, "holidays": Holiday.allCases.map(\.rawValue),
            "homeWidgets": HomeWidget.standard.map(\.rawValue),
        ])
        openOnHover = store.bool(forKey: "openOnHover")
        showSpeeds = store.bool(forKey: "showSpeeds")
        useBits = store.bool(forKey: "useBits")
        clipboardEnabled = store.bool(forKey: "clipboardEnabled")
        copyAlerts = store.bool(forKey: "copyAlerts")
        trackAlerts = store.bool(forKey: "trackAlerts")
        haptics = store.bool(forKey: "haptics")
        savesResources = store.bool(forKey: "savesResources")
        checksSpeed = store.bool(forKey: "checksSpeed")
        hasSeenIntro = store.bool(forKey: "hasSeenIntro")
        showAgents = store.bool(forKey: "showAgents")
        agentAlerts = store.bool(forKey: "agentAlerts")
        edgeLight = store.bool(forKey: "edgeLight")
        pet = PetKind(rawValue: store.string(forKey: "pet") ?? "")
        petByNotch = store.bool(forKey: "petByNotch")
        petNames = store.dictionary(forKey: "petNames") as? [String: String] ?? [:]
        petReminders = store.bool(forKey: "petReminders")
        holidays = Set((store.stringArray(forKey: "holidays") ?? []).compactMap(Holiday.init))
        home = HomeLayout(stored: store.stringArray(forKey: "homeWidgets") ?? [])
        launchAtLogin = Self.opensAtLogin
    }

    /// macOS keeps one login record for all copies of Island, and even asking for its status moves the record to
    /// the copy that asks. So a test build never asks: when its folder is gone, nothing would open at login.
    private static let isInstalled: Bool = {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        let places = [home + "/Applications/Island.app", "/Applications/Island.app"]
        let here = Bundle.main.bundleURL.resolvingSymlinksInPath().path
        return places.contains { URL(filePath: $0).resolvingSymlinksInPath().path == here }
    }()
    private static var opensAtLogin: Bool { isInstalled && SMAppService.mainApp.status == .enabled }

    private(set) var launchAtLogin: Bool
    private(set) var launchError: String?

    /// On from the first launch of an installed Island. After that the switch is yours.
    func enableLaunchAtLoginOnce() {
        guard Self.isInstalled, !store.bool(forKey: "didEnableLogin") else { return }
        setLaunchAtLogin(true)
        if launchError == nil { store.set(true, forKey: "didEnableLogin") }
    }

    func setLaunchAtLogin(_ on: Bool) {
        launchError = nil
        guard Self.isInstalled else { launchError = "Only the Island in your Applications folder can open at login."; return }
        do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
        catch { launchError = error.localizedDescription }
        launchAtLogin = Self.opensAtLogin
    }
}
