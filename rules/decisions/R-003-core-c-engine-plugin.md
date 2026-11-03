# R-003 Core in C, engine as a plug-in

- Date: 2026-11-04
- Status: proposed

## Decision
Game rules are pure C in `core/`, with no engine and no OS. Engines
connect through five calls in `core/core.h`.

## Why
C is the language I can read and review. It must work with Godot now and
my own engine later, without rewriting the game. A pure core also runs
headless for tests, replays and balance runs (Functional Core, Imperative
Shell; Handmade Hero's platform/game split).

## Rules affected
ENGINE-1 to ENGINE-9.
