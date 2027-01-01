#!/bin/bash
# run.sh <name> <Hatch.droplet>: installs the droplet in the Playground and uses it.
D="$(cd "$(dirname "$0")" && pwd)"; O="$D/out/$1"; mkdir -p "$O"
H="$HOME/Library/Application Support/Droppy Playground/Droplets/hatch"; U=droppy-playground://droplet/hatch
pkill -f "Droppy Playground.app"; sleep 1; rm -rf "$H"; mkdir -p "$H"; ditto "$2" "$H/Hatch.droplet"; rm -f /tmp/hatch-debug.txt
python3 "$D/server.py" "$O/events.txt" &
step() { echo "--- $1" >> "$O/events.txt"; echo "--- $1" >> /tmp/hatch-debug.txt; }
n=0; shot() { n=$((n+1)); screencapture -x "$O/$n-$1.png"; }
say() { osascript -e "tell application \"System Events\" to keystroke \"$1\"" 2>&1; }
I=/tmp/input; read W HH < <($I size); C=$((W/2)); T=479; [ "$1" = old ] && T=405
open -a "$APP"; sleep 10
B="$C 200"; OUT="900 600"; PIN="782 43"; $I click 600 200; $I key 13 cmd; sleep 1; $I move $C 60; sleep 1; shot desk
type() { $I type "$1"; sleep 1; }
step "plain window"; swiftc -o /tmp/window "$D/window.swift" && (/tmp/window & sleep 6; shot window; $I click 400 500; sleep 1; shot window-clicked; pkill -f /tmp/window); sleep 1
step "click the tile"; $I move $C 60; open "$U/show"; sleep 2; shot shelf; $I click $T 88; sleep 5; shot page
step "click box"; $I click $B; sleep 2; shot clicked
step "slow typing"; for c in o n e t w; do $I type $c; sleep 1.3; done; shot typed
step "fast typing"; type quick
step "backspace"; $I key 51; sleep 1; $I key 51; sleep 1
step "one-line field"; $I click 400 300; sleep 1; for c in a b c d; do $I type $c; sleep 1.3; done; shot field
step "one-line field, tab back"; $I key 48 shift; sleep 1; type t
step "form"; $I click 213 178; sleep 3; shot form; for c in n e w s; do $I type $c; sleep 1.3; done; shot form-typed; $I key 53; sleep 2; shot form-closed
step "after form"; $I click $B; sleep 1; for c in x y z; do $I type $c; sleep 1.3; done
step "pinned"; $I click $PIN; sleep 2; $I click $B; sleep 1; for c in p i n; do $I type $c; sleep 1.3; done; shot pinned
step "away and back"; $I click $OUT; sleep 4; $I click $B; sleep 1; for c in b a c k; do $I type $c; sleep 1.3; done; shot back
step "find"; $I click $B; sleep 1; $I key 3 cmd; sleep 2; shot find; for c in b o x q; do $I type $c; sleep 1; done; shot find-typed; $I key 53; sleep 1; for c in 1 2; do $I type $c; sleep 1; done; shot find-closed
step "address"; $I key 37 cmd; sleep 2; shot address; $I type 127.0.0.1:8123/typed; sleep 1; shot address-typed; $I key 36; sleep 4; shot address-gone; for c in 3 4; do $I type $c; sleep 1; done
step "next site"; $I key 48 ctrl; sleep 5; shot next-site; $I type n; sleep 1; $I click 213 92; sleep 3; for c in 5 6; do $I type $c; sleep 1; done; shot first-site
step "shortcut, no click"; $I click 820 43; sleep 2; open -g "$U/later"; sleep 6; $I type s; sleep 1; $I click $B; sleep 1; for c in 7 8; do $I type $c; sleep 1; done; shot end
step "menu"; $I click 740 43; sleep 2; shot menu; $I key 53; sleep 1; for c in 9 0; do $I type $c; sleep 1; done
step end
echo "===== $1 events"; cut -c1-200 "$O/events.txt"; echo "===== $1 debug"; cut -c1-3500 /tmp/hatch-debug.txt; cp /tmp/hatch-debug.txt "$O/"
pkill -f server.py
