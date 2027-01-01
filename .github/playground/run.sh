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
B="$C 200"; OUT="900 600"; PIN="782 43"; $I click 600 200; $I key 13 cmd; sleep 1; $I move $C 60; sleep 1; shot desk
type() { $I type "$1"; sleep 1; }
step "open by link, not pinned"; open "$U/open?url=http://127.0.0.1:8123/"; sleep 2; shot link; sleep 4; shot link-later; $I click 820 43; sleep 2
step "click the tile"; $I move $C 60; open "$U/show"; sleep 2; $I click $C 85; sleep 5; shot page
step "type, no click"; type zero
step "click box"; $I click $B; sleep 1; type onex; $I key 51; sleep 1; type y
step "copy and paste"; $I key 123 shift; $I key 123 shift; sleep 1; $I key 8 cmd; sleep 1; echo "clipboard $(pbpaste)" >> "$O/events.txt"; $I key 124; sleep 1; $I key 9 cmd; sleep 1; type z
step "select all"; $I key 0 cmd; sleep 1; $I key 8 cmd; sleep 1; echo "clipboard $(pbpaste)" >> "$O/events.txt"; type w
step "cut and undo"; $I key 123 shift; $I key 7 cmd; sleep 1; $I key 6 cmd; sleep 1; type v; shot pasted
step scroll; $I scroll -40; sleep 1
step "click outside"; $I click $OUT; sleep 2; shot outside
step "hidden, shortcut"; open -g "$U/later"; sleep 6; shot shortcut
step "shortcut, click box"; $I click $B; sleep 1; type four; shot shortcut-typed
step "pin"; $I click $PIN; sleep 2; shot pinned; $I click $B; sleep 1; type five
step "pinned, click outside"; $I click $OUT; for t in 1 2 3 4; do shot pinned-outside; done; sleep 2; shot pinned-outside-later
step "pinned, type again"; $I click $B; sleep 1; type six; shot pinned-typed
step "pinned, click outside twice"; $I click $OUT; sleep 2; $I click $OUT; sleep 2; shot pinned-outside-twice
step "pinned, close"; $I click 820 43; sleep 3; shot pinned-closed
step end
echo "===== $1 events"; cut -c1-200 "$O/events.txt"; echo "===== $1 debug"; cut -c1-500 /tmp/hatch-debug.txt; cp /tmp/hatch-debug.txt "$O/"
pkill -f server.py
