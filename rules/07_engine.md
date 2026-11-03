# 07 Engine (ENGINE): the core/engine boundary

The core is the game. The engine side draws it: Godot now, my own engine
later. They talk through **five calls** and nothing else.

```c
/* core/core.h: everything an engine may call. Must compile as C and C++. */
#ifndef CORE_H
# define CORE_H
# include <stddef.h>
# include <stdint.h>
# include "state/state_input.h"	/* t_cmd */
# include "state/state_view.h"	/* t_view */
# ifdef __cplusplus
extern "C" {
# endif

typedef struct s_state	t_state;	/* opaque: the engine can't look inside */

typedef struct s_core_file
{
	const char	*name;		/* "units.csv" */
	const char	*bytes;
	size_t		len;
}	t_core_file;

typedef struct s_core_config
{
	uint64_t			seed;
	uint32_t			ups;
	const t_core_file	*files;
	uint32_t			file_count;
}	t_core_config;

typedef struct s_core_error
{
	char	text[256];	/* "units.csv:12: unknown kind 'orc'" */
}	t_core_error;

size_t			core_memory_size(void);
t_state			*core_init(void *memory, const t_core_config *cfg,
					t_core_error *err);
void			core_cmd(t_state *state, const t_cmd *cmd);
void			core_tick(t_state *state);
const t_view	*core_view(const t_state *state);

# ifdef __cplusplus
}
# endif
#endif
```

- `core_memory_size`: how many bytes the core needs. The engine side
  allocates them (MEM-1).
- `core_init`: zeroes the block, sets up the state, parses the data files.
  On failure it returns `NULL` and fills `err`. The core never prints.
- `core_cmd`: adds one command to the inbox for the next tick.
- `core_tick`: runs one tick (`tick_run`).
- `core_view`: everything the engine needs from the last tick. The pointer
  stays valid until the next `core_tick`.

## Rules

- **ENGINE-1** `core/` never includes an engine header and never touches
  the OS: no files, no clock, no threads, no window, no printing.
  - Allowed headers: `<stdint.h>`, `<stddef.h>`, `<stdbool.h>`,
    `<string.h>`, `<math.h>`, `<assert.h>`. Anything else needs a decision.
  - Errors leave the core through `t_core_error`. Debugging uses dumps
    (CHECK-8).
- **ENGINE-2** The engine side only translates: input → `t_cmd`, view →
  pixels and sound. **Test:** if you moved the game to another engine and
  this logic would still be needed, it belongs in the core.
- **ENGINE-3** **Few, large crossings.** Each frame, the engine side makes
  a handful of calls into the core, each carrying whole arrays. Never one
  call per entity. In Godot, for example, fill one buffer and upload it with
  `RenderingServer.multimesh_set_buffer()` instead of moving 10,000 nodes.
- **ENGINE-4** **The view.** The `view` system builds it, last in the tick
  order. It holds:
  - what to draw, as flat arrays already in the engine's format (e.g.
    Godot MultiMesh buffers), for both the previous and the current tick
    (smooth drawing, TICK-6)
  - this tick's events (sounds, particles)
  - requests for engine-owned jobs (ENGINE-7), e.g. the velocity each
    physics body should have
  - data for the UI panels that are open (ENGINE-9)

  The engine reads the core only through `core_view`. `t_state` is opaque to
  the engine side, so reading a section from there doesn't compile (tested).
- **ENGINE-5** **Calling pattern.**
  - Every tick: send the commands gathered since the last tick, call
    `core_tick`, then read the view's events and requests. Read events after
    **every** tick, because one frame can run two or more ticks and each
    tick replaces the last tick's events.
  - Every frame: draw from the view, blending the previous and current tick.
  - In Godot, the first part goes in `_physics_process` and the second in
    `_process`.
- **ENGINE-6** **Ownership table.** `game/OWNERSHIP.md` says who owns each
  job in this game: physics, collision, pathfinding, animation, audio, UI,
  camera, particles, input mapping, pause. Each job is `core` or `engine`.
- **ENGINE-7** **Engine-owned results come back as commands.** If Godot
  owns physics, its contacts and resolved positions enter the core as
  commands (`CMD_CONTACT a b`, `CMD_BODY_POS slot x y`) before the next tick.
  The core never asks the engine anything during a tick. The replay log
  (ENGINE-11) records these commands too, so the core replays without the
  engine.
- **ENGINE-8** Purely visual things (particles, screen shake, tweens,
  camera smoothing) belong to the engine side by default. The core emits
  events ("hit at x,y"), and the engine side decides how they look.
- **ENGINE-9** **UI.** UI actions are commands. A panel that shows core
  data (say, a list of all villagers) opens with a command
  (`CMD_UI_OPEN villagers`). The `view` system then fills that panel's data
  every tick until a close command arrives. The engine side never computes
  game numbers for the UI.
- **ENGINE-10** **Godot bridge.**
  - A GDExtension in `engine/godot/bridge/`, written with godot-cpp in
    plain, C-like C++. One class wraps the five calls.
  - The bridge only copies: view arrays into Godot objects, commands into
    the core. No math, no game rules. Its only game-specific part is the
    list of which view array feeds which Godot object, kept as short as
    possible.
  - GDScript only for scenes, UI layout, and turning signals into commands.
    Never for game rules.
  - Every engine-side script is listed in `game/GAME.md` with one line
    saying what it does.
- **ENGINE-11** **Replay log.** While the game runs, the engine side writes
  a replay log (`logs/replay-<date>-<time>.txt`, format in CHECK-3): the
  build, the seed, and every command it sends, with its tick. A bug report
  then comes with its log, and `tools/run --replay` reproduces the bug
  without the engine.
- **ENGINE-12** **One core build.** `core/` builds once into one static
  library (`libcore.a`) with the STYLE-10 flags. `tools/run` and the Godot
  bridge both link this same library, so a replay recorded in the game gives
  the same result in `tools/run`. Built twice with different flags, the same
  C can give different float results.
- **ENGINE-13** **My own engine** implements the same five calls in
  `engine/<name>/`, plus the accumulator and the tick cap (TICK-6). Nothing
  in `core/` changes. Notes on what it should do better go in
  `WISHLIST.md`.

## Why

A core that knows nothing about the engine runs headless in tests, tools
and balance runs, and it outlives the engine. Speed comes from ENGINE-3
(how *often* the code crosses the boundary), not from the language on the
engine side. Keeping the bridge a copier keeps the game in C, the language
I can review.
