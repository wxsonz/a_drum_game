# GAME.md: <game name>

> Filled in with the human at the start (START-1). Keep it short. It is the
> first thing a reader (human or LLM) learns about the game.

## What it is
One paragraph: genre, the core loop, what the player does every minute.

## Engine
- Engine: Godot <version> (`engine/godot/`)
- UPS: <N> (see `TICK.md`)
- Layout changes from `rules/02_layout.md`: none | see `G-NNN`

## Build
```sh
make                    # libcore.a + tools/run (ENGINE-12)
make -C engine/godot    # the GDExtension bridge, linked to libcore.a
```

## Run
```sh
# headless
tools/run --data data --seed 1 --ticks 600 --replay tests/game/smoke/replay.txt --dump-at 600
# with the engine
godot --path engine/godot
```

## Checks
Every command here must pass before a change is committed (CHECK-7).
```sh
make check              # build + tools/check/* + golden tests
```

## Systems (in tick order)
| System | Job |
|---|---|
| input | turns the inbox into intents |
| life | spawns and despawns entities |
| view | builds everything the engine reads |

`data` loads the data tables at init and has no update function.

## Engine-side scripts (ENGINE-10)
| Script | What it does |
|---|---|
| | |
