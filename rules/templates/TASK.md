# Task card template

The manager fills in one card per run, for one folder (TEAM-2), and passes
it as the whole prompt to a worker or QA (`TEAM.md`). Keep it under ~30
lines (TEAM-12).

```
TASK       <id, e.g. move-03>
ROLE       worker | qa
KIND       routine | reasoning          (TEAM-13: who gets the card)
EFFORT     medium | high                (optional, R-026: this card's effort)
FOLDER     core/<system>/
GOAL       <one sentence>
DO         worker:       build behaviours B4, B5 of CONTRACT.md
           qa (before):  write tests for B4, B5
           qa (after):   verify B1 to B5
READ       rules/roles/worker.md          (qa: rules/roles/qa.md)
           core/<system>/CONTRACT.md
           core/<system>/                 (worker, and qa after: every file)
           core/state/state_<system>.h
           core/state/state_<other>.h     (each section it reads)
           Nothing else.
WRITE      worker: core/<system>/*.c, core/<system>/<system>_internal.h
           qa:     tests/<system>/
DONE WHEN  make test-<system>
           make check
           tools/check/scope core/<system>/ <base commit>
REPORT     mail it: "$TEAM_HOME/bin/mail" manager report <task> (format: end of your rules file)
IF STUCK   report CONTRACT PROBLEM and stop. Never change files outside WRITE.
```
