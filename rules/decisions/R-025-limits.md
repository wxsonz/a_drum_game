# R-025 A limit is not a failure

- Date: 2026-11-04
- Status: proposed (from the human: workers and QA hit quota limits, and
  not every harness goes on after the reset like Claude Code)

## Decision
- The postman recognizes a still screen that looks like a quota or rate
  limit, and writes the manager a `limit` letter after 30 seconds. The
  agent shows as `limited`, and nobody pokes it.
- Letters can be dated: `team/bin/mail --at WHEN`. The postman holds them
  in `later/` and delivers them at that time.
- The manager moves the card to another agent that fits it, or waits. It
  leaves alone a harness that goes on by itself, and writes any other one
  a dated "continue" letter for the reset time.
- No new card for a limited agent before its reset. If every agent of a
  kind is limited, the manager tells the human.

## Why
In the human's words: "sometimes the worker or a qa hit quota limit, and
not every harness have that continue once its reset like claude code."

Before this, a limit looked like any other stop. The manager heard after 3
minutes, and the letter told it to send the card again, which only hits
the same limit. Worse, the postman's 2-minute reminder kept poking the
agent, and each poke made it call the provider again. With some providers,
that stretches a rate limit.

Where it comes from:
- Unix `at`, which runs something at a given time, for the dated letter.
- HTTP 429 and its `Retry-After` header: a rate limit says when to come
  back, and a good client waits instead of retrying.
- Claude Code's auto-resume after a usage limit is the same idea inside
  one harness.

What we gave up: the limit check guesses from the words on the screen,
since providers word it differently. A miss still gets the ordinary
stopped letter after 3 minutes, with the lines quoted.

## Rules affected
New: TEAM-19. Changed: TEAM-16, `rules/roles/manager.md`, `01_terms.md`,
`TEAM.md`. Scripts: `team/bin/postman`, `mail` (`--at`), `lib.sh`, `panel`,
`mailview`, `team/harness/fake` (`limit`).
