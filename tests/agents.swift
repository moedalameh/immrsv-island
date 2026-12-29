// Reading Claude's usage report, and finding agents that run in a terminal. Run with tests/run.sh.
import Foundation

var failed = 0
func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("fail: \(what)") } }

// What `claude -p /usage --output-format stream-json` answers, as documented for SDKUsageReport.
func report(_ limits: String) -> String {
    #"{"type":"system","subtype":"init"}"# + "\n" + #"{"type":"assistant","message":{"content":[]},"usage_report":{"session":{},"rate_limits":"# + limits + "}}\n" + #"{"type":"result","total_cost_usd":0}"#
}
let now = Date()
let u = ClaudeUsage.parse(report(#"{"limits":[{"kind":"weekly_scoped","percent":90,"resets_at":null},{"kind":"weekly_all","percent":71.4,"resets_at":"2030-01-02T03:04:05Z"},{"kind":"session","percent":42,"resets_at":"2030-01-01T00:00:00.123456+00:00"}]}"#), at: now)
check(u?.windows.map(\.name) == ["5 hours", "Week"], "both windows, in order")
check(u?.windows.map { (($0.used ?? 0) * 1000).rounded() } == [420, 714], "shares")
check(u?.windows.map { $0.resets?.timeIntervalSince1970 } == [1_893_456_000, 1_893_553_445], "reset times, with and without a fraction")
check(u?.asOf == now && u?.current == u, "a reading of now stays as it is")
check(ClaudeUsage.parse(report("null"), at: now) == nil, "no plan")
check(ClaudeUsage.parse(report(#"{"limits":[]}"#), at: now) == nil, "no meters")
check(ClaudeUsage.parse("Estimated cost: $0.00", at: now) == nil && ClaudeUsage.parse("", at: now) == nil, "not signed in, or an older version")
let old = ClaudeUsage.parse(report(#"{"limits":[{"kind":"session","percent":42,"resets_at":"2020-01-01T00:00:00Z"}]}"#), at: now)
check(old?.current.windows.first?.used == nil, "says nothing about a window that started again")

// Stand-ins with the agents' names, each in a terminal of its own.
let dir = FileManager.default.temporaryDirectory.appending(path: "island-agents-\(getpid())").resolvingSymlinksInPath()
try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
let mine = CommandLine.arguments[0]
if CommandLine.arguments.count > 1 { sleep(20); exit(0) }
var children: [pid_t] = []
for name in ["gemini", "cursor-agent", "opencode", "something-else"] {
    let at = dir.appending(path: name).path
    try! FileManager.default.copyItem(atPath: mine, toPath: at)
    var fd: Int32 = 0
    var args: [UnsafeMutablePointer<CChar>?] = [strdup(at), strdup("wait"), nil]
    let pid = forkpty(&fd, nil, nil, nil)
    if pid == 0 { chdir(dir.path); execv(at, &args); _exit(1) }
    children.append(pid)
}
Thread.sleep(forTimeInterval: 0.6)
let found = AgentTools.running().filter { children.contains($0.pid) }
check(Set(found.map(\.kind)) == [.gemini, .cursor, .opencode], "agents in a terminal, and nothing else: \(found.map(\.kind))")
check(found.allSatisfy { URL(filePath: $0.folder).resolvingSymlinksInPath().path == dir.path }, "their folder")
children.forEach { kill($0, SIGKILL) }
try? FileManager.default.removeItem(at: dir)

if failed > 0 { exit(1) }
print("ok: agents")
