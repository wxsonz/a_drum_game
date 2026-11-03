# R-007 Tick model chosen per game

- Date: 2026-11-04
- Status: replaced by R-014

## Decision
Each game picks a fixed tick (constant dt, N UPS) or a variable tick (dt
per frame, given as input) and records the choice in `game/TICK.md` and
`game/decisions/`. Either way, the core never reads a clock.

## Why
The games range from management/RTS (fixed tick fits) to action games that
lean on engine physics (variable tick may fit better). One fixed rule would
be wrong for half of them. Passing time in as input keeps replays working
in both models.

## Rules affected
TICK-6, TICK-7.
