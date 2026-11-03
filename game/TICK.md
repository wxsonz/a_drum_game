# TICK.md: tick rate and order

## Tick rate (TICK-6)
- UPS: <N>
- Godot: Physics Ticks per Second = <N>
- Model: fixed (a variable tick needs a `G-NNN` decision, TICK-7)

## Order (mirrors core/tick.c, TICK-5)
| # | Function | Reads | Writes | Queues read | Queues written | Note |
|---|---|---|---|---|---|---|
| 1 | input_update | input.cmds (inbox) | input | - | input's queues | |
| 2 | life_update | spawn and despawn requests | life | every spawn/despawn request queue | life.spawned, life.despawned | right after input (STATE-9) |
| N | view_update | everything | view | every event queue | view.events | always last |

## Readers that run before their producer (STATE-8)
These see last tick's items, on purpose:
- e.g. `life_update` reads `ai.spawn_req` (ai runs after life)
