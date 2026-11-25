# R-022 A silent stop becomes mail

- Date: 2026-11-04
- Status: proposed (from the human's question: "wouldn't that mean we need a
  mailman for this as well?")

## Decision
- The postman watches every agent's screen, with the digits left out, so a
  status bar clock doesn't count as a change.
- A busy agent whose screen has been still for 30 seconds shows as `idle`.
- A worker or QA still for 3 minutes, with no report or problem sent, gets
  a `stopped` letter written for it by the postman, to the manager. The
  letter quotes the agent's last lines and says what to do, so a manager
  that never read TEAM-18 still knows.
- A worker or QA that never read its card is held up by something in its
  own pane (a trust question, a login, an error). After 30 still seconds
  the letter goes to the human, and nobody pokes it meanwhile.
- The manager's own stops get no letter, because it talks with the human in
  its own pane. The panel says "your turn" when the manager is idle and
  nobody else is busy.
- Mail for the human gets one notification per letter, not a reminder every
  two minutes. The human's own mail is marked read once they view it from
  the panel.

## Why
Until now, only the agents moved the team, by writing mail. An agent that
stops without writing (it forgot its report, asked a question in its own
pane, or waits on a prompt) stops the team, and nothing tells anyone. LLMs
forget to write. A script doesn't forget to look.

Watching the screen works the same for every harness. Claude Code's Stop
hook would be exact, but only for Claude: Hermes and agy would each need
their own. What we gave up: the watch is a guess. A command that runs for
more than 3 minutes on a still screen gets a letter too, and the letter
says to wait in that case.

The live test of the real harnesses (2026-11-04) also showed that Hermes's
status bar clock changes every second. The old check before a poke ("the
screen was still for 2 seconds") never passed for a Hermes agent, so it was
never poked. Leaving the digits out fixes that too.

The first real cards (the same day) added two lessons:
- Claude asks "Do you trust this folder?" once per git repo and account,
  and the answer it starts on is "No, exit". The postman's reminder poke
  ends with Enter, so a poke into that question could close the agent. An
  agent that hasn't read its card gets no poke; the human gets a letter.
- The claude launcher put the first message right after `--add-dir`, which
  takes every word after it as a folder. QA never got its first message
  and waited for the reminder. Fixed with `--` before the message.

## Rules affected
New: TEAM-18. Changed: TEAM-16, TEAM-7 (how a Claude worker starts blind),
`rules/roles/manager.md`, `01_terms.md`, `TEAM.md`. Scripts:
`team/bin/postman`, `lib.sh` (`screen_sig`, and `pane_alive`, which tmux 3.8
fooled), `mail`, `fresh`, `restart`, `panel`, `mailview`,
`team/harness/agy`, `team/harness/fake`, `team/harness/claude`.
