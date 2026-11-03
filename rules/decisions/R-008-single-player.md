# R-008 Single player; determinism is a habit, not a law

- Date: 2026-11-04
- Status: proposed

## Decision
The template targets single-player games. Same results on the same build
and machine are required (replays, golden tests). Same results across
machines, which lockstep multiplayer needs, are not required unless a game
decides it.

## Why
Most planned games are single player. Multiplayer adds a lot more data
flow to design (networking, prediction, cross-machine float rules).
Determinism on one machine costs almost nothing and gives replays, golden
tests and diffable bugs, so we keep it.

## Rules affected
CHECK-3, STATE-7.
