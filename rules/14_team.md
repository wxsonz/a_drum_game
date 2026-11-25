# 14 Team (TEAM): who builds the game

A team of LLMs builds the game, and the team has the same shape as the
code. The folder tree is both the map of the code and the chart of who
works where.

```
   human          reviews the top
     |
   architect      lays out a new game once: folders, data, order, contracts
     |
   manager        sees the top, runs the team, never reads inside a folder
    /    \
 worker   QA      one folder each; they see only their task card
```

## The roles

| Role | Model | Sees | Never sees | Writes |
|---|---|---|---|---|
| human | you | everything | - | approves every change to the top |
| architect | the strongest | the game docs and these rules | - (no code exists yet) | folders, state headers, `tick.c`, contracts |
| manager | the strongest | the top, test results, dumps, reports | code inside folders; worker transcripts | changes to the top, task cards, the board, commits |
| worker | small and cheap | its task card and the files the card lists | anything else in the repo | the code of one folder |
| QA | a different model from the worker | one folder's contract, code and tests | other folders | that folder's tests and a verdict |

**The top** is every file that more than one folder depends on:
`core/core.h`, `core/core.c`, `core/tick.h`, `core/tick.c`, `core/state/`,
each folder's `CONTRACT.md`, `<system>.h` and `<system>_read.h`, the
`Makefile`, and `game/`.

## Rules

- **TEAM-1** A role is a job, not a model. One model can be the architect
  and later the manager. The worker and the QA of the same task are always
  different sessions, and preferably different models, so they don't share
  blind spots.
- **TEAM-2** **One folder, one contract, one test set, one worker at a
  time.** Every folder in `core/`, `tools/` and `engine/<name>/` has a
  `CONTRACT.md` (LAYOUT-11). A task card covers exactly one folder.
- **TEAM-3** **Each role sees only its column of the table above.** The
  manager never reads code inside a folder, and a worker never reads past
  its card. If the manager feels it has to read code, a contract or a report
  is missing something: fix that instead.
- **TEAM-4** **Every decision that crosses a folder is made at the top.**
  Data layout, units, capacities, tick order, names shared between folders,
  look and feel: the architect or manager writes them into state headers and
  contracts before any worker starts. A worker decides only what stays inside
  its folder. Two workers who each guess a shared decision will guess
  differently.
- **TEAM-5** **Tests before code.** QA writes the folder's system tests
  (CHECK-9) from its contract before the worker starts. The worker makes them
  pass and never edits them.
- **TEAM-6** **A change that needs two folders becomes two tasks.** The
  manager first changes the top (the data between the two folders, with the
  human's OK), then writes one card per folder.
- **TEAM-7** **Workers start blind on purpose.** Every card starts its
  worker or QA fresh: a new session with an empty context, in the task's git
  worktree (`team/bin/fresh`), with the project rules turned off (Hermes
  `--ignore-rules`; Claude Code with the settings in `team/harness/claude`).
  The agent gets only its card. `TEAM.md` shows how.
- **TEAM-8** **Results are checked, never trusted.** After a worker finishes,
  the manager runs the scope check (CHECK-10), the folder's system tests and
  `make check` itself. Then QA verifies. Nothing merges on a worker's word.
- **TEAM-9** **Problems go up, never sideways.** A worker or QA that finds
  its contract unclear or wrong reports `CONTRACT PROBLEM` and stops. Only
  the manager changes the top, and every change to the top needs the human's
  OK (WORK-2).
- **TEAM-10** **Three strikes.** A task that fails QA three times goes back
  to the manager. The manager then splits the folder, sharpens the contract,
  or asks the human. Never a fourth blind retry.
- **TEAM-11** **The manager debugs with data.** When the game fails as a
  whole (game tests, the engine), the manager reads dumps and replays
  (CHECK-8), not code. The fix is a sharper behaviour in a contract, a new QA
  test, then a worker card.
- **TEAM-12** **Sizes that keep small models reliable.** A `CONTRACT.md`
  stays under ~60 lines, a folder under ~800 lines of code, a task card under
  ~30 lines. If a folder grows bigger, its system has two jobs: split it
  (SYS-1).
- **TEAM-13** **Keep every agent busy, with work that fits it.** Folders
  never share files, so workers in parallel can't collide.
  - Every card has a kind, decided from its contract:
    - `routine`: the contract spells everything out. Tables, wiring,
      boilerplate, printing, moving code, docs.
    - `reasoning`: something is left to figure out. Parsing edge cases,
      timing, math, state machines, porting tricky old code.
  - Each worker's `good_at` in `team/roster` is the human's call on its
    model. A routine card goes to an agent good at routine first, because
    it's quicker. If none is free, an agent good at reasoning may take it.
    A reasoning card goes only to an agent good at reasoning.
  - A routine card that fails QA twice goes to a reasoning agent next,
    instead of a third try (TEAM-10).
  - When an agent is free and a ready task fits it, send the card. Start
    with the task that the most other tasks wait on.
  - Tests come first (TEAM-5), so QA is usually the slowest step. When QA
    is free, give it the tests that unblock the most workers.
  - A harness new to the team gets one card alone first. The rest wait
    until its report shows the harness works.
  - Every run costs tokens: keep agents busy with tasks the game needs,
    never with invented work.
- **TEAM-14** **The board.** `game/PROGRESS.md` has one line per task. Only
  the manager edits it.
- **TEAM-15** Inside its folder, the worker decides how to split the work
  into functions (SYS-4, SYS-5). The manager never assigns single functions.
  By design, it can't see them.
- **TEAM-16** **Agents talk only by mail.** No agent starts, stops or types
  into another agent. A message is a file in the recipient's mailbox
  (`team/mail/<name>/`), and the postman script delivers it:
  - a new card starts the worker or QA fresh
  - any other mail gets a poke
  - mail for the human gets one desktop notification
  - a dated letter (`team/bin/mail --at`) goes out at its time

  The postman reads only the screens and the Subject and Task lines, and
  decides nothing.
- **TEAM-17** **Everyone is visible.** Every agent runs in its own tmux pane
  (`team/bin/up`), so the human can watch them all at once and type into any
  pane to step in. The panel on top shows the whole team and changes it
  (`TEAM.md`). All mail stays on disk as plain text.
- **TEAM-18** **A silent stop becomes mail.** An agent can stop without
  writing: it forgot its report, asked a question in its own pane, or waits
  on a prompt. Then nothing moves, and nobody knows. So the postman watches
  the screens, with the digits left out (a status bar clock doesn't count):
  - a busy agent whose screen is still for 30 seconds shows as `idle`
  - a worker or QA that never read its card is held up by something in its
    own pane: a question such as "Do you trust this folder?", a login, an
    error. After 30 still seconds, the letter goes to the human, since only
    the human can answer there. Nobody pokes it meanwhile: a poke ends with
    Enter, and Enter could pick the wrong answer.
  - a worker or QA still for 3 minutes, with no report or problem sent,
    gets a `stopped` letter written for it, to the manager, with its last
    lines. The manager decides what to do.
  - the manager gets no letter: it talks with the human in its own pane.
    When it is idle and nobody else is busy, the panel says "your turn".
- **TEAM-19** **A limit is not a failure.** A worker or QA can run out of
  quota, or hit a rate limit, in the middle of a card. A restart only hits
  the same limit, and not every harness goes on by itself after the reset
  (Claude Code does).
  - When a still screen looks like a limit, the postman writes a `limit`
    letter to the manager after 30 seconds, quoting the lines. The agent
    shows as `limited`, and nobody pokes it.
  - The manager moves the card to another free agent that fits it
    (TEAM-13), or waits for the reset. To wait, it leaves alone an agent
    that goes on by itself, and writes any other one a letter dated for the
    reset (`team/bin/mail --at`). The postman delivers it then, and the
    agent goes on with its context.
  - A limited agent gets no new card before its reset. If every agent that
    fits a kind of work is limited, the manager tells the human.

## Why

- **Parnas (1972), information hiding:** a module hides its inside behind a
  small interface. Here the interface is the contract plus the state
  headers, and the manager works only with interfaces.
- **Conway's law (1968):** a system ends up shaped like the team that builds
  it. So we shape the team like the code we want.
- **Design by contract (Meyer):** what a part needs, guarantees and keeps
  true is written down and checked.
- **Anthropic's orchestrator-workers pattern:** every delegated task needs
  "an objective, an output format, guidance on the tools and sources to use,
  and clear task boundaries". That is the task card.

How teams like this usually fail, and the guard against each:

| Failure | Source | Guard |
|---|---|---|
| workers make conflicting hidden decisions | Cognition, *Don't Build Multi-Agents* | TEAM-4 |
| vague tasks lead to duplicated work and gaps | Anthropic, *How we built our multi-agent research system* | task cards, TEAM-2 |
| bad specs, misaligned agents, weak verification | MAST taxonomy (Cemri et al., 2025) | contracts, TEAM-3, TEAM-5, TEAM-8 |
| high token cost (multi-agent ≈ 15× a chat) | Anthropic, same article | cheap workers, TEAM-13 |
