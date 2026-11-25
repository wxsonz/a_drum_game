# TEAM.md: who plays which role, and how the team runs

> The team lives in `team/roster`. Change it from the panel (keys below) or
> in any editor. A role is a job, not a model (TEAM-1).

## The roster (`team/roster`)

| Name | Role | Harness | Model | Command | Good at |
|---|---|---|---|---|---|
| manager | manager | claude | opus | `claude` (the main Claude account) | - |
| worker-1 | worker | hermes | the profile's own | `fuka` (Hermes, DeepSeek) | reasoning |
| worker-2 | worker | hermes | the profile's own | `fumika` (Hermes, GLM) | reasoning |
| worker-3 | worker | agy | gemini-3.8-flash-medium | `agy` (Gemini) | routine |
| qa-1 | qa | claude | the account's own | `claude-b` (the second Claude account) | - |
| qa-2 | qa | claude | the account's own | `claude-b` (added 2026-11-04: QA was the bottleneck) | - |
| human | human | none | - | - | - |

QA is Claude, a different model from every worker, so it doesn't share
their blind spots (TEAM-1).

**Good at** is your call on each worker's model (TEAM-13). DeepSeek and GLM
are about even at code, so they get the cards that need reasoning. Gemini
Flash is quick, so it gets the routine ones. The manager decides each
card's kind from its contract, and keeps every agent busy with work that
fits it. Change `good_at` in the roster when you learn more about a model.

## Running it

```sh
sclaude           # in a game folder: open its team (inside tmux: switch to it)
                  # in an empty folder: start a new game here, then open it
sclaude status    # the same table as the panel, in any terminal
sclaude down      # stop; the mail and the worktrees stay
```

The cursor starts in the manager's pane, so you can type your request
straight away. The manager gets a short note at startup telling it that it
runs this team, and which mail commands to use. `sclaude` is
`team/bin/up`, `status` and `down` with one name, and it works from any
folder of the game, even inside a task's worktree.

Every agent runs in its own pane, so you can watch them all work at once,
read along as they think, and type into any of them. Agents never start or
command each other: they only send mail (TEAM-16).

## The panel

The top pane of the team window is the panel. It shows the whole team,
refreshed every second, with the postman's last lines under it:

```
 #  NAME       ROLE     GOOD AT   HARNESS  COMMAND    MODEL      STATE    MAIL  TASK
 1  manager    manager  -         claude   claude     opus       running  0     -
 2  worker-1   worker   reasoning hermes   fuka       -          running  0     move-03
 5  qa-1       qa       -         claude   claude-b   -          done     1     move-03
```

| State | Means |
|---|---|
| `waiting` | no card yet |
| `running` | busy: on a card, or (the manager) talking with you |
| `idle` | busy, but its screen has been still for 30 seconds |
| `limited` | stopped on a quota or rate limit; nobody pokes it until its reset |
| `done` | sent its report or problem |

When the manager is idle and nobody else is busy, the top line says
**your turn**: nothing moves until you answer the manager in its pane.

| Key | Does |
|---|---|
| `t` | talk: go to the manager's pane |
| `j` `k`, arrows, `1`-`9` | pick an agent |
| enter or `z` | zoom its pane to read it (prefix `z` zooms back) |
| `g` | go to its pane, to type into it |
| `m` | read its mail (nothing gets marked read) |
| `s` | send it a message, as the human |
| `r` | restart it with an empty context; a worker or QA redoes its card |
| `a` | add an agent: menus for role, harness, command and model, then a pane |
| `e` | edit `team/roster` in `$EDITOR`; the panes follow when you save |
| `d` | drop the picked agent from the team |
| `l` | next layout: panel on top, all tiled, panel on the left |
| `q` | leave (back to your last tmux session); the team keeps running |
| `Q` | stop the whole team |

Bigger actions (mail, send, add, edit) open in a tmux popup over the panes,
so the agents stay in view. The menus need `gum`.

## How the mail works

- Each agent has a mailbox, `team/mail/<name>/`, with `tmp/`, `new/` and
  `cur/`. This is the Maildir format from qmail. Messages are plain text
  files, so `ls`, `cat` and `grep` read them.
- To send: `team/bin/mail <to> <card|report|problem|note> [task] < body`
- To send later: `team/bin/mail --at 15:05 <to> note <task> < body`. The
  letter waits in `team/mail/<to>/later/` until 15:05, then goes out like
  any other, like Unix `at`. `--at` takes anything `date -d` reads, such as
  "+2 hours" or "tomorrow 09:00".
- To read: `team/bin/inbox <your name>` prints your unread mail and marks
  it read.
- The **postman** (`team/bin/postman`, in the tmux window `postman`) checks
  the mailboxes every second and only moves things along:
  - **A card for a worker or QA.** Once that agent has reported on its last
    card, `team/bin/fresh` restarts it with an empty context, inside the
    task's git worktree. The worktree is `<repo>@<task>` (next to the repo), made with the
    first card of a task. The new session's first message tells the agent
    to read its mail.
  - **Any other mail.** Once the agent's screen has been still for 2
    seconds, `team/bin/poke` types one line into it:
    `You have new mail. Run: .../inbox <name>`. If the mail is still unread
    two minutes later, the postman pokes again. The manager is poked only
    once it has been idle for 30 seconds, so a poke doesn't land in the
    middle of what you are typing.
  - **Mail for the human.** One desktop notification and one tmux message
    per letter. Reading your mail from the panel (`m` on your own row)
    marks it read.
  - **An agent that goes still without writing** (TEAM-18). The postman
    watches every screen. A worker or QA whose screen has been still for 3
    minutes, with no report or problem sent, gets a `stopped` letter
    written for it, to the manager. The letter quotes its last lines and
    says what to do. The manager gets no such letter, because it talks with
    you in its own pane.
  - **An agent that stops on a quota or rate limit** (TEAM-19). If its
    still screen shows words like "rate limit", "quota" or "too many
    requests", the manager gets a `limit` letter after 30 seconds instead.
    The agent shows as `limited`, and isn't poked, because each poke would
    try the provider again. The manager moves its card to another agent
    that fits, or waits: Claude goes on by itself after the reset, and any
    other agent gets a dated "continue" letter for the reset time.
  - **An agent that never read its card** is held up by something in its
    pane, such as a "trust this folder?" question. After 30 still seconds
    the letter goes to you, because only you can answer there. It isn't
    poked meanwhile: a poke ends with Enter, and in Claude's trust question
    Enter means "No, exit".
  - Screens are compared with the digits left out. A status bar clock
    (Hermes has one) changes every second, so without that, a Hermes agent
    would never look still and would never be poked.
- An agent counts as busy from its fresh start until it sends a `report` or
  a `problem`. The postman never restarts a busy (`running`) agent.
- The times can be changed before `sclaude` starts the team:
  `TEAM_IDLE=30`, `TEAM_STALL=180` and `TEAM_REPOKE=120` seconds.
  `TEAM_NOTIFY=0` turns the desktop notifications off.
- **Big assets kept out of git** (say, generated images) are listed in
  `team/shared`. Each task's worktree gets a link to the main checkout's
  copy, so nothing is copied and nothing is missing.

## The launchers (`team/harness/`)

One small script per harness turns a roster line into a command:

- **`claude`**: Claude Code. The command picks the account: `claude` is the
  main one. `claude-b` runs with `CLAUDE_CONFIG_DIR=~/.claude-b`, like your
  alias (an alias doesn't work inside a script, so the launcher does it
  itself). A Claude worker or QA starts blind:
  - `--settings` with `instructionFiles: managed-only` and
    `claudeMdExcludes`, so it reads no `CLAUDE.md`, `AGENTS.md` or rules
  - `--permission-mode auto`
  - `--add-dir team/`, so it can reach the mail
- **`hermes`**: `<command> chat [-m <model>] --ignore-rules --yolo -q
  "<first message>"`, for workers and QA.
  - `--ignore-rules` keeps `AGENTS.md` out (TEAM-7).
  - `--yolo` lets it run unattended. That is safe only because the agent
    works in its own worktree and the scope check (CHECK-10) checks what it
    changed.
- **`agy`**: `agy --mode accept-edits --add-dir team/ --settings
  '{"trustedWorkspaces":["<worktree>"]}' [--model <model>] -i
  "<first message>"`.
  - `--settings` trusts the task's worktree for that session only, so agy
    doesn't stop at "Do you trust the contents of this project?" in every
    new worktree. Nothing is saved to your settings.
  - Without help, agy asks "Run this command?" before every shell command,
    even in `--mode auto` (tested). You chose to let it run commands
    unattended, like Hermes's `--yolo`: `--dangerously-skip-permissions`
    in `team/harness/agy` (2026-11-04). Take it out to approve each
    command in its pane instead.
  - Check once whether agy loads `AGENTS.md`. If it does, the first lines of
    `AGENTS.md` send it to its card anyway.
- **`fake`**: a stand-in agent that answers every card with a report. Use it
  to test the team without spending tokens: make a roster with `fake` as the
  harness of every agent. Its command field picks a behaviour: `-` (as
  above), `silent` (never reports), `clock` (a ticking clock, like Hermes)
  or `stuck` (asks a question before it starts, like Claude's trust
  question).

## Things to know

- Your `~/.tmux.conf` has `destroy-unattached on`, which kills detached
  sessions. `team/bin/up` turns it off for the team session only, so the
  team keeps running when you leave it.
- Tested with the real harnesses on 2026-11-04 (a private tmux server):
  - a poke reaches `claude`, `claude-b`, `fuka` (Hermes) and `agy`
  - Claude asks "Do you trust this folder?" once per git repo, for each
    account. A worktree counts as its repo, and a trusted parent folder
    doesn't count for a git repo (a plain folder inherits it). So the first
    QA card of a new game stops at that question, and you get a letter.
    Answer yes once in its pane, and that account never asks in that game
    again. To skip even that, run `claude-b` once in the game's folder and
    answer yes.
  - a Claude worker or QA gets its first message after `--`, because
    `--add-dir` takes every word after it as a folder name (without it, QA
    sat idle until the postman's reminder)
