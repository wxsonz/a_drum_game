# OWNERSHIP.md: who owns each job (ENGINE-6)

> Decided at the conversion (START-1, CONVERT-4). Change a row only through
> a `G-NNN` decision. Engine-owned results come back to the core as
> commands (ENGINE-7).

| Job | Owner (core / engine) | Commands it sends back, if engine-owned | Why |
|---|---|---|---|
| game rules: judging, combo, gauge, score, rolls, balloons, branches, hands, slips, autoplay | core | - | always core |
| the run record's numbers | core (`view.result`) | - | ENGINE-9 |
| chart parsing for a run | core (`core/chart/`) | - | G-004 |
| song clock (what is being heard) | engine (`song_clock.gd`) | `CMD_TIME`, `CMD_HIT` stamped with audio time | the audio mixer and latency are the engine's (G-001) |
| collision / physics | none | - | not in this game |
| pathfinding | none | - | not in this game |
| animation (pops, flying notes, count-ups, balloon bounce) | engine | - | visual only (ENGINE-8) |
| audio: song, drum sound on key press, skin sounds | engine | - | the key thread starts the drum sound the moment the key goes down (G-010); skin sounds react to events |
| UI: browser, run page, diagnose, settings, skins | engine | `CMD_START`, `CMD_STOP` | G-002: their analysis stays GDScript for now |
| camera | none | - | a fixed 1280×720 screen |
| particles, screen effects | engine | - | visual only (ENGINE-8) |
| input mapping (key → colour + hand), and when a key was pressed | engine | `CMD_HIT color hand audio_s` (`audio_s`: of the press) | the key thread in the bridge (G-008) |
| pause, game speed | none / core | practice speed is a run option in `CMD_START` | there is no pause; the engine plays the audio at that speed |
| save / load | engine | - | writes `history.jsonl` and `user://notes/` from `view.result` |
| library scan, catalog, covers, ratings | engine | - | G-002 |
