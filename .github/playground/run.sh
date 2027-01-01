#!/bin/bash
# run.sh <name> <Hatch.droplet>: installs the droplet in the Playground and uses it.
D="$(cd "$(dirname "$0")" && pwd)"; O="$D/out/$1"; mkdir -p "$O"; A="Droppy Playground"
H="$HOME/Library/Application Support/Droppy Playground/Droplets/hatch"
pkill -f "Droppy Playground.app" ; sleep 2; rm -rf "$H"; mkdir -p "$H"; ditto "$2" "$H/Hatch.droplet"; rm -f /tmp/hatch-debug.txt
pkill -f server.py; python3 "$D/server.py" "$O/events.txt" & 
step() { echo "--- $1" >> "$O/events.txt"; echo "--- $1" >> /tmp/hatch-debug.txt; }
shot() { screencapture -x "$O/$1.png"; }
I=/tmp/input; read W HH < <($I size); echo "display $W x $HH"
open -a "$APP"; sleep 9; shot 1-launched
step open
for try in 1 2 3 4; do
  open "droppy-playground://droplet/hatch/open?url=http://127.0.0.1:8123/"; sleep 5
  grep -q loaded "$O/events.txt" && break; echo "not open yet ($try)"
done; sleep 2; shot 2-opened
step "type without clicking"; $I type "abc"; sleep 1
step "move"; $I move $((W/2+40)) 200; $I move $((W/2)) 250; sleep 1
step "click box"; $I click $((W/2)) 200; sleep 1; shot 3-clicked
step "type after click"; $I type "xyz"; sleep 1; shot 4-typed
step "scroll"; $I scroll -40; sleep 1
step "click link"; $I click $((W/2)) 430; sleep 1; shot 5-link
if [ "$1" = logging ]; then
  step focus; open "droppy-playground://droplet/hatch/focus"; sleep 1; $I type "FOC"; sleep 1
  step reveal; open "droppy-playground://droplet/hatch/reveal"; sleep 6; $I type "REV"; $I click $((W/2)) 200; sleep 1; $I type "RCL"; sleep 1; shot 6-reveal
fi
step "command A, C"; $I key 0 cmd; $I key 8 cmd; sleep 1
echo "===== $1 events"; cat "$O/events.txt"; echo "===== $1 debug"; cat /tmp/hatch-debug.txt
cp /tmp/hatch-debug.txt "$O/"; pkill -f server.py
