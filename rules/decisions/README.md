# Rule decisions

Why each rule exists. One file per decision, `R-NNN-short-name.md`, copied
from `TEMPLATE.md`. Changing what a rule says needs a new decision (typo
fixes don't). Old decisions are never deleted. When one is replaced, its
status says `replaced by R-NNN`.

A decision is `proposed` until the human accepts it.

| ID | Decision | Status |
|---|---|---|
| R-001 | [Own rules instead of 42 Norm or Unix as-is](R-001-own-rules.md) | proposed |
| R-002 | [One folder per system](R-002-folder-per-system.md) | proposed |
| R-003 | [Core in C, engine as a plug-in](R-003-core-c-engine-plugin.md) | proposed |
| R-004 | [Godot through GDExtension (godot-cpp)](R-004-godot-gdextension.md) | proposed |
| R-005 | [One writer per state section](R-005-one-writer.md) | proposed |
| R-006 | [One memory block, arenas and handles](R-006-arenas-handles.md) | proposed |
| R-007 | [Tick model chosen per game](R-007-tick-per-game.md) | replaced by R-014 |
| R-008 | [Single player; determinism is a habit, not a law](R-008-single-player.md) | proposed |
| R-009 | [Plain names, no metaphors](R-009-plain-names.md) | proposed |
| R-010 | [No visualizer in the pipeline](R-010-no-visualizer.md) | proposed |
| R-011 | [Fixed-size arrays inside sections](R-011-arrays-in-sections.md) | accepted |
| R-012 | [Function-wide and step-local variables](R-012-step-local-variables.md) | accepted |
| R-013 | [Commit every change, one branch per task](R-013-commits-and-branches.md) | accepted |
| R-014 | [Fixed tick by default; Godot's physics loop drives the core](R-014-fixed-tick-default.md) | proposed |
| R-015 | [Fixes from the first review](R-015-review-fixes.md) | proposed |
| R-016 | [A team of LLMs shaped like the code](R-016-team-shaped-like-code.md) | proposed |
| R-017 | [The team runs in tmux and talks by mail](R-017-tmux-and-mail.md) | proposed |
| R-018 | [A control panel for the team](R-018-panel.md) | proposed |
| R-019 | [One command: sclaude](R-019-sclaude.md) | accepted |
| R-020 | [Adopting existing projects](R-020-adopt-projects.md) | proposed |
| R-021 | [Git holds only the code](R-021-only-code-in-git.md) | accepted |
| R-022 | [A silent stop becomes mail](R-022-silent-stop-is-mail.md) | proposed |
| R-023 | [Cards go to the worker whose model fits them](R-023-cards-fit-the-worker.md) | proposed |
| R-024 | [Workers and QA never commit, and find the mail without TEAM_HOME](R-024-workers-never-commit.md) | accepted |
| R-025 | [A limit is not a failure](R-025-limits.md) | proposed |
| R-026 | [A card can set its agent's effort](R-026-effort-per-card.md) | accepted |
