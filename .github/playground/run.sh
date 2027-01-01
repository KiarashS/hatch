#!/bin/bash
# run.sh <name> <Hatch.droplet>: installs the droplet in the Playground and uses it.
D="$(cd "$(dirname "$0")" && pwd)"; O="$D/out/$1"; mkdir -p "$O"
H="$HOME/Library/Application Support/Droppy Playground/Droplets/hatch"; U=droppy-playground://droplet/hatch
pkill -f "Droppy Playground.app"; sleep 1; rm -rf "$H"; mkdir -p "$H"; ditto "$2" "$H/Hatch.droplet"; rm -f /tmp/hatch-debug.txt
python3 "$D/server.py" "$O/events.txt" &
step() { echo "--- $1" >> "$O/events.txt"; echo "--- $1" >> /tmp/hatch-debug.txt; }
n=0; shot() { n=$((n+1)); screencapture -x "$O/$n-$1.png"; }
say() { osascript -e "tell application \"System Events\" to keystroke \"$1\"" 2>&1; }
I=/tmp/input; read W HH < <($I size); C=$((W/2))
open -a "$APP"; sleep 10
step "control: type in a normal field"; $I click 280 97; sleep 1; $I type "ab"; say "cd"; sleep 1; shot control
step show; open "$U/show"; sleep 3; shot shelf
step "click the tile"; $I click $C 85; sleep 4; shot page; sleep 3; shot page-later
step "click box"; $I click $C 200; sleep 1; $I type "one"; say "ONE"; sleep 1; shot typed
step "click box again"; $I click $C 210; sleep 1; $I type "two"; say "TWO"; sleep 1; shot typed-again
step scroll; $I scroll -40; sleep 1
step "click link"; $I click $C 400; sleep 1; shot link
step "click outside"; $I click 900 600; sleep 2; shot outside
step "open by link"; open "$U/open?url=http://127.0.0.1:8123/"; for t in 1 2 3; do sleep 2; shot bylink; done
step end
echo "===== $1 events"; cut -c1-200 "$O/events.txt"; echo "===== $1 debug"; cut -c1-500 /tmp/hatch-debug.txt; cp /tmp/hatch-debug.txt "$O/"
pkill -f server.py
