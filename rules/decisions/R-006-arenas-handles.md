# R-006 One memory block, arenas and handles instead of malloc/free

- Date: 2026-11-04
- Status: proposed

## Decision
The core never calls `malloc` or `free`. The engine side gives it one
memory block; the core splits it into the state and two arenas. Entities are referenced across ticks by
`{slot, gen}` handles. Capacities are fixed per game.

## Why
Per-object malloc/free (the 42 habit) makes lifetimes invisible and leaks
easy. Arenas free everything with one reset, and their names show how long
data lives. Handles catch references to dead entities. Fixed capacities
keep memory use known. Most speed comes from data layout (MEM-6), and arenas
and handles make that layout easy.

## Rules affected
MEM-1 to MEM-7.
