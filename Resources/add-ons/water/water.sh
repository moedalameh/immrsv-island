#!/bin/bash
# Counts glasses of water for today. Island runs this with start, tick, open or press, and shows the JSON it prints.
goal=8
mkdir -p data
today="data/$(date +%F)"
n=$(cat "$today" 2>/dev/null || echo 0)

case "$1 $2" in
  "press add") n=$((n + 1)) ;;
  "press undo") [ "$n" -gt 0 ] && n=$((n - 1)) ;;
esac
[ "$1" = press ] && echo "$n" > "$today"

# The last seven days, for the chart.
week=""
for back in 6 5 4 3 2 1 0; do
  week="$week$(cat "data/$(date -v-${back}d +%F)" 2>/dev/null || echo 0),"
done

alert=""
[ "$1 $2" = "press add" ] && [ "$n" = "$goal" ] && alert='"alert": {"icon": "drop.fill", "title": "Water", "value": "Done for today", "tint": "blue", "glow": true},'

bar="{\"type\": \"bar\", \"text\": \"Water\", \"value\": \"$n of $goal glasses\", \"level\": $(awk "BEGIN { print $n / $goal }"), \"tint\": \"blue\"}"
buttons='{"type": "columns", "columns": [[{"type": "button", "icon": "plus", "text": "A glass", "action": "add"}], [{"type": "button", "icon": "arrow.uturn.backward", "text": "Undo", "action": "undo"}]]}'

cat <<JSON
{
  $alert
  "tab": [$bar, {"type": "chart", "values": [${week%,}], "tint": "blue"}, $buttons],
  "widget": [$bar, {"type": "button", "icon": "plus", "text": "A glass", "action": "add"}],
  "notch": {"icon": "drop.fill", "text": "$n/$goal", "tint": "blue"}
}
JSON
