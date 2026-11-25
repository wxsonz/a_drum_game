# 01 Terms

Use these words, with these meanings, in code comments, docs and reports.

| Term | Meaning | Where it lives |
|---|---|---|
| **core** | the game rules, in pure C, with no engine and no OS | `core/` |
| **engine side** | the engine code: reads input, draws, plays sound. No game rules. | `engine/<name>/` |
| **state** | one struct, `t_state`, holding all game state | `core/state/` |
| **section** | the part of the state that one system owns and writes, e.g. `state->move` | `core/state/state_<system>.h` |
| **system** | one job, e.g. `move`. It reads the state and writes its own section. | `core/<system>/` |
| **update function** | a system function the tick calls, e.g. `move_update` | `core/<system>/<system>.h` |
| **read function** | a function that only reads one section, for other systems to use, e.g. `life_is_alive` | `core/<system>/<system>_read.h` |
| **step** | one numbered part of a function, started by a comment: `/* 2. apply speed */` | inside a function |
| **tick order** | the update functions in the order they run each tick | `core/tick.c` |
| **capacity** | the fixed size of an array or queue, as a `#define` | `core/state/` |
| **queue** | a fixed-size array + count in one system's section, read by other systems | inside a section |
| **command** | one input from the engine to the core: "move left", "contact A B" | `input` section |
| **inbox** | `input.cmds`: the commands `core_cmd` adds between ticks | `input` section |
| **event** | one output from the core to the engine: "explosion at x,y" | `view.events` |
| **view** | everything the engine needs from the core: what to draw, events, requests to engine-owned jobs, data for open UI panels | `view` section |
| **handle** | an entity reference, `{slot, gen}`, that stays safe after the entity dies | `06_memory.md` |
| **arena** | a part of the memory block with one lifetime; everything in it is freed at once | `core/lib/lib_arena.*` |
| **data table** | a CSV file of tunable numbers and names, with no code | `data/*.csv` |
| **tick** | one step of the core; the core's unit of time | `04_tick.md` |
| **UPS** | ticks per second, chosen per game | `game/TICK.md` |
| **FPS** | frames drawn per second, set by the engine. Not the same as UPS. | engine side |
| **lib** | generic helpers that know nothing about the game (arena, rng, csv, math) | `core/lib/` |
| **tool** | a command-line program over the core: text in, text out | `tools/` |
| **dump** | state values printed as text, one per line, in a stable order | `tools/run` |
| **replay** | the build, the seed, and every command with its tick | `tests/game/`, `logs/` |
| **snapshot** | a copy of `t_state` (one `memcpy`) | `06_memory.md` |
| **baseline** | the first commit of an adopted project's code, made by the architect (CONVERT-11) | git history |
| **migration map** | `game/MIGRATION.md`: every old part, where it goes, and its status | `game/` |
| **pin test** | a test that records what the old code does now, before it moves | `tests/` |
| **the top** | every file more than one folder depends on: `core.h`, `core.c`, `tick.c`, `state/`, every `CONTRACT.md`, `<system>.h`, `<system>_read.h`, the Makefile, `game/` | `14_team.md` |
| **architect** | the LLM that lays out a new game with the human | `rules/roles/architect.md` |
| **manager** | the LLM that runs the team; it sees the top and never the inside of a folder | `rules/roles/manager.md` |
| **worker** | an LLM that builds one folder from a task card | `rules/roles/worker.md` |
| **QA** | an LLM that tests one folder against its contract | `rules/roles/qa.md` |
| **contract** | a folder's `CONTRACT.md`: its job, data, behaviours and its own small rules | each folder |
| **behaviour** | one numbered, testable statement in a contract: B1, B2... | `CONTRACT.md` |
| **task card** | the manager's instructions for one worker or QA run, on one folder | `rules/templates/TASK.md` |
| **system test** | a QA test of one system alone: set fields, run its update, check fields | `tests/<system>/` |
| **game test** | a golden replay of the whole game | `tests/game/` |
| **scope check** | checks that a task changed only what its card allows | `tools/check/scope` |
| **roster** | who is on the team: name, role, harness, model, command | `team/roster` |
| **mail** | a plain-text message in an agent's mailbox: a card, report, problem or note, or a stopped or limit letter | `team/mail/<name>/` |
| **panel** | the team's control panel, in the top pane: the whole team at a glance, and single keys to change it | `team/bin/panel` |
| **postman** | the script that delivers mail (a fresh start for a new card, a poke for anything else) and watches the screens | `team/bin/postman` |
| **idle** | a busy agent whose screen has been still for 30 seconds | `team/bin/postman` |
| **stopped letter** | what the postman writes to the manager for a worker or QA that went still without a report (TEAM-18) | `team/bin/postman` |
| **limit letter** | what the postman writes to the manager when a worker or QA stops on a quota or rate limit (TEAM-19) | `team/bin/postman` |
| **dated letter** | a letter held back until a given time (`mail --at`), like Unix `at` | `team/bin/mail` |
| **poke** | one line typed into an agent's pane, telling it to read its mail | `team/bin/poke` |
| **fresh start** | an agent restarted with an empty context, in its task's worktree | `team/bin/fresh` |
| **kind** | what a card asks for: `routine` (the contract spells it all out) or `reasoning` (something to figure out). It goes to a worker whose `good_at` fits (TEAM-13) | `team/roster` |
| **board** | `game/PROGRESS.md`: one line per task, kept by the manager | `game/` |
| **decision** | a short file recording why a rule or choice exists: `R-NNN` for the rules, `G-NNN` for one game | `rules/decisions/`, `game/decisions/` |

## The picture

```
   engine side (Godot / my engine)                  core (pure C)
 ┌───────────────────────────┐  commands  ┌──────────────────────────────────┐
 │ keys, mouse, UI clicks,   │ ─────────▶ │ input → life → ai → move → view  │
 │ physics results           │            │ each system writes only its own  │
 │                           │    view    │ section of t_state; tick.c sets  │
 │ draw, sound, UI panels    │ ◀───────── │ the order                        │
 └───────────────────────────┘            └──────────────────────────────────┘
```
