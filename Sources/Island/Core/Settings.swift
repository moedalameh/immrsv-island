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
    /// Read what Claude and Codex keep on this Mac. Off until you say so, like the clipboard, music and speed checks (`Permission`).
    var watchesAgents: Bool { didSet { store.set(watchesAgents, forKey: "watchesAgents") } }
    /// Ask Claude's own command how much of the plan is used. Comes with `watchesAgents` when you turn that on, and goes off by itself.
    var asksUsage: Bool { didSet { store.set(asksUsage, forKey: "asksUsage") } }
    var showsMusic: Bool { didSet { store.set(showsMusic, forKey: "showsMusic") } }
    /// Clipboard history is still there after Island quits. Without it, it is in memory only.
    var keepsClipboard: Bool { didSet { store.set(keepsClipboard, forKey: "keepsClipboard") } }
    var clipboardEnabled: Bool { didSet { store.set(clipboardEnabled, forKey: "clipboardEnabled") } }
    var copyAlerts: Bool { didSet { store.set(copyAlerts, forKey: "copyAlerts") } }
    var trackAlerts: Bool { didSet { store.set(trackAlerts, forKey: "trackAlerts") } }
    var powerAlerts: Bool { didSet { store.set(powerAlerts, forKey: "powerAlerts") } }
    var networkAlerts: Bool { didSet { store.set(networkAlerts, forKey: "networkAlerts") } }
    var audioAlerts: Bool { didSet { store.set(audioAlerts, forKey: "audioAlerts") } }
    /// A mouse, a keyboard, a display, a drive or anything on USB, and when one of them runs low.
    var deviceAlerts: Bool { didSet { store.set(deviceAlerts, forKey: "deviceAlerts") } }
    var volumeAlerts: Bool { didSet { store.set(volumeAlerts, forKey: "volumeAlerts") } }
    /// The camera or the microphone goes on or off. Only that it does: Island never uses either.
    var recordingAlerts: Bool { didSet { store.set(recordingAlerts, forKey: "recordingAlerts") } }
    /// Storage, memory, heat and Low Power Mode.
    var healthAlerts: Bool { didSet { store.set(healthAlerts, forKey: "healthAlerts") } }
    var languageAlerts: Bool { didSet { store.set(languageAlerts, forKey: "languageAlerts") } }
    var usesShortcuts: Bool { didSet { store.set(usesShortcuts, forKey: "usesShortcuts") } }
    /// Dragging a file to the notch opens the shelf.
    var shelfOnDrag: Bool { didSet { store.set(shelfOnDrag, forKey: "shelfOnDrag") } }
    /// Look for dev servers, while their page is open.
    var listsServers: Bool { didSet { store.set(listsServers, forKey: "listsServers") } }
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
    /// How much Island may do: as the Mac allows, always everything, or always less.
    var powerUse: PowerUse { didSet { store.set(powerUse.rawValue, forKey: "powerUse"); Resources.shared.evaluate() } }
    /// On battery, Automatic does less from this percentage down. 100 is whenever it is not plugged in.
    var savesBelow: Int { didSet { store.set(savesBelow, forKey: "savesBelow"); Resources.shared.evaluate() } }
    /// Measure the internet speed now and then, without being asked.
    var checksSpeed: Bool { didSet { store.set(checksSpeed, forKey: "checksSpeed") } }
    /// Ask GitHub once a day whether there is a newer Island. On by default; the welcome, Settings and the README say so.
    var checksUpdates: Bool { didSet { store.set(checksUpdates, forKey: "checksUpdates") } }
    /// The add-ons you turned on, by their folder.
    var addOns: [String] { didSet { store.set(addOns, forKey: "addOns"); AddOns.shared.follow() } }
    /// You have been asked what Island may do.
    var hasChosen: Bool { didSet { store.set(hasChosen, forKey: "hasChosen") } }
    /// Island has shown who made it.
    var hasSeenIntro: Bool { didSet { store.set(hasSeenIntro, forKey: "hasSeenIntro") } }
    var haptics: Bool { didSet { store.set(haptics, forKey: "haptics") } }

    private init() {
        store.register(defaults: [
            // Never on without asking. tests/run.sh checks this.
            "watchesAgents": false, "asksUsage": false, "clipboardEnabled": false, "showsMusic": false, "checksSpeed": false, "hasChosen": false, "addOns": [String](), "keepsClipboard": true,
            "powerAlerts": true, "networkAlerts": true, "audioAlerts": true, "deviceAlerts": true, "volumeAlerts": true, "recordingAlerts": true, "healthAlerts": true, "languageAlerts": true, "usesShortcuts": true, "shelfOnDrag": true, "listsServers": true,
            "openOnHover": true, "showSpeeds": true, "useBits": false,
            "copyAlerts": true, "trackAlerts": true, "haptics": true, "showAgents": true, "agentAlerts": true,
            "edgeLight": true, "pet": "", "petByNotch": true, "petReminders": true, "savesBelow": 20, "checksUpdates": true, "holidays": Holiday.allCases.map(\.rawValue),
            "homeWidgets": HomeWidget.standard.map(\.rawValue),
        ])
        openOnHover = store.bool(forKey: "openOnHover")
        showSpeeds = store.bool(forKey: "showSpeeds")
        useBits = store.bool(forKey: "useBits")
        clipboardEnabled = store.bool(forKey: "clipboardEnabled")
        keepsClipboard = store.bool(forKey: "keepsClipboard")
        watchesAgents = store.bool(forKey: "watchesAgents")
        asksUsage = store.bool(forKey: "asksUsage")
        showsMusic = store.bool(forKey: "showsMusic")
        powerAlerts = store.bool(forKey: "powerAlerts")
        networkAlerts = store.bool(forKey: "networkAlerts")
        audioAlerts = store.bool(forKey: "audioAlerts")
        deviceAlerts = store.bool(forKey: "deviceAlerts")
        volumeAlerts = store.bool(forKey: "volumeAlerts")
        recordingAlerts = store.bool(forKey: "recordingAlerts")
        healthAlerts = store.bool(forKey: "healthAlerts")
        languageAlerts = store.bool(forKey: "languageAlerts")
        usesShortcuts = store.bool(forKey: "usesShortcuts")
        shelfOnDrag = store.bool(forKey: "shelfOnDrag")
        listsServers = store.bool(forKey: "listsServers")
        hasChosen = store.bool(forKey: "hasChosen")
        copyAlerts = store.bool(forKey: "copyAlerts")
        trackAlerts = store.bool(forKey: "trackAlerts")
        haptics = store.bool(forKey: "haptics")
        // Until 1.0 this was one switch, and off meant what Normal is now.
        powerUse = PowerUse(rawValue: store.string(forKey: "powerUse") ?? "") ?? (store.object(forKey: "savesResources") as? Bool == false ? .normal : .automatic)
        savesBelow = store.integer(forKey: "savesBelow")
        checksSpeed = store.bool(forKey: "checksSpeed")
        checksUpdates = store.bool(forKey: "checksUpdates")
        addOns = store.stringArray(forKey: "addOns") ?? []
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

    /// `./setup.sh --set open-at-login=on` leaves a note, because only the app itself can tell macOS.
    func applyRequestedLogin() {
        guard Self.isInstalled, let on = store.object(forKey: "openAtLogin") as? Bool else { return }
        store.removeObject(forKey: "openAtLogin")
        setLaunchAtLogin(on)
    }

    func setLaunchAtLogin(_ on: Bool) {
        launchError = nil
        guard Self.isInstalled else { launchError = "Only the Island in your Applications folder can open at login."; return }
        do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
        catch { launchError = error.localizedDescription }
        launchAtLogin = Self.opensAtLogin
    }
}
