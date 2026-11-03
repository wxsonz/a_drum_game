# R-019 One command: sclaude

- Date: 2026-11-04
- Status: accepted (the human named it: "squad claude")

## Decision
`sclaude`, installed as a symlink in `~/.local/bin`, is the only command to
type:
- In a game repo (any folder of it, or a task's worktree), it opens the team.
- In an empty folder, it offers to start a new game there from the
  template: it copies the template, makes a git repo, commits, and opens the
  team.

The cursor starts in the manager's pane. The manager gets a short startup
note (`--append-system-prompt`) saying it runs the team and listing its mail
commands.

## Why
The human wants a portal: type one word in a terminal, and the team for
that folder opens, ready to take a request. The script lives only in the
template, so every game uses the same, latest copy.

It refuses to run where it could do damage: a non-empty folder that isn't a
repo, or the template itself. It never overwrites an existing file.

## Rules affected
`README.md`, `TEAM.md`, `team/bin/up` (focus on the manager),
`team/bin/panel` (key `t`), `team/harness/claude` (the startup note).
