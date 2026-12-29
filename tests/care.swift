// Rules for looking after a pet, over days and weeks. Run: tests/run.sh

var bad = 0
func check(_ n: String, _ ok: Bool) { if !ok { bad += 1; print("FAIL", n) } }
let hour = 3600.0, start = 1_800_000_000.0
func at(_ day: Int, _ h: Double) -> Double { start + Double(day) * 24 * hour + h * hour }

/// Eight hours at the Mac. `care` runs every ten minutes.
func workday(_ c: inout PetCare, _ day: Int, hours: Double = 8, care: (inout PetCare, Double) -> Void) {
    for i in 0..<Int(hours * 6) {
        c.pass(600, day: day, isNight: false, isDozing: false)
        care(&c, at(day, 9 + Double(i) / 6))
        for v in [c.food, c.fun, c.energy, c.bond] { check("stays within 0...1", (0...1).contains(v)) }
        check("saves everything", PetCare(c.stored) == c)
    }
}
/// Gives it what it needs, when it needs it.
func kind(_ day: Int) -> (inout PetCare, Double) -> Void {
    { c, now in for n in PetNeed.allCases where c[keyPath: n.value] < 0.5 { _ = c.look(after: n, at: now, day: day) } }
}

// Clicking a lot does not help.
var c = PetCare(["food": 0.1, "fun": 0.1, "energy": 0.5])
for i in 0..<500 { for n in PetNeed.allCases { _ = c.look(after: n, at: at(1, 9) + Double(i) / 10, day: 1) }; c.pet(at: at(1, 9) + Double(i) / 10, day: 1) }
check("one meal, however many clicks \(c.food)", abs(c.food - 0.55) < 0.001)
check("one game \(c.fun)", c.fun < 0.5)
check("a nap takes time \(c.energy)", c.energy <= 0.5)
check("one day brings you a little closer \(c.bond)", c.bond > 0.2 && c.bond < 0.27)

// It says no, and why.
c = PetCare(["food": 0.95, "fun": 0.5, "energy": 0.8]); check("full", c.look(after: .food, at: at(1, 9), day: 1) == .full && c.food == 0.95)
check("not tired", c.look(after: .energy, at: at(1, 9), day: 1) == .notTired)
check("plays", c.look(after: .fun, at: at(1, 9), day: 1) == nil)
check("needs a break", c.look(after: .fun, at: at(1, 9.5), day: 1) == .needsBreak)
check("plays again later", c.look(after: .fun, at: at(1, 10.1), day: 1) == nil)
c = PetCare(["energy": 0.1, "fun": 0.2]); check("too tired", c.look(after: .fun, at: at(1, 9), day: 1) == .tooTired)
check("goes to bed", c.look(after: .energy, at: at(1, 9), day: 1) == nil && c.look(after: .fun, at: at(1, 9), day: 1) == .asleep)
c.pass(2400, day: 1, isNight: false, isDozing: false); check("wakes up rested \(c.energy)", c.energy > 0.6 && c.nap == 0)
c = PetCare(["food": 0.2]); _ = c.look(after: .food, at: at(5, 9), day: 5); check("clock set back", c.look(after: .food, at: at(1, 9), day: 5) == nil)

// Weeks of care.
c = PetCare()
var full = 0
for d in 1...30 { workday(&c, d, care: kind(d)); if d == 1 { check("first day \(c.bond)", c.bond < 0.27) }; if d == 7 { check("a week \(c.bond)", (0.4...0.75).contains(c.bond)) }; if c.bond == 1, full == 0 { full = d } }
check("close after about two weeks, not \(full) days", (10...18).contains(full)); check("streak \(c.streak)", c.streak == 30)
let close = c

// The Mac stays closed for two weeks.
var away = c; workday(&away, 45, hours: 0.2) { _, _ in }
check("nothing lost while closed", away.bond == 1 && away.streak == 30 && away.food > c.food - 0.05 && away.energy > c.energy - 0.05)

// A short day is nobody's fault, a long one without care is.
c = close; workday(&c, 31, hours: 1) { _, _ in }; workday(&c, 32, care: kind(32)); check("short day", c.streak == 31 && c.bond == 1)
c = close; workday(&c, 31) { _, _ in }; c.pass(1, day: 32, isNight: false, isDozing: false); check("neglect \(c.bond)", abs(c.bond - 0.96) < 0.001 && c.streak == 0)
check("neglect shows", c.feeling(at: at(32, 9)).isNeedy && c.isUrgent(at: at(32, 9)))

// Its own dozing is no rest by day, or it would never need its bed.
c = PetCare(["energy": 0.8]); c.pass(hour, day: 1, isNight: false, isDozing: true); check("a doze is no rest \(c.energy)", c.energy == 0.8)
c.pass(hour, day: 1, isNight: false, isDozing: false); check("tires while awake \(c.energy)", abs(c.energy - 0.7) < 0.001)
c.pass(hour, day: 1, isNight: true, isDozing: true); check("rests at night \(c.energy)", abs(c.energy - 0.85) < 0.001)

// It asks for what helps, the worst first, and never for what it would refuse.
c = PetCare(["food": 0.35, "fun": 0.3, "energy": 0.8]); check("worst first", c.wants(at: at(1, 9)) == [.fun, .food] && c.feeling(at: at(1, 9)) == .bored && !c.isUrgent(at: at(1, 9)))
c = PetCare(["food": 0.8, "fun": 0.0, "energy": 0.8]); check("urgent", c.isUrgent(at: at(1, 9)))
_ = c.look(after: .fun, at: at(1, 9), day: 1); check("does not beg for what it just had", c.fun < 0.4 && !c.feeling(at: at(1, 9.1)).isNeedy && !c.isUrgent(at: at(1, 9.1)))
check("asks again after its break", c.feeling(at: at(1, 10.1)) == .bored)
c = PetCare(["energy": 0.1]); _ = c.look(after: .energy, at: at(1, 9), day: 1); check("quiet in its nap", !c.feeling(at: at(1, 9)).isNeedy)

// A pet from before the bond.
c = PetCare(["food": 0.5, "fun": 0.4, "energy": 0.9, "cared": 14 * hour]); check("old pet \(c.bond)", c.food == 0.5 && c.cared == 14 * hour && abs(c.bond - 0.27) < 0.001)

print(bad == 0 ? "ok: pet care rules" : "\(bad) failed")
import Foundation
exit(bad == 0 ? 0 : 1)
