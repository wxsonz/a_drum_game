# R-016 A team of LLMs shaped like the code

- Date: 2026-11-04
- Status: proposed (the human's design, written down by Claude; accept it
  after review)

## Decision
A team of roles builds the game:
- an **architect** lays out the top with the human
- a **manager** runs the team and sees only the top
- **workers** each build one folder from a task card, and see only that card
- **QA** writes each folder's tests from its contract before the worker
  starts, then verifies the result

Every folder has a `CONTRACT.md`.

## Why
This is the human's vision: small, cheap models do the small work, a strong
model manages, QA checks every folder, and the same process fits any game.
The code architecture already has the right shape for it:
- Systems connect only through data in the state, so a worker never needs
  another folder's code.
- Everything shared is at the top, so the manager never needs the inside of
  a folder.
- An update function takes only its own section and the `const` state, so
  each system can be tested alone.

Prior art: Parnas (information hiding), Conway's law, design by contract,
and Anthropic's orchestrator-workers pattern. Known ways LLM teams fail
come from Cognition, the MAST taxonomy and Anthropic. TEAM-4, TEAM-5,
TEAM-8 and TEAM-10 guard against them.

What we gave up: every change goes through several model runs (QA tests,
worker, QA verify). That costs tokens and time, even for a one-line fix
inside a folder.

## Rules affected
- New: `14_team.md` (TEAM-1 to TEAM-15), `rules/roles/`,
  `rules/templates/`, `TEAM.md`, LAYOUT-11, CHECK-9, CHECK-10.
- Changed: `AGENTS.md`, `12_review.md`, `13_start.md` (START-1 to START-6),
  WORK-1, WORK-10, WORK-11, CHECK-4 (game tests move to `tests/game/`),
  CHECK-5, SYS-1, SYS-7, `game/PROGRESS.md` (the board).
- Kept for later: the ideas in `LATER.md`.
