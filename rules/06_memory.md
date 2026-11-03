# 06 Memory (MEM): one block, arenas, handles

42 teaches you to `malloc` each object, `free` each object, and check
every call. Games mostly don't work that way. The core gets **one block**
of memory, splits it by lifetime (**arenas**), and refers to entities by
**handles** instead of pointers.

## One block

- **MEM-1** **The core never calls `malloc`, `free`, `realloc` or
  `calloc`.**
  - The engine side (or a tool) asks `core_memory_size()`, allocates that
    many bytes, and passes the block to `core_init`.
  - `core_init` zeroes the whole block first, so every run starts from the
    same bytes (uninitialised memory would make replays differ). Then it
    places `t_state` and the arenas in it.
  - The engine side frees the block when the game ends. There is no
    `core_free`: the core owns no memory.
- **MEM-2** **`t_state` is big.** With fixed-size arrays (STATE-6) it can be
  many megabytes. Never put it on the stack, and never pass it by value. A
  snapshot, for rewind or for debugging, is one `memcpy` of `t_state`.

## Arenas

An arena is one stretch of the block plus a "used" counter. Taking memory
moves the counter forward. Resetting the counter to zero frees everything in
the arena at once.

```c
/* core/lib/lib_arena.h: arenas. See rules/06_memory.md */
typedef struct s_arena
{
	unsigned char	*base;
	size_t			used;
	size_t			cap;
}	t_arena;

void	*lib_arena_take(t_arena *arena, size_t size, size_t align);
void	lib_arena_reset(t_arena *arena);
```

- **MEM-3** There are two arenas, both inside the block, both listed in
  `game/FIELDS.md` with their size:

  | Arena | Holds | Lives for | Reset by |
  |---|---|---|---|
  | `arena_data` | the data tables parsed at init (DATA-5) | the whole run | never |
  | `arena_tick` | scratch memory for one tick | one tick | `tick_run`, at the start of each tick |

  Another arena needs a `G-NNN` decision.
- **MEM-4** Never keep a pointer into `arena_tick` past the tick. (STATE-6
  already forbids storing one in the state.)

## Handles

- **MEM-5** **Handles, not pointers.** An entity reference is a
  `t_handle { uint32_t slot; uint32_t gen; }` (type in
  `state/state_handle.h`).
  - When `life` frees a slot, that slot's `gen` goes up by one.
  - A handle is valid only while its slot is alive and its `gen` matches.
    Check it with `life_is_alive(&state->life, h)` (`life/life_read.h`).
  - So a handle to a dead entity fails right away, instead of quietly
    pointing at whatever reuses its slot.
  - A raw pointer to entity data may only live inside one function call.

## Capacities and layout

- **MEM-6** **Fixed capacities.** Every array and queue has a capacity
  `#define` and a row in `game/FIELDS.md`. Running out is normal: refuse or
  drop, and count it. It is never a crash. `assert` is only for things that
  should be impossible (bugs), never for running out.
- **MEM-7** **Layout by access.** If a hot loop reads 2 of 10 fields, store
  each field as its own array (struct of arrays): `pos_x[]`, `pos_y[]`. If
  code usually needs all fields together, use an array of structs. Write the
  choice and the reason in `game/FIELDS.md`.
- **MEM-8** The engine side's memory belongs to the engine. The core only
  hands out the `const` view (ENGINE-4).

## Why

- One block makes the memory use known before the game ships, and makes
  leaks impossible.
- Arenas make lifetimes visible ("this lives for one tick") and turn
  freeing into one line.
- Handles turn the classic game bug ("the entity died but something still
  points at it") into a check that fails cleanly.

Most of the **safety** comes from the block, arenas and handles. Most of the
**speed** comes from MEM-7: data laid out the way the CPU reads it.

## Reading list (in this order)

1. Ginger Bill, [Memory Allocation Strategies](https://www.gingerbill.org/series/memory-allocation-strategies/): linear, stack, pool and free-list allocators built step by step in C. Start here.
2. Ryan Fleury, [Untangling Lifetimes: The Arena Allocator](https://www.rfleury.com/p/untangling-lifetimes-the-arena-allocator): why arenas change how you design, not just how you allocate.
3. Chris Wellons, [Arena allocator tips and tricks](https://nullprogram.com/blog/2023/09/27/): practical C idioms such as scratch arenas and arena-backed arrays and strings.
4. André Weissflog, [Handles are the better pointers](https://floooh.github.io/2018/06/17/handles-vs-pointers.html): the reasoning behind MEM-5.
5. Richard Fabian, [Data-Oriented Design](https://www.dataorienteddesign.com/dodbook/) (free online): tables, struct of arrays, thinking in data. The reasoning behind MEM-7.
6. Ulrich Drepper, [What Every Programmer Should Know About Memory](https://people.freebsd.org/~lstewart/articles/cpumemory.pdf): the deep end, caches and RAM. Read it later, in pieces.
