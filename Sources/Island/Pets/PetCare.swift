// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import Foundation

enum PetNeed: String, CaseIterable, Identifiable {
    case food, fun, energy
    var id: String { rawValue }
    var value: KeyPath<PetCare, Double> { switch self { case .food: \.food; case .fun: \.fun; case .energy: \.energy } }
}

/// What shows on a pet: in its face, its posture and the bubble over its head.
enum PetFeeling: String, CaseIterable {
    case happy, content, hungry, bored, sleepy, sad
    var need: PetNeed? { switch self { case .hungry: .food; case .bored: .fun; case .sleepy: .energy; default: nil } }
    /// Something you can put right.
    var isNeedy: Bool { self != .happy && self != .content }
}

/// Why a pet does not want something now.
enum PetRefusal { case full, justAte, playedEnough, needsBreak, tooTired, notTired, asleep }

/// How one pet is doing, and the rules for it. Only knows the time it is told, so tests/care.swift can try whole weeks.
///
/// Its needs change by the hour. The bond takes days: every kind of care counts once a day, however often you click.
struct PetCare: Equatable {
    /// 0...1.
    var food = 0.75, fun = 0.7, energy = 0.8
    /// 0...1. How close you are.
    private(set) var bond = 0.2
    /// The seconds it has been looked after.
    private(set) var cared = 0.0
    /// The seconds left of the nap you put it down for.
    private(set) var nap = 0.0
    /// Days in a row that you fed it and played with it. Days without the Mac do not count either way.
    private(set) var streak = 0
    /// When it last ate, played and was petted, in seconds since 1970.
    private var ate = 0.0, played = 0.0, petted = 0.0
    /// The day this is about, the seconds of it at the Mac, and what you did for it.
    private var day = 0, used = 0.0, done: Set<Deed> = []

    private enum Deed: Int, CaseIterable { case fed, played, rested, petted }

    init() {}

    // MARK: Rules

    private static let betweenMeals = 2 * 3600.0, betweenGames = 3600.0, betweenPets = 600.0
    /// With less time than this at the Mac, a day without care is nobody's fault.
    private static let fairDay = 3 * 3600.0

    /// Time spent at the Mac. `isNight`: it rests. `isDozing`: it fell asleep by itself, which it does a
    /// lot. By day that only keeps it from getting more tired; a real rest is the nap you put it down for.
    mutating func pass(_ seconds: Double, day today: Int, isNight: Bool, isDozing: Bool) {
        turn(to: today)
        used += seconds
        cared += seconds
        let napped = min(nap, seconds)
        nap -= napped
        energy += napped / 3600 * 0.8
        food -= napped / 3600 * 0.03
        fun -= napped / 3600 * 0.03
        let h = (seconds - napped) / 3600
        food -= h * (isNight ? 0.03 : 1.0 / 14)
        fun -= h * (isNight ? 0.03 : 1.0 / 10)
        energy += h * (isNight ? 0.15 : isDozing ? 0 : -1.0 / 10)
        food = max(0, food); fun = max(0, fun); energy = min(1, max(0, energy))
    }

    func refusal(of need: PetNeed, at now: Double) -> PetRefusal? {
        // A time in the future means the clock was changed.
        func isWithin(_ t: Double, of last: Double) -> Bool { now >= last && now - last < t }
        switch need {
        case .food: return food > 0.9 ? .full : isWithin(Self.betweenMeals, of: ate) ? .justAte : nil
        case .fun: return nap > 0 ? .asleep : energy < 0.15 ? .tooTired : fun > 0.9 ? .playedEnough : isWithin(Self.betweenGames, of: played) ? .needsBreak : nil
        case .energy: return nap > 0 ? .asleep : energy > 0.7 ? .notTired : nil
        }
    }

    /// Something you did for it. Changes nothing if it does not want it.
    mutating func look(after need: PetNeed, at now: Double, day today: Int) -> PetRefusal? {
        turn(to: today)
        if let no = refusal(of: need, at: now) { return no }
        switch need {
        case .food:
            // The smell of food wakes it.
            nap = 0; ate = now
            food = min(1, food + 0.45)
            count(.fed)
        case .fun:
            played = now
            fun = min(1, fun + 0.35); energy = max(0, energy - 0.08)
            count(.played)
        case .energy:
            // Rest comes with time.
            nap = min(2400, (1 - energy) / 0.8 * 3600)
            count(.rested)
        }
        return nil
    }

    mutating func pet(at now: Double, day today: Int) {
        turn(to: today)
        guard now < petted || now - petted >= Self.betweenPets else { return }
        petted = now
        fun = min(1, fun + 0.04)
        count(.petted)
    }

    /// Brings you a little closer, once a day for each thing. Days in a row bring you closer faster.
    private mutating func count(_ deed: Deed) {
        guard done.insert(deed).inserted else { return }
        var gain = deed == .fed || deed == .played ? 0.015 : 0.005
        if deed == .fed && done.contains(.played) || deed == .played && done.contains(.fed) {
            streak += 1
            gain += 0.01 + 0.005 * Double(min(streak - 1, 4))
        }
        bond = min(1, bond + gain)
    }

    /// A new day. The last one costs something only if you were at the Mac long enough to look after it.
    private mutating func turn(to today: Int) {
        guard today > day || day - today > 1 else { return }
        if day != 0, today > day, used >= Self.fairDay, !done.isSuperset(of: [.fed, .played]) {
            streak = 0
            if done.isDisjoint(with: [.fed, .played]) { bond = max(0, bond - 0.04) }
        }
        day = today; used = 0; done = []
    }

    // MARK: How it shows

    /// How its needs are met. One neglected need weighs as much as all of them together, so it cannot hide behind the others.
    var comfort: Double { (min(food, fun, energy) + (food + fun + energy) / 3) / 2 }

    /// Below this, a need is urgent.
    static let low = 0.25

    /// What it asks for, the worst first. Never something it would refuse: a pet that just played does not beg for a game.
    func wants(at now: Double) -> [PetNeed] {
        PetNeed.allCases.filter { self[keyPath: $0.value] < 0.4 && refusal(of: $0, at: now) == nil }.sorted { self[keyPath: $0.value] < self[keyPath: $1.value] }
    }
    func isUrgent(at now: Double) -> Bool { wants(at: now).first.map { self[keyPath: $0.value] < Self.low } ?? false }

    /// A need shows before it runs low, so you can tell without a reminder.
    func feeling(at now: Double) -> PetFeeling {
        guard let worst = wants(at: now).first else { return comfort > 0.72 ? .happy : .content }
        if comfort < 0.2 { return .sad }
        return switch worst { case .food: .hungry; case .fun: .bored; case .energy: .sleepy }
    }

    // MARK: Saving

    init(_ d: [String: Double]) {
        func part(_ k: String, _ v: Double) -> Double { min(1, max(0, d[k] ?? v)) }
        food = part("food", food); fun = part("fun", fun); energy = part("energy", energy)
        cared = max(0, d["cared"] ?? 0)
        // A pet from before there was a bond starts with some, for the time you had together.
        bond = part("bond", min(0.5, bond + cared / 3600 * 0.005))
        nap = min(2400, max(0, d["nap"] ?? 0))
        ate = d["ate"] ?? 0; played = d["played"] ?? 0; petted = d["petted"] ?? 0; used = max(0, d["used"] ?? 0)
        streak = Int(exactly: d["streak"] ?? 0) ?? 0; day = Int(exactly: d["day"] ?? 0) ?? 0
        let bits = Int(exactly: d["done"] ?? 0) ?? 0
        done = Set(Deed.allCases.filter { bits & 1 << $0.rawValue != 0 })
    }
    var stored: [String: Double] {
        ["food": food, "fun": fun, "energy": energy, "cared": cared, "bond": bond, "nap": nap, "ate": ate, "played": played, "petted": petted,
         "used": used, "streak": Double(streak), "day": Double(day), "done": Double(done.reduce(0) { $0 | 1 << $1.rawValue })]
    }
}
