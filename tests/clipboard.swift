// How much of the clipboard is kept, and that it survives on disk. Run: tests/run.sh
import Foundation

var bad = 0
func check(_ n: String, _ ok: Bool) { if !ok { bad += 1; print("FAIL", n) } }
func e(_ t: Double, pin: Bool = false, _ bytes: Int = 1) -> Cap.Entry { .init(date: Date(timeIntervalSince1970: t), isPinned: pin, bytes: bytes) }

// First in, first out
check("room left", Cap.over([e(3), e(2), e(1)], count: 3, bytes: 100).isEmpty)
check("the oldest goes", Cap.over([e(4), e(3), e(2), e(1)], count: 3, bytes: 100) == [3])
check("by age, not by place", Cap.over([e(4), e(1), e(2), e(3)], count: 2, bytes: 100) == [1, 2])
check("pinned stay longer", Cap.over([e(1, pin: true), e(4), e(3), e(2)], count: 3, bytes: 100) == [3])
check("all pinned: the new one stays, the oldest pin goes", Cap.over([e(1, pin: true), e(2, pin: true), e(9)], count: 2, bytes: 100) == [0])
check("too large", Cap.over([e(3, 60), e(2, 30), e(1, 30)], count: 9, bytes: 100) == [2])
check("one that is too large alone stays", Cap.over([e(3, 500), e(2, 30), e(1, pin: true, 30)], count: 9, bytes: 100) == [1, 2])
var list: [Cap.Entry] = []
for i in 0..<500 { list.insert(e(Double(i), pin: i % 7 == 0, i % 50 * 1_000_000), at: 0); let g = Cap.over(list); list = list.indices.filter { !g.contains($0) }.map { list[$0] }
    if list.count > 40 || list.reduce(0, { $0 + $1.bytes }) > 200_000_000 || list.first?.date.timeIntervalSince1970 != Double(i) { check("never over the cap \(i)", false); break } }

// On disk
let url = URL(filePath: CommandLine.arguments[1]).appending(path: "clips/deep"), files = FileManager.default, f = ClipFolder(url)
func clip(_ t: Double, _ k: ClipFolder.Clip.Kind = .text) -> ClipFolder.Clip { .init(id: UUID(), kind: k, type: nil, source: "Safari", app: "com.apple.Safari", date: Date(timeIntervalSince1970: t), isPinned: t == 2) }
check("nothing yet", f.load().isEmpty)
let a = clip(2), b = clip(1, .image), c = clip(3), text = Data("héllo 👋\n".utf8), pic = Data((0..<100_000).map { UInt8($0 % 251) })
f.save([a, b], new: [a.id: text, b.id: pic]); f.finish()
let again = ClipFolder(url).load()
check("comes back whole and in order", again.map(\.0) == [a, b] && again.map(\.1) == [text, pic])
func mode(_ u: URL) -> Int { (try? files.attributesOfItem(atPath: u.path))?[.posixPermissions] as? Int ?? 0 }
check("only for this account", mode(url) == 0o700 && files.enumerator(at: url, includingPropertiesForKeys: nil)!.allSatisfy { mode($0 as! URL) == 0o600 })
check("not in backups", (try? URL(filePath: url.path).resourceValues(forKeys: [.isExcludedFromBackupKey]))?.isExcludedFromBackup == true)
f.save([c, a], new: [c.id: text]); f.finish()
check("one leaves, its file too", f.load().map(\.0) == [c, a] && !files.fileExists(atPath: url.appending(path: b.id.uuidString).path))
try! files.removeItem(at: url.appending(path: a.id.uuidString)); check("a missing file is left out", f.load().map(\.0) == [c])
try! Data("{".utf8).write(to: url.appending(path: "list.json")); check("a broken list is empty", f.load().isEmpty)
f.erase(); f.finish(); check("erased", !files.fileExists(atPath: url.path))

if bad > 0 { exit(1) }
print("ok: clipboard")
