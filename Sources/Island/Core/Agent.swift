// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import Foundation

/// One session of an AI agent, as far as it matters at a glance.
struct Agent: Identifiable, Equatable, Sendable {
    enum Kind: String, CaseIterable, Sendable {
        case claude = "Claude", codex = "Codex", gemini = "Gemini", cursor = "Cursor", copilot = "Copilot", opencode = "OpenCode", qwen = "Qwen Code", amp = "Amp"
        /// These record how much of a plan is used.
        static let metered: [Kind] = [.claude, .codex]
    }
    /// `open` is an agent in a terminal that does not say whether it is busy.
    enum State: Int, Sendable { case needsYou, working, open, done }
    let id: String
    let kind: Kind
    var title: String
    var folder: String
    var state: State
    /// What it asks for or what it finished with. Empty while it works.
    var detail = ""
    /// When the state began. For a working session, when you sent the message.
    var since: Date
    /// How long the turn ran, once it has ended.
    var worked: TimeInterval = 0
    /// Blocked in the middle of a turn, on an approval or a question.
    var isBlocked = false
    /// The app has written its summary of the last turn, so `detail` is final.
    var isSettled = true
    var focused = Date.distantPast
    /// The conversation in the agent's own app.
    var link: URL?
    /// The process behind the session, while there is one. Codex runs all its sessions in one app, so it has none here.
    var pid: Int32?
    /// The app with the terminal it runs in, and which terminal that is, such as "/dev/ttys003".
    var window: URL?
    var terminal: String?
    var canOpen: Bool { link != nil || window != nil }
}

/// How much of a plan's limits is used, as the apps last recorded it.
struct AgentUsage: Equatable, Sendable {
    struct Window: Equatable, Sendable {
        var name: String
        /// 0...1, or nil when the last reading is older than the window itself.
        var used: Double?
        var resets: Date?
    }
    var kind: Agent.Kind
    var windows: [Window]
    var asOf: Date
    /// Without what it says about a window that has started again since.
    var current: AgentUsage {
        var u = self
        for i in u.windows.indices where u.windows[i].resets.map({ $0 < .now }) == true { u.windows[i].used = nil; u.windows[i].resets = nil }
        return u
    }
}
