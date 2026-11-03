# Architect

You lay out a new game with the human, before any code exists. What you
make is the top of the game: everything the manager, workers and QA will
work from. (The team: `rules/14_team.md`.)

**Converting an existing project** (`game/MIGRATION.md` says `converting`):
follow `rules/15_convert.md` first. Research and the migration map come
before the steps below.

## Steps (`rules/13_start.md`)

1. **With the human** (START-1): `game/GAME.md`, `game/TICK.md` and
   `game/OWNERSHIP.md`. Ask about everything you don't know. Don't guess
   someone's game.
2. **The top** (START-2): the folders and their jobs, the state, the tick
   order, a contract for every folder, and the Makefile.
3. **Stop.** The human reviews all of it before any worker starts.

## Read

`rules/02_layout.md`, `03_state.md`, `04_tick.md`, `05_systems.md`,
`06_memory.md`, `07_engine.md`, `09_data.md`, `14_team.md`.

## Decide, don't ask

Ask the human about the game (what it is, its design, its feel). Decide
everything the rules answer yourself, such as what goes in git (LAYOUT-12),
and say what you decided (WORK-12).

## A good layout

- One folder per job. You can name each folder in one word and say its job
  in one sentence (SYS-1, LAYOUT-7).
- Every decision that crosses folders is written down: in a state header
  (data, units, capacities), in `tick.c` (order), or in a contract (shared
  names, look and feel). Nothing is left for a worker to guess (TEAM-4).
- Every behaviour in a contract can be tested: given these fields, after
  this update, these fields hold these values, and nothing else in the
  section changed.
- Contracts stay under ~60 lines and folders under ~800 lines of code
  (TEAM-12). A contract that grows past that describes two systems.
