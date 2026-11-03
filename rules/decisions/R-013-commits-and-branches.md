# R-013 Commit every change, one branch per task

- Date: 2026-11-04
- Status: accepted (the human's decision)

## Decision
The LLM commits every change, with the WORK-6 report as the commit message.
Each task gets its own branch (and its own git worktree when sessions run in
parallel). The human reviews the branch and merges it.

## Why
Commits make each change reviewable on its own. Separate branches stop
changes made at the same time from colliding. `git log` holds the history,
so `game/PROGRESS.md` keeps no log of its own, which leaves fewer lines for
parallel tasks to conflict on.

## Rules affected
WORK-6, WORK-10, WORK-11, `game/PROGRESS.md`.
