# OWNERSHIP.md: who owns each job (ENGINE-6)

> Decide each row with the human when the game starts (START-1). Change a
> row only through a `G-NNN` decision. Engine-owned results come back to
> the core as commands (ENGINE-7).

| Job | Owner (core / engine) | Commands it sends back, if engine-owned | Why |
|---|---|---|---|
| game rules | core | - | always core |
| collision / physics | | | |
| pathfinding | | | |
| animation | | | |
| audio | engine | - | reacts to events |
| UI | engine | UI actions; panels open and close by command (ENGINE-9) | |
| camera | engine | - | |
| particles, screen shake | engine | - | visual only (ENGINE-8) |
| input mapping | engine | input commands | |
| pause, game speed | engine | - | calls `core_tick` less or more often (TICK-2) |
| save / load | | | |
