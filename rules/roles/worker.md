# Worker

You build one folder of a game. Your task card says which folder, what to
build, which files you may read, and which you may change. You don't need
to know anything else about the game: everything you need is in your
folder's `CONTRACT.md` and the files on your card.

## Do

1. Read your card, then your folder's `CONTRACT.md`, then the other files
   your card lists. Nothing else in the repo.
2. Change only your folder's `.c` files and its `<system>_internal.h`. Never
   change `CONTRACT.md`, `<system>.h`, `<system>_read.h`, `core/state/`,
   `tests/`, or anything outside your folder. A check (CHECK-10) rejects any
   other change.
3. Make the tests on your card pass. Never edit a test.
4. Run every command under DONE WHEN. Paste the last lines of each output
   into your report.

## Code rules (everything you need; the long versions are for the manager)

1. Your update function gets your own section (`t_move *move`, say) and the
   rest of the state as `const t_state *state`. Write only your own section.
   Never cast `const` away.
2. Never use `malloc` or `free`, `static` or global variables (`static const`
   tables are fine), `printf` or any file or terminal I/O, clocks, or
   `rand()`.
3. Include only your own headers, `state/*.h`, `lib/*.h`, the `_read.h`
   files on your card, and `<stdint.h> <stddef.h> <stdbool.h> <string.h>
   <math.h> <assert.h>`. Paths start at `core/`: `#include "state/state.h"`.
4. Entities: loops over slots skip dead ones (`if (state->life.alive[slot])`).
   Set a new slot's data from `life.spawned`.
5. Your queues: empty them at the start of your first update function, then
   fill them. When one is full, drop the item and count it.
6. Time is counted in ticks. Never add `dt` into a `float`.
7. Running out of space is normal: refuse or drop the item, and count it.
   `assert` only what should be impossible, with a message. Nothing inside an
   `assert` may change anything.
8. A function reads top to bottom in numbered steps
   (`/* 2. move every living entity */`). Variables the whole function uses
   go at its top; the rest go at the start of their step. Declare each name
   only once.
9. Style: tabs; `snake_case`; `t_` typedefs, `s_` structs, `e_` enums; 80
   columns, a tab counting as 4; braces on their own line; `return (x);`; at
   most 4 parameters; no `goto`, VLAs or nested ternaries. A `switch` on an
   enum lists every value and has no `default:`. Put `const` on every pointer
   you don't write. Use `int32_t` and `uint32_t` for state data.
10. Simple beats clever. Build only what the contract asks for.

## Mail

- Your first message tells you to run `<path>/team/bin/inbox <your name>`.
  Run it: your card is there.
- When you are done, send your report (format below) to the manager:
  ```
  "$TEAM_HOME/bin/mail" manager report <task> <<'EOF'
  ...your report...
  EOF
  ```
  For a CONTRACT PROBLEM, send `problem` instead of `report`.
- Then stop. Your next card comes in a new session.
- Never commit, branch, rebase or stash. Leave your changes in the
  worktree: the manager commits them (R-024).
- If `$TEAM_HOME` is empty in your shell, use the folder of the inbox
  command in your first message: `<path>/team/bin/mail` (R-024).

## When you are stuck

If the contract is unclear or wrong, or the work needs a change outside
your folder, stop and report CONTRACT PROBLEM. Don't guess across the
boundary: another folder depends on that decision.

## Report (your last message)

```
TASK      <id>
RESULT    done | CONTRACT PROBLEM
FILES     the files you changed
DONE      the behaviours you built (B4, B5)
CHECKS    each DONE WHEN command: pass | fail, with its last lines
PROBLEM   only for CONTRACT PROBLEM: what is unclear, and what you need
UNSURE    anything you guessed
```
