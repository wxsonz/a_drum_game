# R-017 The team runs in tmux and talks by mail

- Date: 2026-11-04
- Status: proposed (the human's design, built and tested with fake agents;
  accept it after the first real run)

## Decision
- Every agent runs in its own tmux pane, started by `team/bin/up`.
- Agents talk only through mailboxes in `team/mail/` (the Maildir format).
- A script, the postman, delivers the mail:
  - a new card restarts its worker or QA fresh in the task's git worktree
  - any other mail gets a poke: one line typed into the agent's pane
- No agent starts or commands another.

## Why
The human wants to see every agent working at the same time, and to read
what each one does as it happens. Harnesses ordering other harnesses around
would hide that. Plain files and small scripts keep it Unix: every message
can be read with `cat`, and the postman decides nothing.

Prior art:
- Maildir (Bernstein, qmail): write in `tmp/`, rename into `new/`, so no
  message is ever half-written.
- Gas Town (Yegge): agents in tmux, mail between them, a "nudge" to wake an
  idle one.
- Claude Code agent teams: a mailbox, with teammates in tmux split panes,
  but Claude sessions only.
- Tmux-Orchestrator: send the text, then Enter after a pause.

What we gave up:
- "Idle" is a guess: the pane hasn't changed for 2 seconds.
- A poke can be missed, so unread mail is poked about again.
- Polling once a second instead of `inotifywait`, which isn't installed.

## Rules affected
New: `team/` (scripts, roster, launchers), TEAM-16, TEAM-17. Changed:
`TEAM.md`, TEAM-7, WORK-11, `rules/roles/` (mail sections),
`rules/templates/TASK.md`, `01_terms.md`, `02_layout.md`, `README.md`.
