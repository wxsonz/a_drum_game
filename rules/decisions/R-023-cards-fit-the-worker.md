# R-023 Cards go to the worker whose model fits them

- Date: 2026-11-04
- Status: proposed (the split by model is the human's own assessment)

## Decision
- Every card has a kind: `routine` (the contract spells everything out) or
  `reasoning` (something is left to figure out). The manager decides it
  from the contract.
- Each worker has a `good_at` in `team/roster`, set by the human: routine,
  reasoning or any.
- A routine card goes to a routine agent first, a reasoning card only to a
  reasoning agent. A routine card that fails QA twice moves to a reasoning
  agent.
- The manager keeps every agent busy with ready work that fits it. It
  starts with what the most tasks wait on, and keeps QA ahead of the
  workers.
- The old TEAM-13, "one worker and one QA at a time", now applies only to
  a harness new to the team: its first card goes alone.

## Why
In the human's words: DeepSeek and GLM are about even at code, and Gemini
Flash is really quick. So the mundane work goes to Gemini Flash, and the
work that needs reasoning goes to DeepSeek and GLM.

The first real run showed the old TEAM-13 holding the team back. The
manager started one worker and one QA, as the rule said, then used three
agents. agy got nothing, because no rule said which work suits which
agent.

Where it comes from:
- List scheduling (Graham, 1966): give every free machine a ready job.
- The critical path method (Kelley and Walker, 1959): start with what
  most other work waits on.
- `make -j` does both for a build.
- Model routing for LLMs, such as FrugalGPT (2023) and RouteLLM (2024):
  send easy requests to a fast, cheap model and hard ones to a strong
  model. If the cheap answer isn't good enough, move up. Here that is the
  move after two failed QA rounds.

What we gave up: a routine agent waits rather than take reasoning work,
even when it's free.

## Rules affected
Changed: TEAM-13, `rules/roles/manager.md`, `rules/templates/TASK.md`
(KIND), `game/PROGRESS.md` (Kind column), `team/roster` (good_at),
`01_terms.md`, `TEAM.md`. Scripts: `team/bin/status`, `panel`, `add`.
