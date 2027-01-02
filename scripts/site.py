#!/usr/bin/env python3
"""Makes the website: docs/*.html, from the words below. Looks are in docs/site.css, what moves in docs/site.js, pictures and clips in docs/m."""
import html, pathlib, struct

DOCS = pathlib.Path(__file__).parent.parent / "docs"
REPO = "https://github.com/moedalameh/immrsv-island"
DMG = REPO + "/releases/latest/download/Island.dmg"
IMMRSV = "https://moe-alameh.immrsv.app/"
SITE = "https://moedalameh.github.io/immrsv-island/"
MENU = [("agents", "Agents"), ("mac", "Your Mac"), ("inside", "Inside"), ("pets", "Pets"), ("holidays", "Holidays")]

# ---------------------------------------------------------------- Every state: file, title, when it shows.
STATES = [
 ("mac", "Your Mac", "They slide out of the notch for a few seconds and leave by themselves.", [
  ("a01-charging", "Charging", "You plug in the charger."), ("n15-full", "Fully charged", "You can unplug it."), ("a02-battery", "On battery", "You unplug it."),
  ("a03-low", "Low battery", "At 20%, 10% and 5%."), ("n14-lowpower", "Low Power Mode", "On or off."),
  ("a04-offline", "No internet", "The connection drops."), ("a05-online", "Back online", "It returns."), ("n17-hotspot", "Another network", "Wi-Fi, Ethernet or a hotspot."), ("n16-vpn", "VPN", "On or off."),
  ("n01-mouse", "Mouse or keyboard", "With its charge, if it tells."), ("n06-keyboardlow", "Its battery runs low", "At 20%, 10% and 5%."), ("n02-display", "Display", "You connect a monitor."), ("n05-usb", "Anything on USB", "A phone, a camera, a controller."),
  ("n03-drive", "Drive", "You connect a drive or open a disk image."), ("n04-ejected", "Drive ejected", "It is safe to unplug."),
  ("a06-airpodspro", "AirPods Pro", "Sound moves to them."), ("a07-airpodsmax", "AirPods Max", "The same."), ("a08-airpods", "AirPods", "The same."), ("a09-headphones", "Other headphones", "Any Bluetooth audio."), ("a10-speaker", "Speaker or display", "Sound moves there."), ("a11-builtin", "Back to the Mac", "You take the AirPods off."),
  ("n07-volume", "Volume", "You turn it up or down."), ("n08-muted", "Muted", "Sound is off."), ("n18-language", "Keyboard language", "You switch it."),
  ("n09-mic", "Microphone", "An app starts or stops listening."), ("n10-camera", "Camera", "It goes on or off."),
  ("n11-storage", "Storage low", "At 10, 5 and 2 GB left."), ("n12-hot", "Mac is hot", "It slows itself down."), ("n13-memory", "Memory full", "Time to close something.")]),
 ("popups", "Other pop-ups", "The same place, for what you are doing.", [
  ("a12-copied", "Copied", "And from which app."), ("a13-paste", "Ready to paste", "You picked something older."), ("a14-song", "New song", "In Spotify or Music."),
  ("a15-needsyou", "An agent needs you", "It asks something."), ("a16-done", "An agent is done", "After 10 seconds or more of work."), ("a17-timer", "Timer done", "With a sound."),
  ("a18-feed", "Feed your pet", "Below 25%."), ("a19-play", "Play with your pet", "Below 25%."), ("a20-bed", "Put your pet to bed", "Below 25%.")]),
 ("agents", "Agents", "The border has the colour of the agent at work.", [
  ("o01-claude", "Claude", "At work."), ("o02-codex", "Codex", "At work."), ("o03-gemini", "Gemini", "At work."), ("o04-cursor", "Cursor", "At work."), ("o05-copilot", "Copilot", "At work."), ("o06-opencode", "OpenCode", "At work."), ("o07-qwen", "Qwen Code", "At work."), ("o08-amp", "Amp", "At work."),
  ("o09-mixed", "Several at once", "Their colours take turns."), ("b11-waiting", "One is waiting", "Orange until you look."), ("b12-twowaiting", "Two are waiting", "The same, with a count."), ("b13-musicagents", "With music", "Each gets a side."),
  ("h01-agents", "The Agents page", "Waiting, working, open, done."), ("h02-end", "Ending one", "It asks first."), ("h03-loading", "Loading", "The first moment."), ("h04-none", "No sessions", "Nothing in three days."), ("h05-off", "Turned off", "You have not allowed it.")]),
 ("notch", "Beside the notch", "What stays for as long as it is going on.", [
  ("b01-bare", "Nothing", "Network use is off and nothing is going on."), ("b02-speeds", "Network use", "Down and up, right now."), ("b03-bits", "In Mbps", "The other unit."), ("b04-music", "Music", "The cover and moving bars."), ("b15-musicalone", "Music only", "One on each side."), ("b05-cover", "Cover loading", "It takes a moment."),
  ("b06-timer", "Timer", "The ring empties."), ("b16-timeralone", "Timer only", "One on each side."), ("b07-paused", "Timer paused", "Dimmed."), ("b08-musictimer", "Music and a timer", "Each gets a side."), ("b14-hover", "Pointer on it", "It swells before it opens.")]),
 ("pets", "Pets", "Leo and Putchy can both do all of this.", [
  ("c01-leo", "Leo", "All is well."), ("c02-putchy", "Putchy", "All is well."), ("c03-walk", "A walk", "Behind the camera."), ("c04-sleep", "Asleep", "At night, or when tired."), ("c05-eat", "Eating", "You fed it."), ("c06-ball", "Playing", "You played with it."), ("c07-groom", "Grooming", "By itself."), ("c08-stretch", "Stretching", "After a nap."), ("c09-cheer", "Cheering", "After news."), ("c10-music", "Dancing", "Music is playing."), ("c11-waits", "Waving", "An agent waits."), ("c12-speeds", "Sharing", "Next to network use."),
  ("c13-hungry", "Hungry", "Food below 40%."), ("c14-bored", "Bored", "Fun below 40%."), ("c15-sleepy", "Sleepy", "Energy below 40%."), ("c16-sad", "Sad", "Nearly everything ran out."), ("c17-urgent", "Urgent", "Below 25%."), ("c18-saving", "Saving power", "The Mac is short on something."),
  ("g01-happy", "At home, happy", "Fed, played with, rested."), ("g02-content", "Content", "Nothing to complain about."), ("g03-hungry", "Hungry", "The right button lights up."), ("g04-bored", "Bored", "Wants to play."), ("g05-sleepy", "Sleepy", "Wants to go to bed."), ("g06-sad", "Sad", "Left alone too long."), ("g07-refuses", "Saying no", "And why.")]),
 ("holidays", "Holidays", "A little world beside the notch, all day long.", [
  ("m01-newYear", "New Year", "31 December and 1 January."), ("m02-valentine", "Valentine's Day", "14 February."), ("m03-ramadan", "Ramadan", "The whole month."), ("m04-eidFitr", "Eid al-Fitr", "3 days."), ("m05-easter", "Easter", "Friday to Monday."), ("m06-orthodoxEaster", "Orthodox Easter", "Friday to Monday."), ("m07-eidAdha", "Eid al-Adha", "4 days."), ("m08-halloween", "Halloween", "31 October."), ("m09-christmas", "Christmas", "24 to 26 December."),
  ("m20-speeds", "With network use", "They keep their place."), ("m21-music", "With music", "Both sides in use."), ("m22-agent", "With an agent", "The border is the agent's."), ("m23-pet", "With a pet", "Among the pumpkins."), ("m24-alert", "With a pop-up", "It grows with it."), ("m09-christmas-open", "Open", "Along the lower edge.")]),
 ("home", "Home", "The widgets change with what is going on.", [
  ("e02-intro", "Who made it", "The very first time."), ("e01-welcome", "Welcome", "Asks what it may do."), ("f01-home", "A normal day", "Music and a timer."), ("f09-edit", "Arranging widgets", "The button at the top right."), ("q01-devices", "Devices and storage", "Next to Mac status."), ("q02-devices", "The same, small", "With network and music."), ("f10-update", "Update ready", "Button and red dot."), ("f11-updating", "Updating", "A few seconds."),
  ("f02-empty", "No widgets", "You removed them all."), ("f03-off", "Turned off", "For what you have not allowed."), ("f04-nothing", "Nothing playing", "Next to Mac status."), ("f05-strain", "Under strain", "Nearly everything is used up."), ("f06-loading", "Loading", "The first moment."), ("f07-paused", "Timer paused", "Next to the clock."), ("f08-nopet", "No pet yet", "Next to agents.")]),
 ("pages", "Other pages", "Clipboard, shelf, network and dev servers.", [
  ("i01-list", "Clipboard", "Text, link, colour, image."), ("i02-empty", "Clipboard, empty", ""), ("i03-off", "Clipboard, off", ""), ("j03-files", "Shelf", "Drag them out again, or AirDrop them."), ("j01-empty", "Shelf, empty", ""), ("j02-drop", "Dragging a file over it", ""),
  ("k01-network", "Internet speed", "Your line, your Mac and your apps."), ("k03-testing", "Testing", ""), ("k02-offline", "Offline", ""), ("k04-noanswer", "No answer", "The last numbers stay."), ("k05-loading", "Loading", ""), ("l01-servers", "Dev servers", "Stopping one asks first."), ("l02-none", "None running", ""), ("l03-loading", "Loading", ""), ("l04-off", "Turned off", ""), ("l04-addon", "An add-on", "An add-on, here one that counts glasses of water.")]),
]
NAMES = {f: t for _, _, _, l in STATES for f, t, _ in l}

# When its picture was taken, in seconds. A recording starts there, so that it goes on from what you see.
AT = {"a01-charging": 1.6, "a03-low": 1.6, "a04-offline": 1.6, "a06-airpodspro": 1.07, "a16-done": 1.8, "b11-waiting": 1.37, "c03-walk": 1.23, "c10-music": 1.5, "c13-hungry": 1.5, "c14-bored": 2, "c15-sleepy": 1.93, "m01-newYear": 5.2, "m02-valentine": 5.2, "m03-ramadan": 5.2, "m04-eidFitr": 5.2, "m05-easter": 5.2, "m06-orthodoxEaster": 5.2, "m07-eidAdha": 5.2, "m08-halloween": 5.2, "m09-christmas": 5.2, "n01-mouse": 1.07, "n03-drive": 1.13, "n07-volume": 1.73, "n09-mic": 1.13, "n10-camera": 1.17, "n11-storage": 1.6, "n12-hot": 1.6, "n16-vpn": 1.1, "o01-claude": 2.37, "o02-codex": 2.4, "o03-gemini": 2.4, "o04-cursor": 3.37, "o05-copilot": 2.47, "z1-tour": 2.07}

def size(f):
    """Width and height of a WebP picture, from its header."""
    b = (DOCS / "m" / (f + ".webp")).read_bytes()[:40]
    if b[12:16] == b"VP8 ": w, h = struct.unpack("<HH", b[26:30]); return w & 0x3FFF, h & 0x3FFF
    if b[12:16] == b"VP8L": n = struct.unpack("<I", b[21:25])[0]; return (n & 0x3FFF) + 1, (n >> 14 & 0x3FFF) + 1
    return int.from_bytes(b[24:27], "little") + 1, int.from_bytes(b[27:30], "little") + 1

def pic(f, title=None, still=False):
    """A recording where there is one. It plays while you can see it, or, on the page with all of them, while you point at it."""
    (w, h), t = size(f), html.escape(title or NAMES.get(f, f), quote=True)
    if (DOCS / "m" / (f + ".mp4")).exists():
        return f'<video class="clip" src="m/{f}.mp4" poster="m/{f}.webp" width="{w}" height="{h}" muted loop playsinline preload="none" tabindex="0" aria-label="{t}"{" data-still" if still else f' data-at="{AT[f]:g}"' if f in AT else ""}></video>'
    return f'<img src="m/{f}.webp" width="{w}" height="{h}" loading="lazy" alt="{t}">'

def row(title, text, *files, more=""):
    return f'<section class="row"><div><h2>{title}</h2><p>{text}</p>{more}</div><div class="pics">{"".join(f"<figure>{pic(f)}</figure>" for f in files)}</div></section>'

def page(name, title, about, body, home=False):
    here = lambda n: ' aria-current="page"' if n == name else ""
    menu = "".join(f'<a href="{n}.html"{here(n)}>{t}</a>' for n, t in MENU)
    (DOCS / f"{name}.html").write_text(f'''<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title}</title>
<meta name="description" content="{about}">
<meta property="og:title" content="{title}"><meta property="og:type" content="website"><meta property="og:description" content="{about}">
<meta property="og:image" content="{SITE}m/share.jpg"><meta name="twitter:card" content="summary_large_image">
<link rel="icon" href="immrsv.svg">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=DM+Sans:wght@400;500;600&family=Fraunces:opsz,wght@9..144,380&display=swap">
<link rel="stylesheet" href="site.css"></head><body>
<header><div class="in"><a class="logo" href="index.html" aria-label="Island by IMMRSV, home"><img src="immrsv.svg" alt="">IMMRSV</a>
<nav aria-label="Pages">{menu}</nav><a class="btn" href="download.html"{here("download")}>Download</a></div></header>
<main class="{"home" if home else "in"}">
{body}
</main>
<footer><div class="in"><a class="made" href="{IMMRSV}" aria-label="Made by IMMRSV"><img src="immrsv.svg" alt=""><span>IMMRSV</span></a>
<div class="links"><a href="{IMMRSV}">Made by IMMRSV</a><a href="states.html"{here("states")}>Every state</a><a href="privacy.html"{here("privacy")}>Privacy</a><a href="{REPO}">Code on GitHub</a><a href="{REPO}/blob/main/LICENSE">License</a></div>
<p>© 2026 IMMRSV. Names and marks of others only show which product is meant. Island is not affiliated with Apple, Anthropic, OpenAI, Google, Spotify, Cloudflare, or other products called Island. Names, songs and numbers in the pictures are made up.</p></div></footer>
<script src="site.js"></script></body></html>
''')

def head(title, text): return f'<div class="head"><h1>{title}</h1><p>{text}</p></div>'
def follow(name, text): return f'<a class="next" href="{name}.html"><span>Next</span>{text}</a>'

# ---------------------------------------------------------------- Home
def door(name, title, text, file): return f'<a class="door" href="{name}.html"><h2>{title}</h2><p>{text}</p>{pic(file)}</a>'
page("index", "Island by IMMRSV", "A free app that puts your MacBook's notch to use. Made by IMMRSV.", f'''
<div class="film"><video id="film" src="m/z1-tour.mp4" poster="m/z1-tour.webp" width="1520" height="780" muted loop playsinline preload="auto" tabindex="0" data-at="{AT["z1-tour"]:g}" aria-label="The island opening from the notch and going through its pages"></video><canvas width="1520" height="780" aria-hidden="true"></canvas></div>
<div class="hello"><h1>Island puts your MacBook's notch to use</h1><p>It shows what is going on, and opens when you point at it.</p>
<div class="go"><a class="btn big" href="download.html">Download for Mac</a></div><small>Free, and open to read. For macOS 15.6 or later.</small></div>
<div class="doors in">
{door("agents", "Agents", "See who is working and who needs you.", "o01-claude")}
{door("mac", "Your Mac", "From AirPods to a full disk.", "a06-airpodspro")}
{door("pets", "Pets", "A cat and a dog that need you a little.", "c02-putchy")}
{door("holidays", "Holidays", "A little world beside the notch.", "m09-christmas")}
</div>
<a class="inside in" href="inside.html"><h2>And there is more inside</h2><p>Music, a timer, your clipboard, a shelf for files.</p>{pic("f01-home")}</a>
''', home=True)

# ---------------------------------------------------------------- Agents
page("agents", "Agents in Island", "The notch glows in the colour of the AI agent at work and tells you when one needs you.", head("The border glows when an agent is at work", "Each in its own colour, so you know who it is without looking twice.")
 + row("Who is working", "Claude, Codex and Gemini, in their apps or in a terminal. If several work at once, their colours take turns.", "o01-claude", "o02-codex", "o03-gemini")
 + row("Who needs you", "Orange means that one is waiting for your answer. When one is done, it says so.", "b11-waiting", "a16-done")
 + row("Straight to the conversation", "Click an agent to go there: in its app, or in the terminal where it runs. Below them is how much of your Claude and Codex plan is used.", "h01-agents")
 + row("The others", "Cursor, Copilot, OpenCode, Qwen Code and Amp show up while they are open in a terminal.", "o04-cursor", "o05-copilot")
 + follow("mac", "What Island tells you about your Mac"))

# ---------------------------------------------------------------- Your Mac
page("mac", "Your Mac in Island", "Power, connections, devices, sound, camera and microphone, storage and heat, beside the notch.", head("What is happening on your Mac", "A few seconds beside the notch, then it is gone. Each has a switch.")
 + row("Power", "Plugged in, full, or time to find a charger.", "a01-charging", "a03-low")
 + row("Internet", "Lost and back, on another network, or through a VPN.", "a04-offline", "n16-vpn")
 + row("Devices", "AirPods, a mouse, a display, a drive. With their charge, if they tell it.", "a06-airpodspro", "n01-mouse", "n03-drive")
 + row("Sound", "The volume, right where you look.", "n07-volume")
 + row("Camera and microphone", "You see it when an app turns one on. Island uses neither.", "n09-mic", "n10-camera")
 + row("Running short", "Storage, memory or heat, before it becomes a problem.", "n11-storage", "n12-hot")
 + row("Whenever you want to know", "Point at the notch for the details.", "q01-devices")
 + follow("inside", "What is inside the island"))

# ---------------------------------------------------------------- Inside
page("inside", "Inside Island", "Home with widgets, clipboard history, a shelf for files, internet speed and dev servers.", head("Point at the notch and it opens", "Swipe with two fingers to go from one page to the next.")
 + row("Home", "Put on it what you like, in the size you like.", "f01-home", "f09-edit")
 + row("Clipboard", "The last 40 things you copied, also after a restart.", "i01-list")
 + row("Shelf", "Drag a file to the notch, and pick it up again in another app.", "j03-files")
 + row("Network", "How fast your internet is, and which app is using it.", "k01-network")
 + row("Dev servers", "For developers: what is running on your Mac, one click from the browser.", "l01-servers")
 + row("Your own", f"Something missing? Tell your AI agent, and it makes a tab or a widget for you. Updates never touch what you add. <a href=\"{REPO}#make-it-yours\">How add-ons work</a>", "l04-addon")
 + '''<section class="row"><div><h2>By hand</h2><p>The island never takes the keyboard from the app you are in.</p></div><dl class="keys">
<div><dt>Open or close</dt><dd>⌃⌥N</dd></div><div><dt>Clipboard</dt><dd>⌃⌥V, then ⌃⌥1 to ⌃⌥9</dd></div><div><dt>Next page</dt><dd>Swipe with two fingers</dd></div><div><dt>Settings, Quit</dt><dd>Right-click the island</dd></div></dl></section>'''
 + follow("pets", "Leo and Putchy"))

# ---------------------------------------------------------------- Pets
page("pets", "Pets in Island", "Leo the cat and Putchy the dog live at your notch.", head("Leo and Putchy", "A cat and a dog that live at your notch. Or neither: you choose.")
 + row("They keep you company", "They walk, nap and dance to your music, and wave when an agent needs you.", "c01-leo", "c10-music", "c03-walk")
 + row("They need you a little", "While you use your Mac they get hungry, bored and sleepy.", "c13-hungry", "c14-bored", "c15-sleepy")
 + row("Look after them", "Feed them, play, put them to bed. Over days of steady care they grow closer to you.", "g01-happy")
 + follow("holidays", "Island on a holiday"))

# ---------------------------------------------------------------- Holidays
days = [("m01-newYear", "New Year", "Fireworks over the city, the hours left, and the new year on its own legs."), ("m02-valentine", "Valentine's Day", "Hearts in the air, a tandem, and Cupid."), ("m03-ramadan", "Ramadan", "Lanterns, a caravan, and the drummer before dawn. With the day of the month."), ("m04-eidFitr", "Eid al-Fitr", "A Ferris wheel, kites and balloons."), ("m05-easter", "Easter", "A bunny that hides eggs, a hen and her chicks."), ("m06-orthodoxEaster", "Orthodox Easter", "Candles, a white church, and red eggs that meet."), ("m07-eidAdha", "Eid al-Adha", "Sheep and camels in the dunes."), ("m08-halloween", "Halloween", "Ghosts, bats, and a witch on her broom."), ("m09-christmas", "Christmas", "Falling snow, a snowmobile, and Santa.")]
page("holidays", "Holidays in Island", "On a holiday there is a little world beside your notch, all day long.", head("A little world beside the notch", "It is there all day, and now and then someone passes by. It makes room for everything else. Pick the holidays that are yours.")
 + '<div class="days">' + "".join(f"<figure>{pic(f)}<figcaption><h2>{t}</h2><p>{w}</p></figcaption></figure>" for f, t, w in days) + "</div>"
 + '<p class="note">Ramadan and Eid follow the Umm al-Qura calendar, which can differ from your country by a day.</p>'
 + follow("download", "Get Island"))

# ---------------------------------------------------------------- Download
page("download", "Download Island", "Download Island for Mac. Free, for macOS 15.6 or later.", f'''<div class="head"><h1>Get Island</h1><p>Free. For Apple silicon and Intel, on macOS 15.6 or later.</p>
<div class="go"><a class="btn big" href="{DMG}">Download Island for Mac</a></div></div>
<section class="row"><div><h2>Install it</h2><p>No account, no Terminal, nothing else to install.</p></div><ol class="steps">
<li><b>Open the download</b> and drag Island onto Applications.</li>
<li><b>Open Island</b> from Applications. macOS says it could not check it. Press Done.</li>
<li><b>Allow it, once.</b> In System Settings, under Privacy & Security, scroll down and press Open Anyway.</li></ol></section>
<section class="row"><div><h2>Why macOS asks</h2></div><div><p>Apple only vouches for apps from its paid developer program, and Island is not in it yet. Everything in Island is <a href="{REPO}">open for anyone to read</a>. Later updates do not ask again.</p></div></section>
<section class="row"><div><h2>Which Macs</h2></div><table><tbody>
<tr><td>MacBook with a notch, Apple silicon, macOS 26</td><td>Tested</td></tr>
<tr><td>macOS 15.6 or later, Intel, or no notch. Then it draws a small one</td><td>Should work</td></tr>
<tr><td>macOS 15.5 or older</td><td>No</td></tr></tbody></table></section>
<section class="row"><div><h2>For developers</h2><p>Build it yourself, or fork it and make it your own.</p></div><div>
<pre><code id="cmd">git clone {REPO}.git
cd immrsv-island && ./setup.sh</code></pre><button class="btn line" data-copy="cmd">Copy</button>
<p class="gap">Or tell your AI agent:</p><pre><code id="ask">Set up Island on my Mac from {REPO}. Follow its AGENTS.md.</code></pre><button class="btn line" data-copy="ask">Copy</button></div></section>''')

# ---------------------------------------------------------------- Privacy
def text(title, *lines): return f'<section class="row"><div><h2>{title}</h2></div><ul>{"".join(f"<li>{l}</li>" for l in lines)}</ul></section>'
page("privacy", "Privacy in Island", "What Island reads, what it sends, and what is off until you turn it on.", head("It asks first", "No account and no tracking. Nothing about you goes to IMMRSV or anyone else.")
 + text("Off until you turn it on", "Following your AI agents", "Clipboard history", "What Music or Spotify plays", "Checking your internet speed by itself", "Opening when you log in")
 + text("Never leaves your Mac", "What you copy. The last 40 things are saved on your Mac, and what password managers mark as secret is skipped. Turning it off deletes them.", "What your agents write, your files, your pet and your settings.", "That a camera or microphone is on. Island only sees that, and uses neither.")
 + text("When it goes online", "Album covers, from Spotify.", "Speed tests, with Cloudflare.", "Once a day, to ask GitHub if there is a newer version. You can turn that off.", "They see your IP address, as any website does. For your Claude usage, Claude's own command asks Anthropic.")
 + row("Updates", "When there is one, an Update button appears next to the gear. Nothing is installed until you press it.", "f10-update"))

# ---------------------------------------------------------------- Every state
count = sum(len(l) for *_, l in STATES)
page("states", "Every state of Island", "Every state the island can be in, recorded from the real app.", head("Every state", f"All {count}, recorded from the real app. Point at one to see it move.")
 + '<nav class="kinds" aria-label="Kinds">' + "".join(f'<a href="#{k}">{t}</a>' for k, t, *_ in STATES) + "</nav>"
 + "".join(f'<section class="kind" id="{k}"><h2>{t}</h2><p>{w}</p><div class="all">' + "".join(f"<figure>{pic(f, still=True)}<figcaption><h3>{n}</h3>{f'<p>{x}</p>' if x else ''}</figcaption></figure>" for f, n, x in l) + "</div></section>" for k, t, w, l in STATES))
print(f"ok: website, {count} states")
