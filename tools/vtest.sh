#!/usr/bin/env bash
# Runs the game on the headless test desktop (sway, wayland-2) and never on the real screen:
# DISPLAY is removed and the Wayland driver forced. Extra arguments go to the game.
#   tools/vtest.sh --song 71 --mute --autoplay --perf-log
cd "$(dirname "$0")/.."
exec env -u DISPLAY WAYLAND_DISPLAY="${VTEST_DISPLAY:-wayland-2}" godot --path . --display-driver wayland -- --no-report "$@"
