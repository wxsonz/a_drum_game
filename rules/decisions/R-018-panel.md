# R-018 A control panel for the team

- Date: 2026-11-04
- Status: proposed (the human asked for it; tested with fake agents)

## Decision
The top pane of the team window is a panel (`team/bin/panel`). It shows
every agent's role, harness, command, model, state, unread mail and task,
plus the postman's last lines, refreshed every second. Single keys:
- pick an agent, zoom its pane, or go into it
- read its mail, send it a message, restart it
- add, edit or drop agents (the panes follow the roster through
  `team/bin/sync`)
- change the layout

Bigger actions open in tmux popups, with `gum` menus. The postman moves to
its own window.

The roster gains Claude accounts: `claude` is the manager. `claude-b`
(`CLAUDE_CONFIG_DIR=~/.claude-b`) is QA, started blind with
`instructionFiles: managed-only`.

## Why
The human wants to change the team easily and still see the tmux panes
while doing it. The panel never hides the agents: it sits above them, and
its popups float over them.

Borrowed:
- the dashboard pane above tiled agents, from ntm and fleet
- one tool per action, from the Unix habit the rest of `team/` follows

## Rules affected
TEAM-17, `TEAM.md`, `01_terms.md`, `02_layout.md`, `team/roster`,
`team/harness/claude`.
