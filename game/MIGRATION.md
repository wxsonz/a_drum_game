# MIGRATION.md: converting this project (rules/15_convert.md)

> Status: **converting**   (becomes `finished` when every row is done or kept)
> Kept by the architect, then the manager. Every old part has one row.

## The project before (CONVERT-2)
One paragraph: what it is, how it runs, what its old tests check, what it
depends on outside its folder.

## Map (CONVERT-3)

| Old part | What it does | Goes to | Pin tests | Status |
|---|---|---|---|---|
| `scripts/parser.gd` | reads the level files | `core/level/` | `tests/level/pin_*.txt` | todo |
| `scripts/menu.gd` | the main menu | engine side, stays | - | kept: UI only |

Status: `todo` → `pinned` → `ported` → `switched` → `done`, or `kept`
(it stays as it is: say why).

## Bugs found while porting (CONVERT-6)
-
