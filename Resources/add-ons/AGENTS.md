# Making add-ons for Island

Island is an app for the MacBook notch. This folder is where a person's own tabs, widgets and alerts live:

```
~/Library/Application Support/Island/Add-ons
```

**Everything that someone wants to add to Island belongs here, not in Island's own code.** Updates replace the app and its code. They never touch this folder, except for this file, which Island keeps up to date.

## The rules

1. One folder for each add-on, named with letters, digits and dashes. All its files stay inside it.
2. Never change another add-on, or Island itself, to make one work.
3. Before you change one that exists, read all of it. Keep its `data` folder: that is the person's.
4. An add-on is off until the person turns it on in Island, under Settings, Add-ons. Do not turn it on for them unless they told you to.
5. Say what it does before you write one that reads private things, uses the internet or costs money. Never put a password or a key in it: read keys from the keychain with `security find-generic-password`.

## Start here

```bash
mkdir -p ~/Library/Application\ Support/Island/Add-ons; cd ~/Library/Application\ Support/Island/Add-ons
mkdir my-thing          # with an addon.json and a program in it
./my-thing/run.sh start # try it by hand: it has to print one JSON object and end
open -g -b com.moe.island island://add-ons   # Island looks at the folder again and shows its switch
```

Working on one that is on: Island runs your program from disk each time, so a change shows at the next run. After changing `addon.json`, use `open -g -b com.moe.island island://add-ons/reload`. If something is wrong, Settings, Add-ons says what.

`water` is a small example that has everything.

## addon.json

```json
{
  "name": "Water",
  "icon": "drop.fill",
  "about": "Counts your glasses",
  "run": "water.sh",
  "every": 600,
  "tab": { "height": 158 },
  "widget": true
}
```

| Key | What it is |
|---|---|
| `name`, `icon`, `about` | The icon is the name of an SF Symbol |
| `run` | The program, in any language. A script that is not executable is started by its ending: `.sh`, `.py`, `.js`, `.rb`, `.swift`, `.zsh` |
| `every` | Seconds between two runs. Leave it out if nothing changes by itself. While nobody looks, it is never less than 5, and three times as long when the Mac saves power |
| `tab` | `true`, or its `height` in points, 100 to 360. With `"page": "index.html"` it is a web page |
| `widget` | `true` if it can be on Home. The person adds it there |

## The program

It runs in its own folder with one of these, prints **one JSON object**, and ends within 20 seconds:

| Arguments | When |
|---|---|
| `start` | Island started, or the add-on was turned on |
| `tick` | `every` seconds went by |
| `open` | Its tab was opened |
| `press <action>` | A button or row was pressed. For a switch, `on` or `off` follows |

What it prints replaces what was there. If it prints nothing, everything stays. Print errors to stderr and end with a code that is not 0: Settings then shows the last line. `bash`, `osascript` and `curl` are on every Mac; `python3` and `node` are not, so check first.

```json
{
  "tab": ["blocks"],
  "widget": ["blocks: two fit in a small one, more in a large one"],
  "notch": { "icon": "drop.fill", "text": "3/8", "tint": "blue" },
  "alert": { "icon": "drop.fill", "title": "Water", "value": "Done", "tint": "blue", "seconds": 3, "glow": true }
}
```

All four are optional. `notch` is a few letters beside the notch. It shows only while there is room: not next to network speeds and a pet together, for example. `alert` slides out of the notch once. The same alert again shows only after a run without it.

## Blocks

| `type` | Uses |
|---|---|
| `title`, `text` | `text`, `tint` |
| `row` | `text`, `detail`, `value`, `icon`, `tint`, and `action` or `open` if it can be pressed |
| `button` | `text`, `icon`, `tint`, `action` or `open` |
| `toggle` | `text`, `detail`, `icon`, `on`, `action` |
| `bar` | `text`, `value`, `level` from 0 to 1, `tint` |
| `chart` | `values`, a list of numbers, `tint` |
| `image` | `image`, a file in the folder, and `text` that describes it |
| `columns` | `columns`, a list of up to 4 lists of blocks |
| `space` | nothing |

`open` is a web address. `tint` is `blue`, `purple`, `green`, `orange`, `red`, `pink`, `yellow`, `teal`, `gray`, `white` or `#RRGGBB`. What Island does not know, it leaves out.

## A web page as the tab

For anything the blocks cannot do. Name it in `tab.page`. The page is 592 points wide, on black, with its files next to it.

```js
const answer = await island.run("add", "2")   // runs the program with: press add 2, and gives back its JSON
```

`run` in `addon.json` is only needed for this. Links open in the browser. The page is loaded when its tab opens and thrown away some time after, so keep things with the program, not in the page. Do not load scripts from the internet.

## Make it fit

- The island is `#000000`. White text, quiet greys, and a colour only for what means something.
- One idea on a tab. A widget says one thing.
- Nobody can type on the island: it never takes the keyboard. Ask with `osascript -e 'display dialog …'`, or let the person edit a file.
- It runs all day. Ask the internet as rarely as you can, and never animate a page without end.
