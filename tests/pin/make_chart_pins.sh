#!/usr/bin/env bash
# tests/pin/make_chart_pins.sh: remakes every tests/game/pin_chart_*/expected.dump
# from the OLD parser (tests/pin/old_chart.gd). Run it from anywhere.
set -eu
root=$(cd "$(dirname "$0")/../.." && pwd)
cd "$root"
GODOT=${GODOT:-godot}

# a fresh checkout has no class cache (.godot/), and the autoloads need it
if [ ! -f .godot/global_script_class_cache.cfg ]; then
	"$GODOT" --headless --path . --import > /dev/null 2>&1 || true
fi

n=0
for dir in tests/game/pin_chart_*/; do
	dir=${dir%/}
	[ -f "$dir/chart.tja" ] || { echo "make_chart_pins: $dir has no chart.tja" >&2; exit 1; }
	out=$(mktemp)
	err=$(mktemp)
	if ! "$GODOT" --headless --path . --script res://tests/pin/old_chart.gd \
			-- "$dir/chart.tja" > "$out" 2> "$err"; then
		echo "make_chart_pins: godot failed on $dir" >&2
		cat "$err" >&2
		rm -f "$out" "$err"
		exit 1
	fi
	# a script error still exits 0: no dump, or anything on stderr, is a failure
	if [ -s "$err" ] || ! grep -q '^tick 1$' "$out"; then
		echo "make_chart_pins: bad output for $dir" >&2
		cat "$err" "$out" >&2
		rm -f "$out" "$err"
		exit 1
	fi
	# drop Godot's banner (everything before "tick 1")
	sed -n '/^tick 1$/,$p' "$out" > "$dir/expected.dump.new"
	mv "$dir/expected.dump.new" "$dir/expected.dump"
	rm -f "$out" "$err"
	echo "pinned $dir ($(wc -l < "$dir/expected.dump") lines)"
	n=$((n + 1))
done
echo "make_chart_pins: $n charts"
