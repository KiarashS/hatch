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
step "click the tile"; open "$U/show"; sleep 2; shot shelf; $I click $C 85; sleep 5; shot page
step "type, no click"; $I type "zero"; sleep 1
step "click box"; $I click $B; sleep 1; $I type "onex"; $I key 51; sleep 1; $I type "y"; sleep 1
step "copy and paste"; $I key 0 cmd; $I key 8 cmd; $I key 124; $I key 9 cmd; sleep 1; shot pasted
step scroll; $I scroll -40; sleep 1
step "pin, click outside"; $I click $PIN; sleep 2; shot pinned; $I click $OUT; sleep 3; shot pinned-outside
step "pinned, click box"; $I click $B; sleep 1; $I type "two"; sleep 1; $I click $B; sleep 1; $I type "three"; sleep 1; shot pinned-typed
step "pinned, close"; $I click 820 43; sleep 3; shot pinned-closed
step "hidden, shortcut"; open "$U/later"; sleep 7; shot shortcut; $I type "four"; sleep 1
step "pinned without keyboard, click outside"; $I click $OUT; sleep 2; shot pinned-nokey-outside
step "shortcut, click box"; $I click $B; sleep 1; $I type "five"; sleep 1; $I click $B; sleep 1; $I type "six"; $I key 51; sleep 1; shot shortcut-typed
step "unpin, click outside"; $I click $PIN; sleep 2; shot unpinned; $I click $OUT; sleep 2; shot unpinned-outside
step "open by link"; open "$U/open?url=http://127.0.0.1:8123/"; sleep 1; shot bylink; sleep 4; shot bylink
step "user opens the notch"; $I click $OUT; sleep 2; $I click $C 3; sleep 2; shot notch
step end
echo "===== $1 events"; cut -c1-200 "$O/events.txt"; echo "===== $1 debug"; cut -c1-500 /tmp/hatch-debug.txt; cp /tmp/hatch-debug.txt "$O/"
pkill -f server.py
