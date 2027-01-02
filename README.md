<p align="center"><a href="https://moe-alameh.immrsv.app/"><img src="docs/immrsv.svg" height="48" alt="IMMRSV"></a></p>

# Island

An app that puts your MacBook's notch to use. Made by [IMMRSV](https://moe-alameh.immrsv.app/).

[![Island, open on its Home page](docs/island.png)](https://moedalameh.github.io/immrsv-island/)

**[Download Island for Mac](https://github.com/moedalameh/immrsv-island/releases/latest/download/Island.dmg)** · [See what it does](https://moedalameh.github.io/immrsv-island/)

## Get it

1. [Download it](https://github.com/moedalameh/immrsv-island/releases/latest/download/Island.dmg), open the download and drag Island onto Applications.
2. Open Island. The first time, macOS says it could not check it. Press **Done**.
3. In System Settings, under **Privacy & Security**, scroll down and press **Open Anyway**. You only do this once.

Then the island opens, says hello and asks what it may do. macOS blocks it at first because Island does not have Apple's paid developer signature yet.

### For developers

Build it yourself, which needs Apple's free Command Line Tools with Swift 6.2 or later:

```bash
git clone https://github.com/moedalameh/immrsv-island.git && cd immrsv-island && ./setup.sh
```

Or tell your AI agent (Claude Code, Codex, Cursor or any other that can run commands on your Mac):

> Set up Island on my Mac from https://github.com/moedalameh/immrsv-island. Follow its AGENTS.md.

## Which machines

| Machine | Works? |
|---|---|
| MacBook with a notch, Apple silicon, macOS 26 | **Yes.** Tested on a MacBook Air M3 |
| The same on macOS 15.6 or later | Should work. Builds for it, not tested |
| Mac without a notch (older MacBook, iMac, Mac mini, external display) | Should work, not tested. Draws a small black notch over the middle of the menu bar |
| Intel Mac on macOS 15.6 or later | Should work. Builds for it, not tested |
| macOS 15.5 or older | **No** |
| Windows, Linux, iPhone, iPad | **No** |

On an M3 it uses 3 to 6% of one processor core and about 80 MB of memory, plus some work by macOS to draw it. It does less by itself on low battery or when the Mac is hot or busy. In Settings you can also choose Normal, where everything stays on, or Power saving.

## What it does

- **Beside the notch:** music, timers, AI agents at work, internet speed, a cat or a dog.
- **What happens on your Mac,** for a few seconds: power, internet, VPN, AirPods, mice, displays, drives, volume, keyboard language, camera and microphone, and when storage, memory or heat becomes a problem.
- **Home:** widgets you arrange yourself, in two sizes.
- **Agents:** the border glows in the colour of the agent at work, and orange when one waits for you. See what Claude, Codex and Gemini are doing, in their apps or in a terminal, and how much of your Claude and Codex plan is used. Click one to go to its conversation: in its app, or in the terminal where it runs. Cursor, Copilot, OpenCode, Qwen Code and Amp show up while they are open in a terminal.
- **Clipboard** history, a **shelf** for files, **internet speed**, and the **dev servers** running on your Mac.
- A pet that gets hungry, bored and sleepy while you use your Mac, and grows closer to you over days of steady care.
- **Holidays:** a little world beside the notch, all day long: snow, a snowmobile and Santa at Christmas, fireworks on New Year. You pick which ones.
- **Add-ons:** your own tabs, widgets and alerts, [safe from updates](#make-it-yours).

| To | Do this |
|---|---|
| Open | Rest the pointer on the notch, click it, or swipe down on it with two fingers |
| Switch tabs | Swipe left or right with two fingers |
| Open or close from anywhere | ⌃⌥N |
| Open the clipboard | ⌃⌥V, then ⌃⌥1 to ⌃⌥9 to copy an item |
| Keep a file at hand | Drag it to the notch |
| Settings, Quit | Right-click the island |

## Make it yours

Want something on the island that is not there? Add it as an **add-on**: a tab, a widget, an alert, a few words beside the notch, or all of them. Tell your AI agent what you want, or write it yourself in any language. Settings, Add-ons has the request to copy, and an example to start from.

Add-ons live in their own folder, `~/Library/Application Support/Island/Add-ons`, outside the app and outside this code. **Updates never touch them.** They work in the downloaded app too, without building anything. The [guide](Resources/add-ons/AGENTS.md) has all the details.

An add-on is a program and can do what any program on your Mac can. So each one is off until you turn it on: only do that with one you trust.

## Updates

**Once a day, Island checks this repository for a newer version.** When there is one, an **Update** button appears next to the gear and in Settings, and the gear gets a red dot. Nothing is downloaded or installed until you press Update. Then Island downloads the finished app from the [newest release](https://github.com/moedalameh/immrsv-island/releases/latest), checks that it arrived whole, takes its place and starts again, in a few seconds. If something goes wrong, the version you had stays. Settings, pets, [add-ons](#make-it-yours), clipboard history, the shelf and a running timer stay as they are. If you built Island from code that you changed, it asks before it replaces that.

The check asks GitHub for one small file, `Info.plist` of the newest release, which has its version number. It sends nothing about you or your Mac, but GitHub sees your IP address, as any website does. It starts after the welcome, which mentions it. Turn it off under Settings, General, or with `./setup.sh --set check-updates=off`.

## What it reads and sends

There is no account and no tracking, and Island sends nothing about you to IMMRSV or anyone else. It goes online only for album covers, speed tests and the [daily update check](#updates). Spotify, Cloudflare and GitHub then see your IP address, as any website does. For your Claude usage it runs Claude's own command, which asks Anthropic.

**These are off until you turn them on.** Island asks once, the first time it runs, and they are all under Settings, Privacy. Turning one off stops it right away and clears what it had.

- **AI agents:** reads the session files and logs that Claude, Codex and Gemini already keep on your Mac, with chat titles and last messages, and sees which agents run in a terminal. When you click one in Terminal or iTerm, Island asks that app to show the right tab, and macOS asks you once if it may. If you have the `claude` command, Island asks it for your usage every few minutes. That costs no tokens, Island never sees your login, and it has its own switch under Settings, Agents.
- **Clipboard history:** the last 40 things you copy, up to 200 MB. When it is full, the oldest makes room, and pinned ones go last. It is saved on this Mac, in `~/Library/Application Support/Island/Clipboard`, so it is still there after an update or a restart. Only your account can read that folder, and Time Machine leaves it out, but it is not encrypted by Island itself. What password managers mark as secret is skipped. Turning the history off deletes it. To have it in memory only, turn off "Keep it when Island quits" under Settings, Network and clipboard.
- **Music:** what Spotify or Music plays. macOS asks you too. Album covers come from Spotify's servers.
- **Internet speed checks:** Cloudflare's speed test, up to about 7 MB each time, every minute while the speed is on screen and every 10 minutes otherwise. Not on a hotspot. The Test button on the Network page works without this.
- **Open at login.**

The daily update check is the one thing that goes online without asking first. Everything else stays on your Mac and has a switch in Settings too: the pet, the alerts, the shortcuts, the shelf and the list of dev servers. For the camera and microphone alerts, Island only sees that one is on, and for the microphone which app uses it. It never uses either.

What `setup.sh` builds is signed for your Mac only and touches no certificate or keychain. If you have an Apple Development certificate, `./setup.sh --certificate` signs with it. macOS then keeps the permission for Spotify and Music when you update, in place of asking again.

## Remove it

Right-click the island, press Quit, and move Island from Applications to the Trash. If you built it yourself: `./setup.sh --uninstall`.

## Contribute

Have an enhancement or a bug fix? Fork this repository, make your change on a branch of your fork, then open a pull request to `main`.

[CONTRIBUTING.md](CONTRIBUTING.md) says what to check first and what you agree to: you keep your copyright, and IMMRSV may use your contribution in Island under this license and others.

Everyone follows the [code of conduct](CODE_OF_CONDUCT.md). Found a security problem? [Report it privately](SECURITY.md).

## License

© 2026 IMMRSV. Contributions are © their authors.

[CPAL-1.0](LICENSE), an open source license with one special condition: **every copy and every changed version keeps the IMMRSV logo and "Made by IMMRSV" where people see them.** [BRAND.md](BRAND.md) says it in plain words.

The agents' marks come from [Lobe Icons](https://github.com/lobehub/lobe-icons) (MIT, see [NOTICE.txt](Resources/agents/NOTICE.txt)). They, and names such as MacBook, macOS, Claude, Codex and Gemini, are trademarks of their owners and only show which product is meant.

Not affiliated with Apple, Anthropic, OpenAI, Spotify, Cloudflare, or other products called Island.
