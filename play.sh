#!/usr/bin/env bash
# Start the game. Extra arguments go to the game, e.g.
#   ./play.sh --calibrate
#   ./play.sh --song 71 --course Oni --from 40 --to 55 --speed 0.8
cd "$(dirname "$0")"
# Cover decoding runs on worker threads, and glibc gives each thread its own malloc arena and
# rarely gives a freed decode buffer back: RSS sat hundreds of MB above what Godot counts.
export MALLOC_ARENA_MAX=2
exec godot --path . -- "$@"
