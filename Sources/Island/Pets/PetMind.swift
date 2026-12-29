// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import AppKit

extension PetNeed {
    var icon: String { switch self { case .food: "fork.knife"; case .fun: "tennisball.fill"; case .energy: "moon.zzz.fill" } }
    /// What the pet does when you see to it.
    var act: PetAct { switch self { case .food: .eat; case .fun: .play; case .energy: .sleep } }
    @MainActor func title(_ pet: PetKind) -> String { switch self { case .food: "Feed \(pet.name)"; case .fun: "Play with \(pet.name)"; case .energy: "Put \(pet.name) to bed" } }
}

extension PetRefusal {
    @MainActor func text(_ pet: PetKind) -> String {
        switch self {
        case .full: "\(pet.name) is full"
        case .justAte: "\(pet.name) just ate"
        case .playedEnough: "\(pet.name) has played enough"
        case .needsBreak: "\(pet.name) needs a break"
        case .tooTired: "\(pet.name) is too tired"
        case .notTired: "\(pet.name) is not tired"
        case .asleep: "\(pet.name) is asleep"
        }
    }
    /// How it says no. One that sleeps does not notice.
    var act: PetAct? { switch self { case .full, .justAte: .groom; case .playedEnough, .needsBreak, .notTired: .stretch; case .tooTired: .yawn; case .asleep: nil } }
}

/// Looks after the pets. While a pet's widget is on Home and you are at your Mac, time makes it hungry, bored and tired, and only
/// you put that right. Everything stands still without the widget, with the lid closed, and while you are away. The rules are in
/// `PetCare`. Every pet keeps its own record, and nothing ever deletes one.
@MainActor @Observable
final class PetMind {
    static let shared = PetMind()
    private var records: [String: PetCare]
    /// The pet whose needs are running, or nothing while they are paused.
    private(set) var caring: PetKind?
    @ObservationIgnored private(set) var act = PetAct.idle
    /// Counts only while the Mac is awake, so closing the lid costs nothing. Being switched off is not seen at all.
    @ObservationIgnored private var since = ProcessInfo.processInfo.systemUptime
    @ObservationIgnored private var isSeen = false
    /// When it last told you about a need, in seconds the Mac was awake.
    @ObservationIgnored private var reminded: [PetNeed: Double] = [:]
    @ObservationIgnored private var called = -Double.infinity
    /// Tells the owner about a need that ran low. Returns false if it could not be shown now.
    @ObservationIgnored var remind: ((PetKind, PetNeed, Double) -> Bool)?

    nonisolated static let low = PetCare.low

    private init() {
        let store = UserDefaults.standard, s = Settings.shared
        // Value by value, so that one it cannot read never costs the rest.
        var saved = (store.dictionary(forKey: "petCare") ?? [:]).compactMapValues { $0 as? [String: Any] }
            .mapValues { PetCare($0.compactMapValues { ($0 as? NSNumber)?.doubleValue ?? ($0 as? String).flatMap(Double.init) }.filter { $0.value.isFinite }) }
        // Before there was a record for each pet.
        if saved.isEmpty, let old = store.dictionary(forKey: "petMind") as? [String: Double], let pet = s.pet { saved[pet.rawValue] = PetCare(old) }
        records = saved
        caring = s.home.contains(.pet) ? s.pet : nil
        settle()
        Task { [weak self] in while true { try? await Task.sleep(for: .seconds(60)); self?.settle() } }
    }

    static var isNight: Bool { let h = Calendar.current.component(.hour, from: .now); return h >= 23 || h < 7 }

    private static var now: Double { Date().timeIntervalSince1970 }
    private static var today: Int { Calendar.current.ordinality(of: .day, in: .era, for: .now) ?? 0 }
    /// The screen is on and you used the Mac in the last five minutes.
    private static var isOwnerHere: Bool {
        CGDisplayIsAsleep(CGMainDisplayID()) == 0 && CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) < 300
    }

    func care(for pet: PetKind) -> PetCare { records[pet.rawValue] ?? PetCare() }

    /// Without someone looking after it, it has nothing to complain about. ISLAND_FEELING holds one, for development.
    func feeling(of pet: PetKind) -> PetFeeling { Self.held ?? (pet == caring ? care(for: pet).feeling(at: Self.now) : .content) }
    @ObservationIgnored private static let held = ProcessInfo.processInfo.environment["ISLAND_FEELING"].flatMap(PetFeeling.init)

    func isUrgent(_ pet: PetKind) -> Bool { Self.held.map { $0 == .sad } ?? (pet == caring && care(for: pet).isUrgent(at: Self.now)) }

    /// Beside the notch, a pet that needs something comes to get you now and then, more often when it is urgent. Not at night.
    func callsNow() -> Bool {
        guard let caring, feeling(of: caring).isNeedy, !Self.isNight else { called = -.infinity; return false }
        let up = ProcessInfo.processInfo.systemUptime
        guard up - called >= (isUrgent(caring) ? 45 : 90) else { return false }
        called = up
        return true
    }

    /// The pet or the Home widgets changed.
    func settingsChanged() {
        let now = Settings.shared.home.contains(.pet) ? Settings.shared.pet : nil
        guard now != caring else { return }
        settle()
        caring = now; reminded = [:]
        save()
    }

    /// Something you did for it. Returns why not, if it does not want it now.
    @discardableResult
    func look(after need: PetNeed) -> PetRefusal? {
        var no: PetRefusal?
        change { no = $0.look(after: need, at: Self.now, day: Self.today) }
        return no
    }
    func stroke() { change { $0.pet(at: Self.now, day: Self.today) } }
    var isNapping: Bool { caring.map { care(for: $0).nap > 0 } ?? false }
    func refusal(of need: PetNeed) -> PetRefusal? { caring.flatMap { care(for: $0).refusal(of: need, at: Self.now) } }

    func begin(_ new: PetAct) { settle(); act = new; isSeen = true }
    func leave() { settle(); isSeen = false }

    private func change(_ edit: (inout PetCare) -> Void) {
        settle()
        guard let caring else { return }
        edit(&records[caring.rawValue, default: PetCare()])
        save()
    }

    /// Counts the time since the last call, if you were here for it.
    private func settle() {
        let up = ProcessInfo.processInfo.systemUptime, gap = max(0, up - since)
        since = up
        guard let caring, Self.isOwnerHere else { return }
        var c = care(for: caring)
        c.pass(min(gap, 300), day: Self.today, isNight: Self.isNight, isDozing: isSeen && act == .sleep)
        records[caring.rawValue] = c
        save()
        reminded = reminded.filter { c[keyPath: $0.key.value] < Self.low + 0.15 }
        guard Settings.shared.petReminders, !Self.isNight else { return }
        if let n = PetNeed.allCases.filter({ up - (reminded[$0] ?? -.infinity) >= 3600 && c[keyPath: $0.value] < Self.low && refusal(of: $0) == nil }).min(by: { c[keyPath: $0.value] < c[keyPath: $1.value] }),
           remind?(caring, n, c[keyPath: n.value]) == true { reminded[n] = up }
    }

    private func save() {
        UserDefaults.standard.set(records.mapValues(\.stored), forKey: "petCare")
    }

    /// What it feels like doing next. `isLively` in its room, while you are looking at it.
    func next(isLively: Bool, after last: PetAct, pointerIsNear: Bool) -> PetAct {
        let night = Self.isNight, c = caring.map(care)
        if let c, c.nap > 0 { return .sleep }
        let isTired = (c?.energy ?? 1) < 0.3, isLow = (c?.comfort ?? 1) < 0.35
        let feeling = caring.map(feeling) ?? .content
        // Each feeling has its own way of showing.
        let shows: [(PetAct, Double)] = switch feeling {
        case .happy: [(.cheer, isLively ? 2 : 1)]
        case .content: []
        case .hungry: [(.beg, isLively ? 4 : 8)]
        case .bored: [(.mope, isLively ? 3 : 8)]
        case .sleepy: [(.doze, isLively ? 4 : 5)]
        case .sad: [(.mope, isLively ? 8 : 12)]
        }
        // By day, one that needs something does not sleep through it. Only a tired one nods off.
        let sleeps: Double = night ? 10 : feeling.isNeedy && feeling != .sleepy ? 0 : isTired ? (feeling == .sleepy ? 4 : 12) : 1.5
        // It does not feed itself or bring its own ball while you look after it.
        let own: Double = c == nil ? 1 : 0
        let odds: [(PetAct, Double)] = shows + (isLively
            ? isLow ? [(.idle, 6), (.groom, 1), (.walk, 1), (.yawn, 1), (.sleep, isTired ? 4 : 1), (.follow, pointerIsNear ? 4 : 0)]
                : [(.walk, 2), (.run, 3), (.play, 3 * own), (.pounce, 3), (.spin, 1.2), (.follow, pointerIsNear ? 2 + 6 * (c?.bond ?? 0.5) : 0), (.groom, 1), (.idle, 1.5), (.sleep, isTired ? 4 : 0)]
            // Calm beside your work. At night, or when tired, mostly naps.
            : [(.idle, 11), (.walk, isLow ? 1 : 4), (.groom, 2), (.stretch, 0.6), (.sleep, sleeps), (.eat, 0.4 * own), (.play, night ? 0 : 1.2 * own)])
        let free = odds.filter { $0.0 != last || $0.0 == .idle }
        var n = Double.random(in: 0..<free.reduce(0) { $0 + $1.1 })
        for (a, w) in free { if n < w { return a }; n -= w }
        return .idle
    }
}
