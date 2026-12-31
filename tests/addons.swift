// What an add-on may say, and that the example works. Run: tests/run.sh
import Foundation

var bad = 0
func check(_ n: String, _ ok: Bool) { if !ok { bad += 1; print("FAIL", n) } }
let own = URL(filePath: CommandLine.arguments[1]), room = URL(filePath: CommandLine.arguments[2]).appending(path: "add-ons"), files = FileManager.default

func make(_ id: String, _ json: String?, _ others: [String] = ["run.sh"]) -> Result<AddOn, AddOn.Problem> {
    let f = room.appending(path: id)
    try? files.createDirectory(at: f, withIntermediateDirectories: true)
    if let json { try! Data(json.utf8).write(to: f.appending(path: "addon.json")) }
    for o in others { try! Data("x".utf8).write(to: f.appending(path: o)) }
    do throws(AddOn.Problem) { return .success(try AddOn(folder: f)) } catch { return .failure(error) }
}
func fails(_ r: Result<AddOn, AddOn.Problem>, _ word: String) -> Bool { if case .failure(let p) = r { p.text.contains(word) } else { false } }

// addon.json
if case .success(let a) = make("full", #"{"name":"Full","run":"run.sh","every":0.1,"tab":{"height":9999},"widget":true,"later":[1]}"#) {
    check("name", a.name == "Full"); check("every has a floor", a.every == 1); check("height fits", a.tab?.height == 360); check("widget", a.hasWidget)
    check("a script without the mark", a.command?.tool == "/usr/bin/env" && a.command?.arguments.first == "bash")
} else { check("reads a full one", false) }
if case .success(let a) = make("small", #"{"run":"run.sh"}"#) { check("defaults", a.name == "small" && a.every == nil && a.tab == nil && !a.hasWidget) } else { check("reads a small one", false) }
if case .success(let a) = make("page", #"{"tab":{"page":"index.html"}}"#, ["index.html"]) { check("a page alone", a.tab?.page == "index.html" && a.command == nil) } else { check("reads a page", false) }
check("no json", fails(make("none", nil), "no addon.json"))
check("broken json", fails(make("broken", "{"), "not valid"))
check("nothing to run", fails(make("idle", #"{"name":"x"}"#), "no program"))
check("missing program", fails(make("gone", #"{"run":"other.sh"}"#), "missing"))
check("outside by dots", fails(make("dots", #"{"run":"../full/run.sh"}"#), "inside"))
check("outside by path", fails(make("path", #"{"run":"/bin/ls"}"#), "inside"))
_ = make("link", nil, []); try? files.createSymbolicLink(at: room.appending(path: "link/run.sh"), withDestinationURL: URL(filePath: "/bin/ls"))
check("outside by link", fails(make("link", #"{"run":"run.sh"}"#, []), "inside"))
check("odd name", fails(make("a b", #"{"run":"run.sh"}"#), "letters"))

// What a program prints
func read(_ s: String) -> AddOnContent? { AddOnContent(printed: Data(s.utf8)) }
check("not json", read("hello") == nil); check("a list", read("[1]") == nil)
check("talks first", read("loading…\n{\"tab\":[\"Hi\"]}\n")?.tab.first?.text == "Hi")
let c = read(#"{"tab":[{"type":"row","text":"A","value":3,"open":"file:///etc/passwd"},{"type":"hologram"},{"type":"bar","level":"7"},{"type":"button","open":"https://a.b"},{"type":"columns","columns":[["x"],[{"type":"columns","columns":[["y"]]}]]}],"notch":{"text":5},"alert":{"title":"T","seconds":900}}"#)!
check("unknown is left out", c.tab.count == 4); check("numbers as text", c.tab[0].value == "3"); check("only web links", c.tab[0].link == nil && c.tab[2].link != nil)
check("level fits", c.tab[1].level == 1); check("one level of columns", c.tab[3].columns.count == 2 && c.tab[3].columns[1][0].columns.isEmpty)
check("note", c.note?.text == "5"); check("alert ends", c.alert?.seconds == 10)
check("many blocks", read("{\"tab\":[" + Array(repeating: "\"x\"", count: 500).joined(separator: ",") + "]}")?.tab.count == 60)

// The example, from the first glass to the last
let water = room.appending(path: "water"); try! files.copyItem(at: own.appending(path: "water"), to: water)
let a = try! AddOn(folder: water), cmd = a.command!
func run(_ args: String...) -> AddOnContent? {
    let p = Process(), out = Pipe(); p.executableURL = URL(filePath: cmd.tool); p.arguments = cmd.arguments + args; p.currentDirectoryURL = water; p.standardOutput = out
    try! p.run(); let d = out.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
    return p.terminationStatus == 0 ? AddOnContent(printed: d) : nil
}
check("example starts", run("start")?.note?.text == "0/8"); check("example is complete", run("open").map { $0.tab.count == 3 && $0.widget.count == 2 && $0.tab[1].values.count == 7 } ?? false)
check("nothing to undo", run("press", "undo")?.note?.text == "0/8")
for i in 1...8 { let r = run("press", "add"); check("glass \(i)", r?.note?.text == "\(i)/8" && (r?.alert != nil) == (i == 8)) }
check("undo", run("press", "undo")?.note?.text == "7/8")

if bad > 0 { exit(1) }
print("ok: add-ons")
