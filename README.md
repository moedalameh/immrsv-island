<p align="center"><a href="https://moe-alameh.immrsv.app/"><img src="docs/immrsv.svg" height="48" alt="IMMRSV"></a></p>

# Island

An app that puts your MacBook's notch to use. Made by [IMMRSV](https://moe-alameh.immrsv.app/).

![Island, open on its Home page](docs/island.png)

## Set it up

Tell your AI agent (Claude Code, Codex, Cursor or any other that can run commands on your Mac):

> Set up Island on my Mac from https://github.com/moedalameh/immrsv-island. Follow its AGENTS.md.

That is all. It checks your Mac, builds the app, installs it and starts it. Then the island opens, says hello and asks what it may do.

Or do it yourself:

```bash
git clone https://github.com/moedalameh/immrsv-island.git && cd immrsv-island && ./setup.sh
```

## Which machines

| Machine | Works? |
|---|---|
| MacBook with a notch, Apple silicon, macOS 26 | **Yes.** Tested on a MacBook Air M3 |
| The same on macOS 15.6 or later | Should work. Builds for it, not tested |
| Mac without a notch (older MacBook, iMac, Mac mini, external display) | Should work, not tested. Draws a small black notch over the middle of the menu bar |
| Intel Mac on macOS 15.6 or later | Should work. Builds for it, not tested |
| macOS 15.5 or older | **No** |
| Windows, Linux, iPhone, iPad | **No** |

It also needs Apple's free Command Line Tools with Swift 6.2 or later. `./setup.sh --check` tells you what applies to your Mac and changes nothing.

On an M3 it uses 3 to 6% of one processor core and about 60 MB of memory, plus some work by macOS to draw it. It does less by itself on low battery or when the Mac is hot or busy.

## What it does

- **Beside the notch:** music, timers, AI agents at work, internet speed, a cat or a dog.
- **Home:** widgets you arrange yourself, in two sizes.
- **Agents:** what Claude, Codex and Gemini are doing, in their apps or in a terminal, when they need you, and how much of your Claude and Codex plan is used. Cursor, Copilot, OpenCode, Qwen Code and Amp show up while they are open in a terminal.
- **Clipboard** history, a **shelf** for files, **internet speed**, and the **dev servers** running on your Mac.
- A pet that gets hungry, bored and sleepy while you use your Mac, and grows closer to you over days of steady care. Small scenes on holidays.

| To | Do this |
|---|---|
| Open | Rest the pointer on the notch, click it, or swipe down on it with two fingers |
| Switch tabs | Swipe left or right with two fingers |
| Open or close from anywhere | ⌃⌥N |
| Open the clipboard | ⌃⌥V, then ⌃⌥1 to ⌃⌥9 to copy an item |
| Keep a file at hand | Drag it to the notch |
| Settings, Quit | Right-click the island |

## What it reads and sends

There is no account and no tracking, and Island sends nothing about you to IMMRSV or anyone else. It goes online only for album covers and speed tests. Spotify and Cloudflare then see your IP address, as any website does. For your Claude usage it runs Claude's own command, which asks Anthropic.

**These are off until you turn them on.** Island asks once, the first time it runs, and they are all under Settings, Privacy. Turning one off stops it right away and clears what it had.

- **AI agents:** reads the session files and logs that Claude, Codex and Gemini already keep on your Mac, with chat titles and last messages, and sees which agents run in a terminal. If you have the `claude` command, Island asks it for your usage every few minutes. That costs no tokens, Island never sees your login, and it has its own switch under Settings, Agents.
- **Clipboard history:** the last 40 things you copy, in memory only, gone when Island quits. What password managers mark as secret is skipped.
- **Music:** what Spotify or Music plays. macOS asks you too. Album covers come from Spotify's servers.
- **Internet speed checks:** Cloudflare's speed test, up to about 7 MB each time, every minute while the speed is on screen and every 10 minutes otherwise. Not on a hotspot. The Test button on the Network page works without this.
- **Open at login.**

Everything else stays on your Mac and has a switch in Settings too: the pet, the alerts, the shortcuts, the shelf and the list of dev servers.

The build is signed for your Mac only and touches no certificate or keychain. If you have an Apple Development certificate, `./setup.sh --certificate` signs with it. macOS then keeps the permission for Spotify and Music when you update, in place of asking again.

## Remove it

```bash
./setup.sh --uninstall
```

## Contribute

Have an enhancement or a bug fix? Fork this repository, make your change on a branch of your fork, then open a pull request to `main`.

[CONTRIBUTING.md](CONTRIBUTING.md) says what to check first and what you agree to: you keep your copyright, and IMMRSV may use your contribution in Island under this license and others.

Everyone follows the [code of conduct](CODE_OF_CONDUCT.md). Found a security problem? [Report it privately](SECURITY.md).

## License

© 2026 IMMRSV. Contributions are © their authors.

[CPAL-1.0](LICENSE), an open source license with one special condition: **every copy and every changed version keeps the IMMRSV logo and "Made by IMMRSV" where people see them.** [BRAND.md](BRAND.md) says it in plain words.

The agents' marks come from [Lobe Icons](https://github.com/lobehub/lobe-icons) (MIT, see [NOTICE.txt](Resources/agents/NOTICE.txt)). They, and names such as MacBook, macOS, Claude, Codex and Gemini, are trademarks of their owners and only show which product is meant.

Not affiliated with Apple, Anthropic, OpenAI, Spotify, Cloudflare, or other products called Island.
