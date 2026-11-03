# R-020 Adopting existing projects

- Date: 2026-11-04
- Status: proposed (the human asked for it; tested on a copy of a real
  project)

## Decision
`sclaude` in a non-empty folder adopts the project:
1. It makes a git repo if needed.
2. It adds the template. The project's own `AGENTS.md` and `CLAUDE.md` move
   to `game/old_*`.
3. It creates `game/MIGRATION.md`.
4. It commits only those files.

The architect then follows `rules/15_convert.md`: decide what goes in git
and commit the code as the baseline (CONVERT-11), then research, map, pin,
and port one part at a time.

Two details make existing projects work:
- Task worktrees sit next to the repo (`<repo>@<task>`), so a path like
  `../other_project` still works inside them.
- `team/shared` lists big untracked folders (generated assets) to link into
  each worktree, so they are neither copied nor missing.

Tasks branch from whatever branch the main checkout is on.

## Why
The human wants to convert existing codebases, and maybe projects that
aren't games. The baseline commit, made by the architect once it knows
what is code, makes the whole conversion undoable. It
refuses the home folder, `/`, the template itself, a repo with uncommitted
changes, and any file it would overwrite.

Prior art: Martin Fowler's strangler fig; Michael Feathers'
characterization tests.

## Rules affected
New: `15_convert.md` (CONVERT-1 to CONVERT-10),
`rules/templates/MIGRATION.md`, `team/shared`. Changed: `sclaude`,
`AGENTS.md`, `rules/roles/architect.md`, `01_terms.md`, `README.md`,
`LATER.md`, `team/bin/lib.sh`, `team/bin/fresh`.
