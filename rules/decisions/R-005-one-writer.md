# R-005 One writer per state section

- Date: 2026-11-04
- Status: proposed

## Decision
Each system owns one section of `t_state`. Update functions get their own
section as mutable and the rest of the state as `const`. Other systems ask
for changes through queues.

## Why
"Who changed this value?" is the hardest question when tracing a game.
With one writer per section, the answer is the section's name, and the
compiler enforces it through `const`, with no script needed. This only
works because sections hold arrays, not pointers (R-011). It also makes
LLM mistakes ("just write that field from here") fail to compile.

## Rules affected
STATE-2, STATE-3, STATE-7, STATE-8, TICK-3, STYLE-19.
