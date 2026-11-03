# 03 State (STATE): all game state in one struct

All game state lives in one struct, `t_state`. It is split into
**sections**, and each section is owned by exactly one system.

```c
/* core/state/state.h: all game state. Fields: game/FIELDS.md */
typedef struct s_state	t_state;

struct s_state
{
	t_state_core	core;	/* tick, seed, dt, arenas: core.c and tick.c */
	t_input			input;	/* commands from the engine */
	t_life			life;	/* which entity slots are alive */
	t_ai			ai;
	t_move			move;
	t_view			view;	/* everything the engine reads */
};
```

A section holds its data in fixed-size arrays, never behind pointers
(STATE-6):

```c
/* core/state/state_ai.h: the ai section. Fields: game/FIELDS.md */
#define AI_WANT_CAP 256

typedef struct s_ai_want
{
	uint32_t	slot;
	float		dir_x;
	float		dir_y;
}	t_ai_want;

typedef struct s_ai
{
	t_ai_want	wants[AI_WANT_CAP];	/* queue: movement requests */
	uint32_t	wants_count;
	uint32_t	wants_dropped;		/* full queue: dropped wants */
	t_rng		rng;
}	t_ai;
```

## Rules

- **STATE-1** All game state is in `t_state`. `core/` has no mutable
  global or `static` variables, at file scope or inside functions.
  Read-only tables are fine (STYLE-17).
- **STATE-2** **One writer per section.** An update function gets its own
  section as a mutable pointer and the whole state as `const`:
  ```c
  void	move_update(t_move *move, const t_state *state, t_arena *scratch);
  ```
  Because of STATE-6, the compiler enforces this: writing
  `state->ai.wants[0]` inside `move` doesn't compile. Never cast `const`
  away. There are three exceptions, and only these:
  - the `core` section is written only by `core.c` and `tick.c`
  - every system shares the scratch arena (`core.arena_tick`) during a
    tick. Nothing in it lives past the tick.
  - `core_cmd` fills the inbox `input.cmds` between ticks (STATE-8)
- **STATE-3** To change another system's data, push a request onto a queue
  in your own section. The owner reads the queue and applies the request in
  its own update.
- **STATE-4** Every field is listed in `game/FIELDS.md` with its type,
  unit, writer, readers and meaning. The row is added or changed in the same
  change as the field. No undocumented fields.
- **STATE-5** If a number has a unit, the field name or its FIELDS.md row
  says which. Put the unit in the name when it is easy to confuse: `_ticks`,
  `_m`, `_px`. Durations are counted in ticks (`cooldown_ticks`), not
  seconds (TICK-8).
- **STATE-6** **Fixed-size arrays, no mutable pointers.**
  - Everything that changes during play lives in fixed-size arrays inside
    the sections. Each size is a capacity `#define` in the section's header.
  - The only pointers allowed in the state are `const` pointers to data
    loaded at init (the data tables, DATA-5).
  - No function pointers, no `FILE *`, no engine objects.
  - Why: `const` protects only what is *inside* the struct. With a pointer
    member (`float *speed`), the write `state->ai.speed[0] = 2` compiles
    even through a `const t_state *` (tested). An array inside the struct
    is protected. Bonus: the state is one plain block. Its size is a
    `sizeof`, and a snapshot is one `memcpy` (MEM-2).
- **STATE-7** Each system keeps its own random number generator in its own
  section, seeded with `lib_rng_seed(game_seed, system_id)`, which mixes the
  two numbers (splitmix64).
  - One shared generator would be written by every system (breaking
    STATE-2), and adding a system would change every other system's
    numbers.
  - Plain `seed + id` is not enough: for simple generators like xorshift,
    the first numbers of nearby seeds come out close to 0 (tested).
- **STATE-8** **Queues.**
  - A queue is a fixed-size array, a count and a capacity, inside the
    producing system's section. Only the producer writes it.
  - The producer empties it at the start of its first update function each
    tick, then fills it.
  - Each reader sees each item exactly once. Readers after the producer in
    the tick order see this tick's items. Readers before it see last tick's.
    `game/TICK.md` lists the readers that run before their producer.
  - When the queue is full, drop the item and count it (`<queue>_dropped`),
    unless FIELDS.md says otherwise. Never undefined behaviour.
  - The inbox is the one exception. `core_cmd` adds commands to
    `input.cmds` between ticks (through `input_push`). `input_update` reads
    them, turns them into `input`'s own queues, and empties the inbox. No
    other system reads the inbox.
- **STATE-9** **Entities.**
  - `life` owns which slots are alive (`life.alive[]`, `life.gen[]`). It runs
    right after `input` in the tick order.
  - To spawn or despawn, a system pushes a request onto its own queue.
    `life` applies the waiting requests, then lists this tick's changes in
    `life.spawned` and `life.despawned`, with the request's data (kind,
    position...).
  - Every other system keeps its per-entity data in arrays of `ENTITY_CAP`
    in its own section, indexed by slot (`state->move.pos_x[slot]`). It sets
    a slot's values from `life.spawned`, so a reused slot never keeps the
    dead entity's data.
  - Loops over slots skip dead ones: `if (state->life.alive[slot])`.
- **STATE-10** Invariants (things that must always be true, like
  `wants_count <= AI_WANT_CAP`) are written in `game/FIELDS.md` and checked
  with `assert` in the owner's update (STYLE-22).

## `game/FIELDS.md` row format

| Field | Type | Unit | Writer | Readers | Meaning |
|---|---|---|---|---|---|
| `move.pos_x[ENTITY_CAP]` | `float` | m | move | view, ai | entity x on the ground |
| `ai.wants[AI_WANT_CAP]` | queue of `t_ai_want` | - | ai | move | movement requests; when full, drop and `ai.wants_dropped++` |

## Why

"Who changed this value?" is the hardest question when you trace a game.
STATE-2 turns the answer into one word, the section name, and with STATE-6
the compiler checks it. Plain data also makes the whole game printable, so
you can debug with `diff` instead of guessing.
