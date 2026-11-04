#!/usr/bin/env bash
# tests/pin/library_check.sh <library>: the library check (game/MIGRATION.md, "How the
# pins are made"). Every .tja under <library> goes through the old parser
# (tests/pin/old_chart.gd, all in one Godot run) and the core (tools/run --dump-at 0
# --dump-fields chart.), and the two dumps are compared with tools/pin_diff.
# Read only: no library content is copied into the repo (LAYOUT-12); dumps live in a
# temp folder that is removed at the end (KEEP=1 keeps it, its path is printed).
# One line per chart:  match|differ|old-failed|core-refused  <path>  [first difference]
# then a summary. Needs `make` done (tools/run, tools/pin_diff). Exit 0 if all match.
set -u
[ $# -eq 1 ] && [ -d "$1" ] || { echo "usage: library_check.sh <library folder>" >&2; exit 2; }
root=$(cd "$(dirname "$0")/../.." && pwd)
lib=$(cd "$1" && pwd)
cd "$root"
GODOT=${GODOT:-godot}
if [ ! -f .godot/global_script_class_cache.cfg ]; then
	"$GODOT" --headless --path . --import > /dev/null 2>&1 || true
fi
tmp=$(mktemp -d)
[ -n "${KEEP:-}" ] || trap 'rm -rf "$tmp"' EXIT
[ -n "${KEEP:-}" ] && echo "dumps kept in $tmp" >&2

find "$lib" -type f -iname '*.tja' | LC_ALL=C sort > "$tmp/list"
total=$(wc -l < "$tmp/list")
mkdir "$tmp/old"
"$GODOT" --headless --path . --script res://tests/pin/old_chart.gd \
	-- --batch "$tmp/list" "$tmp/old" > /dev/null 2> "$tmp/godot.err"

match=0; differ=0; oldfail=0; refused=0; i=0
while IFS= read -r chart; do
	i=$((i + 1))
	old="$tmp/old/$i.old"
	if [ ! -f "$old" ] || [ "$(tail -n 1 "$old")" != done ]; then
		echo "old-failed $chart"; oldfail=$((oldfail + 1)); continue
	fi
	sed -i -e '$d' -e '1s/^tick 1$/tick 0/' "$old"   # the core dumps "tick 0" at --dump-at 0
	if ! tools/run --data data --chart "$chart" --ticks 0 --dump-at 0 --dump-fields chart. \
			> "$tmp/core" 2> "$tmp/core.err"; then
		echo "core-refused $chart  $(head -n 1 "$tmp/core" "$tmp/core.err" | tr '\n' ' ')"
		refused=$((refused + 1)); continue
	fi
	if d=$(tools/pin_diff "$tmp/core" "$old" 2>&1); then
		echo "match $chart"; match=$((match + 1))
	else
		echo "differ $chart  $(echo "$d" | head -n 1)"
		differ=$((differ + 1))
		[ -n "${KEEP:-}" ] && cp "$tmp/core" "$tmp/$i.core"
	fi
done < "$tmp/list"

echo "summary: $total charts, $match match, $differ differ, $refused core-refused, $oldfail old-failed"
[ -s "$tmp/godot.err" ] && { echo "godot stderr:"; head -n 20 "$tmp/godot.err"; }
[ $((differ + refused + oldfail)) -eq 0 ]
