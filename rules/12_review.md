# 12 Review: how I review

I review the top. QA reviews the inside of the folders. Stop at the first
level that is wrong: if the data is wrong, nothing built on it matters yet.

## 1. Before any worker starts: the plan and the top (most important)

A bad line in a contract becomes many bad lines of code, so most of my
review time goes here.

- **The plan** (WORK-2): systems, fields, queues, tick order, data. Does it
  do what I asked, and nothing more?
- **The state** (`core/state/`, `game/FIELDS.md`): does each new field need
  to exist? Is it in the right section? Are its unit, capacity and "when
  full" clear? No pointers? (STATE-2, STATE-5, STATE-6, MEM-6)
- **The order** (`core/tick.c`, `game/TICK.md`): does each system run after
  the data it reads is ready? Are readers that run before their producer
  listed? Is `tick_run` still a flat list? (STATE-8, TICK-2)
- **Each changed `CONTRACT.md`**: is every decision that crosses folders
  written down (TEAM-4)? Can every behaviour be tested? Is it under ~60
  lines (TEAM-12)?
- **The boundary** (`game/OWNERSHIP.md`): does the engine side still own only
  what it should? (ENGINE-2, ENGINE-6)

```sh
git diff main...<branch> -- core/state core/tick.c game '*/CONTRACT.md'
```

## 2. After the work: the evidence

- **The board** (`game/PROGRESS.md`): what is done, and what is waiting for
  me.
- **QA reports**: PASS with test output, or FAIL with reasons. A CONTRACT
  PROBLEM is a question for me.
- **The manager's commit report** (WORK-6): which checks ran, which game
  tests changed, and why (CHECK-4).

## 3. Sometimes: the inside

Once in a while, I read one folder's code myself, picked at random. It
tells me whether QA can be trusted. I look for:

- update functions in numbered steps that read top to bottom (SYS-5)
- function-wide variables at the top, step-local ones at their step
  (STYLE-4)
- code whose output I can predict (STYLE-1)
- anything from the failure table in `11_workflow.md`

## Writing feedback

- Cite rule IDs: "breaks STATE-2: `ai` writes `move.speed`".
- If the code is fine but the rules let something bad through, the rule
  needs fixing. Write the rule and an `R-NNN` decision for it.
- **If the same mistake shows up twice, add it to the failure table** in
  `11_workflow.md`, and to `rules/roles/worker.md` if workers make it. That
  is how the template learns.
