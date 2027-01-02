#!/bin/bash
# Sets up Island on this Mac. Never asks anything, so an AI agent can run it. See AGENTS.md.
#
#   ./setup.sh                     check this Mac, build, install to ~/Applications, start
#   ./setup.sh --certificate       the same, signed with your own Apple Development certificate
#   ./setup.sh --check             only say whether this Mac is supported; changes nothing
#   ./setup.sh --set key=value …   change settings of the installed Island (--set alone lists them)
#   ./setup.sh --uninstall         remove Island; your settings stay
#
# Lines start with ok, warn, need or fail. Exit codes: 0 fine (read the warnings), 1 something went wrong,
# 2 this Mac is not supported, 3 a tool has to be installed first.
set -uo pipefail
cd "$(dirname "$0")"
ID=com.moe.island
APP="$HOME/Applications/Island.app"

id_of() { plutil -extract CFBundleIdentifier raw "$1/Contents/Info.plist" 2>/dev/null; }
# The downloaded app is in /Applications. Then that is the one to change, so there are never two.
[ ! -d "$APP" ] && [ "$(id_of /Applications/Island.app)" = $ID ] && APP=/Applications/Island.app
WHERE="~/Applications"; [ "$APP" = /Applications/Island.app ] && WHERE=/Applications
BIN="$APP/Contents/MacOS/Island"
# By its full path: other apps are called Island too.
pids() { ps -axo pid=,command= | awk -v b="$BIN" '{p=$1; sub(/^ *[0-9]+ /,"")} index($0,b)==1 {print p}'; }
stop() { local p; p=$(pids); [ -z "$p" ] && return 0; kill $p 2>/dev/null; for _ in 1 2 3 4 5 6 7 8 9 10; do [ -z "$(pids)" ] && return 0; sleep 0.2; done; }
start() { open -g "$APP" && for _ in 1 2 3 4 5 6 7 8 9 10; do [ -n "$(pids)" ] && sleep 1 && [ -n "$(pids)" ] && return 0; sleep 0.3; done; return 1; }

check() {
  local bad=0
  [ "$(uname -s)" = Darwin ] || { echo "fail: Island is for Mac laptops. It does not run on $(uname -s)."; return 2; }
  local v; v=$(sw_vers -productVersion); local major=${v%%.*}
  if [ "$major" -ge 26 ]; then echo "ok: macOS $v"
  elif [ "$major" -eq 15 ]; then echo "warn: macOS $v. Island is made to run on it but has only been tested on macOS 26."
  else echo "fail: macOS $v is too old. Island needs macOS 15.6 or later (tested on macOS 26)."; bad=2; fi

  if [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ]; then echo "ok: Apple silicon ($(sysctl -n machdep.cpu.brand_string))"
  else echo "warn: Intel Mac. Island builds for Intel but has never been tested on one."; fi

  case "$(osascript -l JavaScript -e 'ObjC.import("AppKit"); const s = $.NSScreen.screens; let n = 0; for (let i = 0; i < s.count; i++) if (s.objectAtIndex(i).safeAreaInsets.top > 0) n++; s.count == 0 ? "none" : n > 0 ? "yes" : "no"' 2>/dev/null)" in
    yes) echo "ok: this screen has a notch" ;;
    no) echo "warn: no screen with a notch is on (no notch, or the lid is closed). Island draws a small black one at the top of the main screen, over the middle of the menu bar." ;;
    *) echo "warn: could not look at the screen. Run this from a logged-in session, not over SSH." ;;
  esac

  if [ -d "$APP" ] && [ "$(id_of "$APP")" != $ID ]; then echo "fail: $APP is a different app with the same name. Move it first."; bad=1; fi
  if [ -d /Applications/Island.app ] && [ "$(id_of /Applications/Island.app)" != $ID ]; then echo "warn: another app called Island is in /Applications. This one is separate and leaves it alone."; fi
  [ $bad = 0 ] || return $bad

  # Asking for swift without the tools opens a window, so look for them first.
  if ! xcode-select -p >/dev/null 2>&1; then
    echo "need: Apple's Command Line Tools. Run: xcode-select --install   (a window opens; the person has to click Install), then run this again."; return 3
  fi
  local s; s=$(swift --version 2>/dev/null | sed -nE 's/.*Swift version ([0-9]+\.[0-9]+).*/\1/p' | head -1)
  if [ -z "$s" ] || [ "$(printf '%s\n6.2\n' "$s" | sort -t. -k1,1n -k2,2n | head -1)" != 6.2 ]; then
    echo "need: Swift 6.2 or later; this Mac has ${s:-none}. Update the Command Line Tools or Xcode in System Settings, Software Update (macOS 15.6 or later)."; return 3
  fi
  echo "ok: Swift $s"
}

KEYS="agents:watchesAgents ask-claude-usage:asksUsage music:showsMusic open-at-login:openAtLogin dev-servers:listsServers power-alerts:powerAlerts network-alerts:networkAlerts
audio-alerts:audioAlerts device-alerts:deviceAlerts volume-alerts:volumeAlerts recording-alerts:recordingAlerts health-alerts:healthAlerts language-alerts:languageAlerts
shortcuts:usesShortcuts shelf-on-drag:shelfOnDrag open-on-hover:openOnHover speeds-by-notch:showSpeeds speeds-in-bits:useBits clipboard-history:clipboardEnabled keep-clipboard:keepsClipboard copy-alerts:copyAlerts
track-alerts:trackAlerts agents-by-notch:showAgents agent-alerts:agentAlerts edge-light:edgeLight pet-by-notch:petByNotch
pet-reminders:petReminders check-speed:checksSpeed check-updates:checksUpdates trackpad-taps:haptics"
WIDGETS="media mac pet network timer agents usage clock clipboard devices"
ADDONS="$HOME/Library/Application Support/Island/Add-ons"
widgets_added() { local f; for f in "$ADDONS"/*/addon.json; do [ -f "$f" ] && [ "$(plutil -extract widget raw "$f" 2>/dev/null)" = true ] && printf 'addon.%s ' "$(basename "$(dirname "$f")")"; done; }
list_settings() {
  echo "on or off:"; for k in $KEYS; do echo "  ${k%%:*}"; done
  echo "pet=leo (a cat), putchy (a dog) or none"
  echo "power=automatic (does less when the Mac needs it), normal (everything stays on) or saving (always does less)"
  echo "home=widgets from left to right, for example home=pet,network,timer. Choose from: $WIDGETS $(widgets_added)"
  echo "add-ons=the ones that are on, for example add-ons=water,weather, or none. Only on the person's word: an add-on is a program"
}
# Everything is checked before anything is written.
set_all() {
  [ $# = 0 ] && { list_settings; return 0; }
  [ "$(id_of "$APP")" = $ID ] || { echo "fail: Island is not installed. Run ./setup.sh first."; return 1; }
  local a k v key x n run=() pass
  for pass in check write; do
    [ $pass = write ] && stop
    for a in "$@"; do
      k=${a%%=*}; v=${a#*=}
      case "$k" in
        pet) case "$v" in leo|putchy) ;; none) v="" ;; *) echo "fail: pet is leo, putchy or none"; return 1 ;; esac
             [ $pass = write ] && defaults write $ID pet -string "$v" ;;
        power) case "$v" in automatic|normal|saving) ;; *) echo "fail: power is automatic, normal or saving"; return 1 ;; esac
             [ $pass = write ] && defaults write $ID powerUse -string "$v" ;;
        add-ons) run=(); for x in $(echo "$v" | tr ',' ' '); do [ "$x" = none ] && continue
               [ -f "$ADDONS/$x/addon.json" ] || { echo "fail: there is no add-on called $x in $ADDONS"; return 1; }; run+=("$x"); done
             [ $pass = write ] && defaults write $ID addOns -array ${run[@]+"${run[@]}"} ;;
        home) n=0; run=(); for x in $(echo "$v" | tr ',' ' '); do
               case " $WIDGETS $(widgets_added) " in *" $x "*) run+=("$x"); case $x in media|mac|pet) n=$((n+2)) ;; *) n=$((n+1)) ;; esac ;; *) echo "fail: no widget is called $x. Choose from: $WIDGETS"; return 1 ;; esac; done
             [ $n -ge 1 ] && [ $n -le 4 ] || { echo "fail: that does not fit. Home has 4 places; media, mac and pet take 2 each, the others 1"; return 1; }
             [ $pass = write ] && defaults write $ID homeWidgets -array "${run[@]}" ;;
        *) key=""; for x in $KEYS; do [ "${x%%:*}" = "$k" ] && key=${x#*:}; done
           [ -n "$key" ] || { echo "fail: there is no setting called $k"; list_settings; return 1; }
           case "$v" in on|true|yes) v=true ;; off|false|no) v=false ;; *) echo "fail: $k is on or off"; return 1 ;; esac
           [ $pass = write ] && defaults write $ID "$key" -bool $v ;;
      esac
    done
  done
  start && echo "ok: changed $*" || { echo "fail: Island did not start again"; return 1; }
}

install() {
  check || return $?
  echo "Building. This takes about a minute the first time."
  mkdir -p build
  if ! scripts/build.sh "$@" > build/setup.log 2>&1; then tail -25 build/setup.log; echo "fail: the build did not work. The whole log is in build/setup.log."; return 1; fi
  mkdir -p "$HOME/Applications"
  stop
  rm -rf "$APP" && ditto build/Island.app "$APP" || { echo "fail: could not copy to $APP"; return 1; }
  codesign --verify --strict "$APP" || { echo "fail: the installed app is damaged"; return 1; }
  start || { echo "fail: Island was installed but did not start"; return 1; }
  echo "ok: Island is installed in $WHERE and running"
  echo "ok: Made by IMMRSV, https://moe-alameh.immrsv.app/"
}

uninstall() {
  [ -d "$APP" ] || { echo "ok: Island is not installed"; return 0; }
  [ "$(id_of "$APP")" = $ID ] || { echo "fail: $APP is a different app with the same name. Nothing was removed."; return 1; }
  stop; rm -rf "$APP" "$HOME/Library/Application Support/Island/Clipboard"
  echo "ok: Island was removed, and the clipboard history with it. Settings, pets and add-ons are kept, for if it comes back. To remove those too: defaults delete $ID"
}

case "${1:-}" in
  "") install ;;
  --certificate) install --certificate ;;
  --check) check ;;
  --set) shift; set_all "$@" ;;
  --uninstall) uninstall ;;
  -h|--help) sed -n '2,13s/^# \{0,1\}//p' "$0" ;;
  *) echo "fail: $1 is not an option"; sed -n '2,13s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
