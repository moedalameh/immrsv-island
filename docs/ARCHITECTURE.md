# How Island is built

For people and agents changing the code. Setting it up is in [AGENTS.md](../AGENTS.md).

## Layout

- `Core/IslandStage.swift` – the morph. Pages are always-alive SwiftUI views; only layers animate, in the window server.
- `Core/IslandController.swift` – window, pointer, gestures, shortcuts.
- `Core/IslandModel.swift` – what the island shows and how big it is.
- `Core/EdgeLight.swift` – the light around the edge.
- `Core/Holidays.swift` – holiday dates. `HolidayScenes.swift` – the 14-second scene for each, played inside the closed island every 8 minutes (20 in Ramadan).
- `Pets/PetCare.swift` – the rules for looking after a pet: food, fun and energy change by the hour, the bond over days (each kind of care counts once a day). It only knows the time it is told, so `tests/care.swift` can try whole weeks. `PetMind.swift` – keeps the records, tells `PetCare` how much time passed, and picks what the pet does next. Time runs only while its widget is on Home and someone is using the Mac; asleep, off, closed or left alone, everything pauses. Each pet has its own record in the `petCare` setting. Never delete or reset one. What it lacks becomes a `PetFeeling`, which shows in its face, posture, room light and a thought bubble; `ISLAND_FEELING=hungry` holds one. Beside the notch the bubble stays up as long as something is wrong, red below 25%, and by day the pet comes to get you (`.call`) every 90 seconds, or 45 when it is urgent. It never asks for what it would refuse (`PetCare.wants`). `PetView.swift` – how it does that, and where. `PetRig.swift` – how Leo and Putchy are drawn and move. No pet by default. Pets can be renamed (`petNames`), so show `name`, never a fixed one.
- `Core/HomeLayout.swift` – where the widgets are: two columns of two spaces, large ones take a column. All rules for dropping one are in `placing`, and a new one fills the space that is free (`add`). `expand` and `collapse` change it later.
- `Views/HomePage.swift` – the board to arrange widgets on, shared by the island and Settings (`isInWindow`). `Views/Widgets.swift` – the widgets. Each has a small and a large design; a small one alone in its column shows the large one. Do not put the board in a `Form` or `List`: they take its drags.
- `Views/Intro.swift` – "Made by IMMRSV", the first time the island opens. It counts as seen (`hasSeenIntro`) after 1.8 seconds or a click. Replay it with `-hasSeenIntro NO`; `ISLAND_STILL=1` shows the Reduce Motion version. `Core/Brand.swift` – the logo, name, website and credit line, with a check that they are intact ([BRAND.md](../BRAND.md)).
- `Views/Permissions.swift` – what Island only does after a yes (`Permission`): agents, clipboard, music, speed checks, open at login. `Views/Welcome.swift` asks inside the island, in place of its pages, until `hasChosen`. Replay it with `-hasChosen NO`. They are off by default, and `tests/run.sh` checks that. Off means the work stops and what it had is cleared (`watch(false)`, from `IslandModel.followSwitches`), not that it is hidden. Anything new that reads something of the person's, uses the internet or starts by itself belongs here too, and everything else needs a switch.
- `Views/Skeleton.swift` – loading states: `.loading(…)`, `SkeletonRows`. Run with `ISLAND_LOADING=1` to hold them on.
- `Views/Hint.swift` – tooltips. Use `.hint("…")`, not `.help("…")`: the system's do not show for an app that is never in front. They hide after 2.5 seconds. Only for what cannot be told by looking: an icon that could mean something else, or a fact that is not on screen. An `IconButton` shows its label only with `hasHint: true`.
- `Core/Resources.swift` – how much Island may use. On low battery, in Low Power Mode, or with a hot, busy or full Mac it goes to `light` or `minimal`: check `Resources.shared.level` before anything that moves or polls on its own. Loading spinners are the exception: they always turn. `ISLAND_RESOURCES=light` holds a level.
- `Services/InternetSpeed.swift` – how fast the connection is: a short check every minute while the speed is on screen (`watch`) and every 10 minutes otherwise, and the thorough test. `NetworkMonitor.swift` – what this Mac uses of it.
- `Services/AgentTools.swift` – finds the agents' commands and the ones running in a terminal, and asks `claude` for usage.
- `Services/` – also agents, clipboard, media, timer, power, audio, servers, shelf.

## Agents

`Services/AgentMonitor.swift` reads files the tools already keep. Except for `/usage`, none of these formats are documented, so an update can change them:

| Shows | Read from |
|---|---|
| Claude working or idle | `~/.claude/sessions/*.json` |
| Claude title, result, what it needs | `~/Library/Application Support/Claude/claude-code-sessions/*/*/local_*.json` |
| Claude waiting on an approval or question | `~/Library/Logs/Claude/main.log` |
| Codex turns | `~/.codex/sessions/**/*.jsonl` (it does not record that it is waiting for an approval) |
| Claude usage | `~/Library/Application Support/Claude/plan-usage-history.json`, which the Claude app writes every 5 to 15 minutes, and only if its menu bar icon was opened in the last 24 hours (`[plan-usage]` in `main.log`). Island shows a new reading within about 2 seconds |
| Claude usage, with the `claude` command | `claude -p /usage --output-format stream-json`: `usage_report` in the answer (`SDKUsageReport` in the Agent SDK docs, from version 2.1.273). No tokens, no login in our hands: Anthropic does not allow other apps to read or use it, so never read the token from the keychain. Every 2 minutes while someone looks, every 10 while Claude works. The newer of the two readings shows |
| Gemini CLI chats | `~/.gemini/tmp/<project>/chats/session-*.jsonl`, and `.project_root` next to `chats` for the folder. It does not record that it waits for an approval |
| Cursor, Copilot, OpenCode, Qwen Code, Amp | only that they run in a terminal, where and since when (`AgentTools.running`) |
| Codex usage | the last `rate_limits` in `~/.codex/sessions/**/*.jsonl` |

`AgentIcon` shows each tool's own mark, from `Resources/agents`. The owner of Island chose the real logos knowing that they are trademarks: use them only to say which tool a session belongs to, unchanged, and keep `NOTICE.txt`. Do not call Island a "Dynamic Island": that is a trademark of Apple.

Ending a session sends SIGTERM to its process, after checking that it still is a `claude` process. Clicking a session in a terminal brings that terminal app to the front; it cannot pick the tab.

Run with `-watchesAgents YES -agentsHome <folder>` to read a test folder in place of the home folder.

## When changing things

The panel can never become the key window, so typing always stays with the app in front. Do not add text fields or key handling to it; use global shortcuts (`HotKeys`).
Hidden pages stay alive, so anything that polls or animates must check `model.isShowing(_:)` first.
When testing a build next to the installed app, send URLs with `open -g -a build/Island.app island://…`, or macOS starts the installed one.
The island is `#000000`, like the notch. What is beside the notch sits in the middle of its side. A side is 74 points wide and grows (`IslandModel.side`) when its contents would leave less than 14 free at the edges; `WingsView` measures them, so nothing there needs a width of its own. The pet walks about and always comes back there to rest (`settle` in `PetView`). Cards on it use `Color.tile`; keep them no lighter. Widgets on Home use `Color.widget` with a lighter `well()` for what matters in them; tint a well only when what it shows is active.
Avoid `.contentTransition(.numericText())` on live values: it redraws in software (30% CPU at rest when it was used).
Nothing that can stay on screen for hours may animate without pauses. It costs Island nothing, but the window server redraws every frame: an always-moving pet took it from 13% to 39% CPU. Move in bursts, and call `calm()` on endless animations. The one exception is the small `Spinner` beside the notch: with pauses it looked stuck. Measure `WindowServer`, not only Island.
Set `ISLAND_FRAMELOG=1` to log main-thread frame pacing (the logger itself uses about 10% CPU).
