# 05 Systems (SYS): how to write a system

A system is one job in the game. It reads the state, does its work, and
writes the results into its own section.

## Rules

- **SYS-1** **One job, one sentence.** The first line of the folder's
  `CONTRACT.md` and the top of `<system>.h` say what the system does in one
  sentence. If that sentence needs "and" to join two
  jobs, it is probably two systems.
- **SYS-2** **Systems don't call each other.**
  - A system's files may include only: its own headers, `state/*.h`,
    `lib/*.h`, other systems' `<system>_read.h`, and the C headers allowed by
    ENGINE-1.
  - Never another system's `<system>.h` or `<system>_internal.h`.
  - **Read functions** (`<system>_read.h`) only read. Every pointer
    parameter is `const`, and they return a value:
    `bool life_is_alive(const t_life *life, t_handle h);`
    They can't write, so the one-writer rule still holds. And a check such
    as "is this handle alive?" lives in one place, instead of a copy in
    every system.
- **SYS-3** **Small surface, deep inside.** `<system>.h` declares only the
  update functions (usually 1 to 3) and `<system>_init` if needed. `input.h`
  also declares `input_push`, which `core_cmd` uses. Everything else is
  `static`, or in `<system>_internal.h` for files of the same folder.
- **SYS-4** **Split by idea, not by size.** A file holds one idea. A
  function does one job that a reader can name. There is no 25-line or
  5-function limit.
  - A function over ~60 lines, or a file over ~500 lines, is a review
    flag: check that it is still one idea. If it is, keep it.
  - Never split a function only to make it shorter. That is the 42
    fragmentation this template avoids.
- **SYS-5** **Read it top to bottom, in steps.**
  - An update function is a list of numbered steps. Each step starts with a
    comment that names it: `/* 2. move every living entity */`. The step's
    own variables are declared right under that comment (STYLE-4).
  - A short step stays inline. A step becomes its own function only when it
    is long (about 30 lines or more) or used in two places. Never only to
    make the function shorter (SYS-4).
  - File order, top-down like the rest of the template: the file's
    comment, the includes, prototypes of the file's `static` functions,
    the update function, then the helpers in the order it calls them.

  ```c
  void	move_update(t_move *move, const t_state *state, t_arena *scratch)
  {
  	uint32_t	moved;

  	(void)scratch;
  	moved = 0;
  	/* 1. take this tick's wants from ai */
  	uint32_t	i;

  	for (i = 0; i < state->ai.wants_count; i++)
  		move_take_want(move, &state->ai.wants[i]);
  	/* 2. move every living entity */
  	uint32_t	slot;

  	for (slot = 0; slot < ENTITY_CAP; slot++)
  	{
  		if (state->life.alive[slot])
  		{
  			move_step_slot(move, slot, state->core.dt_s);
  			moved++;
  		}
  	}
  	/* 3. keep the count for the dump */
  	move->moved_count = moved;
  }
  ```
- **SYS-6** **No hidden inputs.** A function uses only its parameters and
  `static const` tables. No statics, no globals, no clock, no `rand()`.
- **SYS-7** **New system checklist.** The manager adds all of these as one
  change to the top, with the human's OK:
  1. `core/<system>/` with its `CONTRACT.md` (LAYOUT-11), `<system>.h`, and
     `<system>_read.h` if other systems need to read it. The code comes later,
     from a worker (TEAM-5).
  2. QA's system tests in `tests/<system>/`, written from the contract
  3. `core/state/state_<system>.h` with its capacities, and the section in
     `t_state`
  4. its id in `e_system_id` (`state/state_core.h`), for its random numbers
     (STATE-7)
  5. rows in `game/FIELDS.md`
  6. the call in `core/tick.c`, and its row in `game/TICK.md`
  7. its line in the systems table of `game/GAME.md`
- **SYS-8** **Build only what is needed now.** No plugin systems, function
  pointer registries, generic event systems, "manager" layers, base
  structs for future types, or options nobody asked for. Each of these
  needs a `G-NNN` decision first.
- **SYS-9** **Repetition before abstraction.** Write the straightforward
  version. Pull out a shared helper the third time the same code appears,
  not the first.

## Why

SYS-2 and TICK-1 together mean that systems connect only through data in
the state, in an order you can read in one file. When you trace the game,
you follow data, not a call graph. SYS-4 and SYS-5 are the fix for the 42
problem: one idea stays in one place, and you read it in order.
