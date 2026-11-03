# R-021 Git holds only the code

- Date: 2026-11-04
- Status: accepted (the human's rule, for every project)

## Decision
- Git holds only what the project makes: code, rules, docs, tests, and small
  data tables we write.
- Content gathered from elsewhere never goes in git: songs, charts, covers,
  any asset we may not hand out. Neither do generated files.
- Such content is kept out with `.gitignore`. `game/GAME.md` says where it
  comes from, and `team/shared` links it into worktrees.
- The architect decides what is code and what is content, and does not ask
  the human.

## Why
In the human's words: "what is in git are the game codes only, because all
of those songs and covers are possible to gather from somewhere, but I'm in
no liberty to provide them." This also keeps worktrees small and the history
clean.

Along with it comes a wider rule. A question that the rules or a sensible
default can answer is the team's to reason out, not the human's (WORK-12).

## Rules affected
New: LAYOUT-12, WORK-12, CONVERT-11. Changed: `sclaude` (it no longer
commits a project's files), `13_start.md` (START-2 item 7),
`rules/roles/architect.md`, `rules/roles/manager.md`, `rules/roles/qa.md`,
`01_terms.md`, `README.md`, R-020.
