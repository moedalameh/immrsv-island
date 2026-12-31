// Rules for arranging widgets, and 200,000 random moves. Run: tests/run.sh

enum HomeWidget: String, CaseIterable { case media, mac, pet, network, timer, agents, usage, clock, clipboard, devices
  var standardSize: Int { switch self { case .media, .mac, .pet: 2; default: 1 } } }
var bad = 0
func check(_ n: String, _ ok: Bool) { if !ok { bad += 1; print("FAIL", n) } }
func S(_ l: HomeLayout) -> String { l.columns.map { $0.map { "\($0.rawValue)\(l.size(of: $0))" }.joined(separator: ",") }.joined(separator: " | ") }
func eq(_ n: String, _ l: HomeLayout, _ s: String) { check("\(n): \(S(l)) != \(s)", S(l) == s) }
var l = HomeLayout(stored: ["pet","|","network"])
eq("saved", l, "pet2 | network1")
var a = l; a.add(.clock); eq("fills half", a, "pet2 | network1,clock1"); check("full", a.free == 0)
a = l; a.expand(.network); eq("expand", a, "pet2 | network2")
a = l; a.remove(.pet); a.add(.clock); eq("fills column", a, "clock2 | network1")
a = HomeLayout(stored: ["network","agents","|","pet"]); a.expand(.network); eq("neighbour leaves", a, "network2 | pet2")
a = HomeLayout(stored: ["network","agents","|","clock"]); a.expand(.network); eq("neighbour moves", a, "network2 | clock1,agents1")
a = l.placing(.clock, at: .init(column: 0, row: 1)); eq("new on large", a, "clock2 | network1,pet1")
a = l.placing(.network, at: .init(column: 0, row: 0)); eq("trade", a, "network1 | pet2")
a = HomeLayout(stored: ["network","agents","|","clock","usage"]).placing(.network, at: .init(column: 1, row: 1)); eq("trade small", a, "usage1,agents1 | clock1,network1")
a = HomeLayout(stored: ["network","agents","|"]).placing(.agents, at: .init(column: 0, row: 0)); eq("reorder", a, "agents1,network1 | ")
eq("no bar", HomeLayout(stored: ["media","network","timer"]), "media2 | network1,timer1")
for _ in 0..<200_000 {
  let w = HomeWidget.allCases.randomElement()!, before = l
  switch Int.random(in: 0..<5) {
  case 0: l.expand(w)
  case 1: l.collapse(w)
  case 2: l = l.placing(w, at: .init(column: Int.random(in: 0...1), row: Int.random(in: 0...1))); check("dropped is on Home", l.contains(w))
    if before.contains(w) { check("moving loses nothing \(S(before)) -> \(S(l))", l.all.count == before.all.count) }
  case 3: l.add(w); check("add fits", l.contains(w) || before.free == 0)
  default: l.remove(w) }
  for c in l.columns { check("room \(S(l))", c.reduce(0) { $0 + l.size(of: $1) } <= 2) }
  check("once", Set(l.all).count == l.all.count); check("round trip \(l.stored)", HomeLayout(stored: l.stored) == l)
  if bad > 5 { break }
}
print(bad == 0 ? "ok: layout rules" : "fail: \(bad) layout rules"); if bad > 0 { fatalError() }
