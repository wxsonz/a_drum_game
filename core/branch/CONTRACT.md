# CONTRACT: core/branch/

## Job
Decides which branch (Normal, Expert, Master) each branch group plays,
from the accuracy or the drumroll hits before it.

## Owns (writes)
`t_branch` (`state/state_branch.h`). Queue:
- `branch.decisions` (cap GROUP_CAP): this tick's decisions. A group is
  decided once, so it can't overflow.

## Reads (const)
`run` (phase, ended_now, forfeit, now_s, course), `chart` groups,
`route` (order), `judge` (grade, roll_hits; this tick's), `data.judge`.
Read functions: `chart/chart_read.h`, `data_judge`.

## Update functions
- `branch_update`: after judge, before score (TICK.md row 6).

## Source (CONVERT-8)
`scripts/player.gd` `_decide` and its call in `_process`.

## Behaviours
- **B1** First `decisions_count` = 0. Decisions are made when phase is
  PLAYING, or `ended_now` and not `forfeit`.
- **B2** While `next` < the course's group_count and now_s >= that
  group's decide_s + the bad window (not divided by speed): decide it,
  `next` + 1.
- **B3** The section: notes in `route.order` with section_s <= t_s <
  decide_s. With `by_rolls`: v = the sum of their `roll_hits` (has_end
  notes only). Otherwise, over its hit notes: v = (sum of `accuracy` of
  each grade, NONE counting 0) / their number * 100.0, or 0 with none.
- **B4** b = M if v >= y, else E if v >= x, else N. Push {group, b, v}.
  If b differs from `want[g]` (NONE counts as N): `want[g]` = b and
  `version` + 1.

## Invariants (asserted)
- `next <= GROUP_CAP`

## Done when
- `make test-branch`, `make check`, `tools/check/scope core/branch/ <base>`
