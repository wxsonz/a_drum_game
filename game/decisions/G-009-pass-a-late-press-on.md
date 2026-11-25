# G-009 A press too late for a note goes to the next one

- Date: 2026-11-26
- Status: accepted (the human, 2026-11-26)

## Decision
- A press past a note's OK window is judged on the next hit note, if it has
  that note's colour and lands in that note's OK window. The note passed
  over is a miss (judge contract B7).
- Everything else stays: the windows (25 / 75 / 108 ms), a wrong colour
  uses a note up, a late press with no such next note is BAD.

## Why
A note nobody hit stayed in the way until 108 ms. A press 75-108 ms late
was spent on it as BAD, and often cost the next note too. osu!lazer's taiko
has no note lock rule; it drops an unhit note after its OK window, so the
press reaches the next one (read in its source: `CanBeHit`, `DrawableHit`).

Replayed on 204 of the human's runs (84,791 notes): BAD and missed 9,345 ->
8,962, GOOD 59,124 -> 59,491. Dropping every note after OK, as lazer does:
9,022. Without the colour condition: 8,997. Always the nearest note (as
loose as osu!standard): 9,884, worse, because in streams it skips a note
hit only slightly late.

Given up: runs from before aren't exactly comparable (about 0.4% of notes).

## Rules affected
`core/judge/CONTRACT.md` (B7).
