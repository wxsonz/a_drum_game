#!/usr/bin/env bash
# tests/pin/make_run_pins.sh: remakes every tests/game/pin_run_*/expected.dump from the OLD
# play rules (tests/pin/old_run.gd over scripts/player.gd). Run it from anywhere.
# The inputs (chart.tja, replay.txt, fields.txt) come from tests/pin/make_run_inputs.py.
set -eu
root=$(cd "$(dirname "$0")/../.." && pwd)
cd "$root"
GODOT=${GODOT:-godot}

# a fresh checkout has no class cache (.godot/), and the autoloads need it
if [ ! -f .godot/global_script_class_cache.cfg ]; then
	"$GODOT" --headless --path . --import > /dev/null 2>&1 || true
fi

# a run that ends saves history and notes under user://: give Godot an empty one
xdg=$(mktemp -d)
trap 'rm -rf "$xdg"' EXIT

n=0
for dir in tests/game/pin_run_*/; do
	dir=${dir%/}
	[ -f "$dir/replay.txt" ] || { echo "make_run_pins: $dir has no replay.txt" >&2; exit 1; }
	out=$(mktemp)
	err=$(mktemp)
	if ! XDG_DATA_HOME="$xdg" "$GODOT" --headless --path . res://tests/pin/old_run.tscn \
			-- "$dir/replay.txt" > "$out" 2> "$err"; then
		echo "make_run_pins: godot failed on $dir" >&2
		cat "$err" >&2
		rm -f "$out" "$err"
		exit 1
	fi
	# a script error still exits 0: no dump, or anything on stderr, is a failure
	if [ -s "$err" ] || ! grep -q '^tick [0-9]*$' "$out"; then
		echo "make_run_pins: bad output for $dir" >&2
		cat "$err" "$out" >&2
		rm -f "$out" "$err"
		exit 1
	fi
	# drop Godot's banner and the run's log row (everything before "tick N")
	sed -n '/^tick [0-9]*$/,$p' "$out" > "$dir/expected.dump.new"
	mv "$dir/expected.dump.new" "$dir/expected.dump"
	rm -f "$out" "$err"
	echo "pinned $dir ($(wc -l < "$dir/expected.dump") lines)"
	n=$((n + 1))
done
echo "make_run_pins: $n runs"
