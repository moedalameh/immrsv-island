// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import Foundation

/// How one pet is doing. Each value is 0...1, except `cared`: the seconds it has been looked after.
struct PetCare: Equatable {
    var food = 0.75, fun = 0.7, energy = 0.8, cared = 0.0

    /// One neglected need weighs as much as all of them together, so it cannot hide behind the others.
    var satisfaction: Double { (min(food, fun, energy) + (food + fun + energy) / 3) / 2 }

    init() {}
    init(_ d: [String: Double]) { food = d["food"] ?? food; fun = d["fun"] ?? fun; energy = d["energy"] ?? energy; cared = d["cared"] ?? 0 }
    var stored: [String: Double] { ["food": food, "fun": fun, "energy": energy, "cared": cared] }

    /// `isResting`: at night, and while the Mac was asleep or off, it sleeps too.
    mutating func pass(_ seconds: Double, isResting: Bool, isNapping: Bool) {
        let h = seconds / 3600
        food = max(0, food - h * (isResting ? 0.03 : 1.0 / 14))
        fun = max(0, fun - h * (isResting ? 0.03 : 1.0 / 10))
        energy = min(1, max(0, energy + h * (isResting ? 0.15 : isNapping ? 0.5 : -1.0 / 16)))
        cared += seconds
    }
}

/// What shows on a pet: in its face, its posture and the bubble over its head.
enum PetFeeling: String, CaseIterable {
    case happy, content, hungry, bored, sleepy, sad
    var need: PetNeed? { switch self { case .hungry: .food; case .bored: .fun; case .sleepy: .energy; default: nil } }
}

extension PetCare {
    /// The need that is worst off shows before it runs low, so you can tell without a reminder.
    var feeling: PetFeeling {
        if satisfaction < 0.2 { return .sad }
        let worst = PetNeed.allCases.min { self[keyPath: $0.value] < self[keyPath: $1.value] }!
        if self[keyPath: worst.value] < 0.4 { return switch worst { case .food: .hungry; case .fun: .bored; case .energy: .sleepy } }
        return satisfaction > 0.72 ? .happy : .content
    }
}

enum PetNeed: String, CaseIterable, Identifiable {
    case food, fun, energy
    var id: String { rawValue }
    var icon: String { switch self { case .food: "fork.knife"; case .fun: "tennisball.fill"; case .energy: "moon.zzz.fill" } }
    /// What the pet does when you see to it.
    var act: PetAct { switch self { case .food: .eat; case .fun: .play; case .energy: .sleep } }
    var value: KeyPath<PetCare, Double> { switch self { case .food: \.food; case .fun: \.fun; case .energy: \.energy } }
    @MainActor func title(_ pet: PetKind) -> String { switch self { case .food: "Feed \(pet.name)"; case .fun: "Play with \(pet.name)"; case .energy: "Put \(pet.name) to bed" } }
}

/// Looks after the pets. While a pet's widget is on Home, time makes it hungry, bored and tired, and only you put that right.
/// Without the widget everything stands still. Every pet keeps its own record, and nothing ever deletes one.
@MainActor @Observable
final class PetMind {
    static let shared = PetMind()
    private var records: [String: PetCare]
    /// The pet whose needs are running, or nothing while they are paused.
    private(set) var caring: PetKind?
    @ObservationIgnored private(set) var act = PetAct.idle
    @ObservationIgnored private var since: Date
    @ObservationIgnored private var isSeen = false
    @ObservationIgnored private var reminded: Set<PetNeed> = []
    /// Tells the owner about a need that ran low. Returns false if it could not be shown now.
    @ObservationIgnored var remind: ((PetKind, PetNeed, Double) -> Bool)?

    static let low = 0.25

    private init() {
        let store = UserDefaults.standard, s = Settings.shared
        // Value by value, so that one it cannot read never costs the rest.
        var saved = (store.dictionary(forKey: "petCare") ?? [:]).compactMapValues { $0 as? [String: Any] }
            .mapValues { PetCare($0.compactMapValues { ($0 as? NSNumber)?.doubleValue ?? ($0 as? String).flatMap(Double.init) }.filter { $0.value.isFinite }) }
        // Before there was a record for each pet.
        if saved.isEmpty, let old = store.dictionary(forKey: "petMind") as? [String: Double], let pet = s.pet { saved[pet.rawValue] = PetCare(old) }
        records = saved
        since = store.object(forKey: "petCareAt") as? Date ?? .now
        caring = s.home.contains(.pet) ? s.pet : nil
        settle()
        Task { [weak self] in while true { try? await Task.sleep(for: .seconds(60)); self?.settle() } }
    }

    static var isNight: Bool { let h = Calendar.current.component(.hour, from: .now); return h >= 23 || h < 7 }

    func care(for pet: PetKind) -> PetCare { records[pet.rawValue] ?? PetCare() }

    /// Without someone looking after it, it has nothing to complain about. ISLAND_FEELING holds one, for development.
    func feeling(of pet: PetKind) -> PetFeeling { Self.held ?? (pet == caring ? care(for: pet).feeling : .content) }
    @ObservationIgnored private static let held = ProcessInfo.processInfo.environment["ISLAND_FEELING"].flatMap(PetFeeling.init)

    /// The pet or the Home widgets changed.
    func settingsChanged() {
        let now = Settings.shared.home.contains(.pet) ? Settings.shared.pet : nil
        guard now != caring else { return }
        settle()
        caring = now; reminded = []
        save()
    }

    /// Something you did for it.
    func look(after need: PetNeed) {
        change { c in
            switch need {
            case .food: c.food = min(1, c.food + 0.35)
            case .fun: c.fun = min(1, c.fun + 0.3); c.energy = max(0, c.energy - 0.05)
            case .energy: c.energy = min(1, c.energy + 0.35)
            }
        }
    }
    func stroke() { change { $0.fun = min(1, $0.fun + 0.06) } }

    func begin(_ new: PetAct) { settle(); act = new; isSeen = true }
    func leave() { settle(); isSeen = false }

    private func change(_ edit: (inout PetCare) -> Void) {
        settle()
        guard let caring else { return }
        edit(&records[caring.rawValue, default: PetCare()])
        save()
    }

    /// Counts the time since the last call. This runs at least every minute, so a longer gap means the Mac was asleep or off.
    private func settle() {
        let gap = max(0, Date().timeIntervalSince(since))
        since = .now
        guard let caring else { return }
        var c = care(for: caring)
        c.pass(min(gap, 12 * 3600), isResting: gap > 300 || Self.isNight, isNapping: isSeen && act == .sleep)
        records[caring.rawValue] = c
        save()
        reminded = reminded.filter { c[keyPath: $0.value] < Self.low + 0.15 }
        guard Settings.shared.petReminders, !Self.isNight else { return }
        if let n = PetNeed.allCases.filter({ !reminded.contains($0) && c[keyPath: $0.value] < Self.low }).min(by: { c[keyPath: $0.value] < c[keyPath: $1.value] }),
           remind?(caring, n, c[keyPath: n.value]) == true { reminded.insert(n) }
    }

    private func save() {
        UserDefaults.standard.set(records.mapValues(\.stored), forKey: "petCare")
        UserDefaults.standard.set(since, forKey: "petCareAt")
    }

    /// What it feels like doing next. `isLively` in its room, while you are looking at it.
    func next(isLively: Bool, after last: PetAct, pointerIsNear: Bool) -> PetAct {
        let night = Self.isNight, c = caring.map(care)
        let isTired = (c?.energy ?? 1) < 0.3, isLow = (c?.satisfaction ?? 1) < 0.35
        let feeling = caring.map(feeling) ?? .content
        // Each feeling has its own way of showing.
        let shows: [(PetAct, Double)] = switch feeling {
        case .happy: [(.cheer, isLively ? 2 : 1)]
        case .content: []
        case .hungry: [(.beg, isLively ? 4 : 6)]
        case .bored: [(.mope, isLively ? 3 : 6)]
        case .sleepy: [(.doze, isLively ? 4 : 5)]
        case .sad: [(.mope, isLively ? 8 : 12)]
        }
        // It does not feed itself or bring its own ball while you look after it.
        let own: Double = c == nil ? 1 : 0
        let odds: [(PetAct, Double)] = shows + (isLively
            ? isLow ? [(.idle, 6), (.groom, 1), (.walk, 1), (.yawn, 1), (.sleep, isTired ? 4 : 1), (.follow, pointerIsNear ? 4 : 0)]
                : [(.walk, 2), (.run, 3), (.play, 3 * own), (.pounce, 3), (.spin, 1.2), (.follow, pointerIsNear ? 5 : 0), (.groom, 1), (.idle, 1.5), (.sleep, isTired ? 4 : 0)]
            // Calm beside your work. At night, or when tired, mostly naps.
            : [(.idle, 11), (.walk, isLow ? 1 : 4), (.groom, 2), (.stretch, 0.6), (.sleep, night ? 10 : isTired ? 12 : 1.5), (.eat, 0.4 * own), (.play, night ? 0 : 1.2 * own)])
        let free = odds.filter { $0.0 != last || $0.0 == .idle }
        var n = Double.random(in: 0..<free.reduce(0) { $0 + $1.1 })
        for (a, w) in free { if n < w { return a }; n -= w }
        return .idle
    }
}
