# CONTRACT: core/<system>/

> The architect or manager writes this file. The worker reads it and never
> edits it. QA writes tests from the behaviours. Keep it under ~60 lines
> (TEAM-12).

## Job
One sentence (SYS-1).

## Owns (writes)
Its section, `t_<system>` in `core/state/state_<system>.h`:
- `<system>.<field>[ENTITY_CAP]`: type, unit, meaning

Queues it fills:
- `<system>.<queue>` (cap N): item; when full, drop and count in
  `<system>.<queue>_dropped`

## Reads (const)
- `life.alive[]`
- the `ai.wants` queue

Read functions it may call: `life_is_alive` (`life/life_read.h`)

## Update functions
- `<system>_update`: runs after `<x>`, before `<y>` (TICK.md row N)
- `<system>_init`: what it sets at init

## Behaviours (QA tests each one)
- **B1** When <inputs>, then <fields> hold <values>. Nothing else in the
  section changes.
- **B2** ...
- **B3** When the queue is full, the item is dropped and `..._dropped` goes
  up by one.

## Invariants (asserted in the update)
- `<system>.<count> <= <SYSTEM>_<NAME>_CAP`

## Rules here (on top of rules/roles/worker.md)
- e.g. no trigonometry in this folder

## Done when
- every test in `tests/<system>/` passes
- `make check` passes
- `tools/check/scope core/<system>/ <base commit>` passes
