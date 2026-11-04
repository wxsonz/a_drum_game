#!/usr/bin/env bash
# Start the game. Extra arguments go to the game, e.g.
#   ./play.sh --calibrate
#   ./play.sh --song 71 --course Oni --from 40 --to 55 --speed 0.8
cd "$(dirname "$0")"
exec godot --path . -- "$@"
