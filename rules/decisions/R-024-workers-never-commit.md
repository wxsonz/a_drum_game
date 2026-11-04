# R-024 Workers and QA never commit, and find the mail without TEAM_HOME

- Date: 2026-11-04
- Status: accepted (the human's OK, 2026-11-04)

## Decision
- `rules/roles/worker.md` and `rules/roles/qa.md` say it themselves: never
  commit, branch, rebase or stash. Changes stay in the worktree; the
  manager commits (WORK-10).
- If `$TEAM_HOME` is empty in the agent's shell, it uses the folder of the
  inbox command in its first message (`<path>/team/bin/`).
- `team/bin/mail` finds the sender from the task worktree when
  `TEAM_AGENT` is missing.

## Why
On lib-01, a worker whose harness ran shell commands without the `TEAM_*`
environment committed its own work and mailed its report as "human", so
the postman never marked it done. WORK-10 forbids worker commits, but only
the manager reads it: the worker's own rules never said so.

## Rules affected
WORK-10 (now also stated in worker.md and qa.md), TEAM-16 (mail).
