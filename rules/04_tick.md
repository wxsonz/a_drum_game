# 04 Tick (TICK): the order, the rate, and time

`core/tick.c` is the most important file to read after `core/state/`. It
lists what happens in one tick, from top to bottom.

```c
/* core/tick.c: one tick of the game, in order. See game/TICK.md */
void	tick_run(t_state *state)
{
	t_arena	*scratch;

	scratch = &state->core.arena_tick;
	lib_arena_reset(scratch);
	input_update(&state->input, state, scratch);	/* inbox -> intents */
	life_update(&state->life, state, scratch);		/* spawn, despawn */
	ai_update(&state->ai, state, scratch);			/* last tick's move */
	move_update(&state->move, state, scratch);		/* reads ai.wants */
	view_update(&state->view, state, scratch);		/* always last */
	state->core.tick++;
}
```

## Rules

- **TICK-1** Only `tick.c` decides the order. Only `tick.c` calls update
  functions. Init functions and `input_push` are called only from
  `core.c`.
- **TICK-2** `tick_run` is a flat list: the arena reset, the update calls,
  the tick counter. No `if`, no loops, no game logic.
  - Pause and game speed (2×, 3×) belong to the engine side: it calls
    `core_tick` less or more often. The core has no pause state.
- **TICK-3** Every update function has the same shape:
  `void <system>_<name>(t_<system> *<system>, const t_state *state, t_arena *scratch)`.
  - It gets its own section as mutable, the rest of the state as `const`,
    and the scratch arena for this tick.
  - A system may have more than one update function (`move_update`,
    `move_resolve`) if it really must run at two points in the order.
- **TICK-4** When the order matters, the call's line comment says why
  ("last tick's move", "must run after craft").
- **TICK-5** `game/TICK.md` lists every line of `tick_run` as a table
  row, updated in the same change as `tick.c`:

  | # | Function | Reads | Writes | Queues read | Queues written | Note |
  |---|---|---|---|---|---|---|
  | 1 | input_update | input.cmds | input | - | input.intents | |

- **TICK-6** **Fixed tick.** The core always steps the same
  `dt = 1 / UPS`. UPS is chosen per game and written in `game/TICK.md`.
  - **Godot:** call `core_tick` from `_physics_process`, and set Godot's
    *Physics Ticks per Second* to the game's UPS. Godot then runs the
    catch-up loop and caps it at *Max Physics Steps per Frame* (default 8),
    so a slow tick slows the game down instead of freezing it. Godot's own
    physics steps together with the core.
  - **My own engine later** must do the same: an accumulator plus a cap on
    ticks per frame (Glenn Fiedler, *Fix Your Timestep!*).
  - **Smooth drawing:** the view holds the previous and the current tick
    (ENGINE-4). The engine blends them by how far it is between two ticks
    (Godot: `Engine.get_physics_interpolation_fraction()`).
  - Godot's `time_scale` doesn't change the core's speed, because the core
    doesn't use Godot's delta. Game speed means more `core_tick` calls
    (TICK-2).
- **TICK-7** **Variable tick only by decision.** A game that really needs
  a different `dt` every frame records a `G-NNN` decision. The engine side
  then sends the frame's `dt` as a command (`CMD_DT 0.016393`) before each
  tick, so replays record it like any other input.
- **TICK-8** **Time is counted in ticks.**
  - `core.tick` (`uint64_t`) counts the ticks run since the start.
  - Durations in the state are in ticks (`cooldown_ticks`).
  - When seconds are needed, compute `(double)tick * dt_s`.
  - Never add `dt` into a `float`. A float clock at 60 UPS is 45 seconds
    off after 4 hours of play (tested).
  - With a variable tick (TICK-7), `core.time_s` is a `double`.
- **TICK-9** Init is not a tick. `core_init` zeroes the memory block, fills
  `core`, runs `data_init`, then each `<system>_init` in tick order. There
  is nothing to free: the core owns no memory (MEM-1).

## Why

If you know the state and the tick order, you know the whole game except
the details. `tick.c` is short on purpose: it is a table of contents, not
the content. A fixed tick makes every run repeatable. With Godot it costs
nothing, because Godot's physics loop is already fixed-step.
