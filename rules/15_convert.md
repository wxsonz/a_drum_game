# 15 Convert (CONVERT): bringing an existing project in

When `sclaude` adopts an existing project, it doesn't touch the project's
files. It makes a git repo if needed, adds the template, creates
`game/MIGRATION.md`, and commits only those. The project's own files stay as
they were, untracked, until the architect has decided what belongs in git
(CONVERT-11).

While that file says `converting`, the project is being converted, and these
rules come before the others.

Two old ideas do the work:

- **Strangler fig** (Martin Fowler): replace an old system one piece at a
  time while it keeps running, until nothing old is left.
- **Characterization tests** (Michael Feathers, *Working Effectively with
  Legacy Code*): before you change old code, write tests that record what it
  does now, right or wrong, so you notice any change. Here they are called
  **pin tests**.

## Rules

- **CONVERT-11** **First: decide what goes in git, then commit the
  baseline.** Before anything else:
  1. Write `.gitignore` so that git holds only the project's code
     (LAYOUT-12). No songs, covers, charts or other gathered content, and no
     generated files.
  2. List in `team/shared` the ignored folders the game needs to run.
  3. If the project was already a repo that tracks such content, untrack it
     (`git rm --cached`: the files stay on disk) and tell the human that it
     is still in the old history.
  4. Commit the code: `Baseline: the project's code before conversion`.

  This is the architect's call: don't ask the human (WORK-12).
- **CONVERT-1** **The old project keeps working.** At the end of every
  change, the game still runs and its old tests still pass. Never a big
  rewrite that doesn't run for weeks.
- **CONVERT-2** **Research first (architect).** Read the old code and docs,
  and the project's own instruction files if it had any
  (`game/old_AGENTS.md`, `game/old_CLAUDE.md`), read-only. Write what the
  game is into `game/GAME.md`. Ask the human about anything unclear.
- **CONVERT-3** **Map old to new** in `game/MIGRATION.md`. Every old file or
  part gets one row saying where its logic goes: a core system, `lib/`,
  `data/`, or it stays on the engine side. Game rules move into the core.
  UI, input mapping, drawing and sound stay on the engine side (ENGINE-2).
- **CONVERT-4** **Decide the cross-cutting things first** (TEAM-4), at the
  top: time and units, the state, the tick order, and what crosses the
  bridge. Then the skeleton (START-2 to START-4) is built, so the bridge
  exists before any part moves. The human reviews the map and the top before
  any porting starts.
- **CONVERT-5** **Pin before you port.** Before a part moves, QA writes its
  pin tests: inputs given to the *old* code, and the outputs it gives today.
  Old tests that already compare outputs count. The ported part must give
  the same outputs.
- **CONVERT-6** **Port, don't improve.** A port changes where code lives,
  not what it does. A bug found while porting gets its own row in
  `MIGRATION.md` and its own later change (WORK-3). First the same outputs;
  better outputs later, on purpose.
- **CONVERT-7** **One part at a time.**
  1. A worker builds the new folder, and QA verifies it against the pin
     tests.
  2. The old code is switched to call the new part through the bridge.
  3. The pin tests and the old tests run.
  4. The old part is deleted.

  Each step is its own change.
- **CONVERT-8** **Old code is a source, not a style.** A worker porting a
  part gets the old file on its card's READ list, as a description of the
  behaviour. The new code follows these rules, not the old code's shape.
- **CONVERT-9** **Not everything fits.** Some parts don't fit this
  architecture: a web tool, a helper script, something that isn't real-time.
  For those, the architect writes a `G-NNN` decision saying which rules apply
  and which don't, instead of forcing them.
- **CONVERT-10** **Done** when every row of `MIGRATION.md` is `done` or
  `kept` (stays as it is, with a reason). Then the file's status becomes
  `finished`, and the project is a normal game from then on.
