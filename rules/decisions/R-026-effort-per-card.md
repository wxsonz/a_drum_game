# R-026 A card can set its agent's effort

- Date: 2026-11-04
- Status: accepted (the human's OK, 2026-11-04)

## Decision
- A card may carry `EFFORT medium` or `EFFORT high` (also low, xhigh,
  max). The card starts a fresh session anyway (TEAM-7), so `team/bin/fresh`
  starts that session at the card's effort. Without the line, the roster's
  effort holds.
- The roster's model field may carry an effort too: `sonnet:medium`,
  `sonnet:high`. The Claude harness reads it (`--effort`).
- agy (amended 2026-11-06, the human's OK): its model names carry the
  effort (`gemini-4-argon-low|medium|high`); `team/bin/fresh` swaps the
  roster name's suffix for the card's effort (xhigh and max mean high).
  Hermes has no effort setting: the line changes nothing there.
- The manager picks the effort per card:
  - **high**: new design across files, a cause nobody knows yet, QA of
    timing, concurrency or anything a pin can't catch, a CONTRACT PROBLEM
    to untangle.
  - **medium**: one well-specified file, a mechanical change, tests from a
    clear contract, re-running checks.
  - **low**: reading and reporting, re-running a known probe, a one-line
    fix; on costly weekly-limited models (agy Argon) the default unless the
    card needs more.

## Why
The same agent gets both kinds of card. A fixed effort either wastes the
account's limit on easy cards or under-thinks the hard ones.

## Rules affected
TEAM-13 (who gets a card now also says how hard it thinks),
`rules/templates/TASK.md` (the EFFORT line).
