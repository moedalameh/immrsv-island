// When an update is offered. Run with tests/run.sh.
import Foundation

var failed = 0
func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("fail: \(what)") } }

let own = try! Data(contentsOf: URL(filePath: CommandLine.arguments[1]))
let r = Release(plist: own)
check(r != nil && r!.build > 1 && !r!.version.isEmpty && !r!.news.isEmpty, "Island's own Info.plist has a version, a build number and what is new")
check(Release(plist: Data("404: Not Found".utf8)) == nil && Release(plist: Data()) == nil, "an answer that is no version")
check(Release(["CFBundleShortVersionString": "2.0", "CFBundleVersion": "x"]) == nil, "a build that is no number")
check(Release(["CFBundleShortVersionString": "2.0", "CFBundleVersion": "9"]) == Release(version: "2.0", build: 9), "no news is fine")
let now = Date()
check(Release.isDue(last: nil, now: now), "never checked")
check(!Release.isDue(last: now - 3600, now: now) && !Release.isDue(last: now - 86000, now: now), "not twice in a day")
check(Release.isDue(last: now - 86400, now: now), "a day later")
check(Release.isDue(last: now + 9 * 86400, now: now), "after the clock was set back")

if failed > 0 { exit(1) }
print("ok: updates")
