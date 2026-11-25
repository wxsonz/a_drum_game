# FIELDS.md: every field in t_state

> STATE-4: every field in `core/state/` has a row here, added in the same
> change. Sections in tick order. Members of a list item are rows
> `section.list[i].member`. Song time is chart seconds in `double` (G-001);
> "note" means a course note index (0 .. the course's note_count - 1).

## Memory (MEM-1, MEM-3)
| Part | Size | Holds |
|---|---|---|
| `t_state` | `sizeof(t_state)`, about 2.6 MB | all game state |
| `arena_data` | `CORE_ARENA_DATA_SIZE` 4 MiB | the data tables and the parsed chart, read-only after init |
| `arena_tick` | `CORE_ARENA_TICK_SIZE` 1 MiB | scratch memory, reset every tick (route's sort) |

The whole block (`core_memory_size()`) is about 7.9 MB, one per run.

## Capacities (MEM-6)
| Name | Value | Why this size |
|---|---|---|
| `NOTE_CAP` | 20480 | notes in one course; the library's largest is 17772 (a 22-minute joke chart) |
| `MEASURE_CAP` | 1024 | measure numbers in one course run 1..1023; the largest course has 477 |
| `GROUP_CAP` | 128 | branch groups in one course; the most is 57 |
| `CHART_COURSE_CAP` | 16 | courses in one file; the most is 14 |
| `CHART_NOTE_CAP` | 32768 | notes in one file, all courses; the most is 17772 |
| `CHART_MEASURE_CAP` | 4096 | measures in one file; the most is 1927 |
| `CHART_GROUP_CAP` | 256 | branch groups in one file; the most is 57 |
| `CHART_TEXT_CAP` | 16 | course name, base, level: 15 bytes + 0 |
| `DATA_JUDGE_CAP` | 8 | rows of judge.csv (3 used) |
| `DATA_COURSE_CAP` | 16 | rows of course.csv (5 used) |
| `DATA_NAME_CAP` | 16 | a row name: 15 bytes + 0 |
| `INPUT_CMD_CAP` | 256 | commands between two ticks (4 ms): a handful in play |
| `INPUT_HIT_CAP` | 64 | drum hits in one tick; four keys can't make more |
| `INPUT_COURSE_CAP` | 16 | course name in `CMD_START` |
| `AUTOPLAY_HIT_CAP` | 64 | autoplay hits in one tick, even after a long frame |
| `JUDGE_JUDGED_CAP` | 512 | judgements in one tick: 128 hits at most, the rest misses after a stall |
| `JUDGE_DRUM_CAP` | 128 | roll hits in one tick: one per hit at most |
| `SCORE_HIST_BINS` | 40 | bins of the run's timing histogram (History.HIST_BINS) |
| `VIEW_NOTE_CAP` | 4096 | notes 3 s behind to 12 s ahead of now |
| `VIEW_BAR_CAP` | 256 | barlines in that window |
| `VIEW_EVENT_CAP` | 1024 | events in one tick: 512 + 128 + 128 + 1 at most |
| `VIEW_DENSITY_BINS` | 110 | samples of density across the song bar (Hud.BINS) |
| `VIEW_TEXT_CAP` | 16 | course name and level in the view |

## core (writers: core.c, tick.c)
| Field | Type | Unit | Readers | Meaning |
|---|---|---|---|---|
| `core.tick` | `uint64_t` | ticks | tools | ticks run since init; a step counter only (G-001) |
| `core.dt_s` | `double` | s | - | seconds per tick (1 / UPS); no system uses it |
| `core.seed` | `uint64_t` | - | - | the seed from the config; nothing is random yet |
| `core.arena_data` | `t_arena` | - | data, chart | see Memory |
| `core.arena_tick` | `t_arena` | - | route, during a tick | see Memory |

## data (writer: data_init, at init only)
| Field | Type | Unit | Readers | Meaning |
|---|---|---|---|---|
| `data.judge` | `const t_data_judge *` | - | judge, branch, score | rows of judge.csv, in arena_data |
| `data.judge[i].name` | `char[16]` | - | data | good, ok, bad |
| `data.judge[i].window_s` | `double` | s real | judge, branch | see DATA.md |
| `data.judge[i].gauge` | `double` | steps | score | see DATA.md |
| `data.judge[i].accuracy` | `double` | - | branch | see DATA.md |
| `data.judge[i].points` | `double` | - | score | see DATA.md |
| `data.judge_count` | `uint32_t` | rows | data | |
| `data.row_good` | `uint32_t` | row | data_judge | index of the `good` row |
| `data.row_ok` | `uint32_t` | row | data_judge | index of the `ok` row |
| `data.row_bad` | `uint32_t` | row | data_judge | index of the `bad` row |
| `data.course` | `const t_data_course *` | - | run | rows of course.csv |
| `data.course[i].name` | `char[16]` | - | data_clear_pct | course base name |
| `data.course[i].clear_pct` | `double` | % | run | the clear line |
| `data.course_count` | `uint32_t` | rows | data | |
| `data.play` | `const t_data_play *` | - | run, route, autoplay, score | the one row of play.csv |
| `data.play->lead_s` | `double` | chart s | see DATA.md | DATA.md |
| `data.play->end_pad_s` | `double` | chart s | see DATA.md | DATA.md |
| `data.play->over_pad_s` | `double` | chart s | see DATA.md | DATA.md |
| `data.play->break_reset_s` | `double` | s real | see DATA.md | DATA.md |
| `data.play->clear_default_pct` | `double` | % | see DATA.md | DATA.md |
| `data.play->score_max` | `double` | points | see DATA.md | DATA.md |
| `data.play->drum_points` | `double` | points | see DATA.md | DATA.md |
| `data.play->hist_range_s` | `double` | s real | see DATA.md | DATA.md |
| `data.play->auto_balloon_s` | `double` | s real | see DATA.md | DATA.md |

## chart (writer: chart_init, at init only)
Layout: arrays of structs in arena_data, because the run reads whole notes.
Indexes in `group` and in the `chart_*` read functions are course-local.

| Field | Type | Unit | Readers | Meaning |
|---|---|---|---|---|
| `chart.courses` | `const t_chart_course *` | - | all | the courses that had `#START`, in file order (some may have 0 notes) |
| `chart.courses[i].name` | `char[16]` | - | run, view | `Oni`, `Edit`, `Oni P1` ... |
| `chart.courses[i].base` | `char[16]` | - | run | the course without the P1/P2 side |
| `chart.courses[i].level` | `char[16]` | - | view | LEVEL as written |
| `chart.courses[i].bpm` | `double` | beats/min | - | the course's starting BPM |
| `chart.courses[i].end_s` | `double` | chart s | run | where the course ends: the time after its last measure, or a later roll or note (as the old `c.end`) |
| `chart.courses[i].note_first` | `uint32_t` | index | chart_read | first note in `chart.notes` |
| `chart.courses[i].note_count` | `uint32_t` | notes | all | |
| `chart.courses[i].measure_first` | `uint32_t` | index | chart_read | |
| `chart.courses[i].measure_count` | `uint32_t` | measures | run, view | |
| `chart.courses[i].group_first` | `uint32_t` | index | chart_read | |
| `chart.courses[i].group_count` | `uint32_t` | groups | route, branch, view | |
| `chart.course_count` | `uint32_t` | courses | run | at least 1 |
| `chart.notes` | `const t_chart_note *` | - | all | every course's notes, each course in written order |
| `chart.notes[i].t_s` | `double` | chart s | all | when the note is hit |
| `chart.notes[i].end_s` | `double` | chart s | route, judge, view | end of a roll or balloon; 0 when `has_end` is 0 |
| `chart.notes[i].bpm` | `double` | beats/min | view | BPM at the note |
| `chart.notes[i].scroll` | `double` | × | view | SCROLL at the note (never 0) |
| `chart.notes[i].measure` | `uint32_t` | measure m | route, score, view | |
| `chart.notes[i].group` | `int32_t` | group | route | branch group, -1 outside |
| `chart.notes[i].count` | `uint32_t` | hits | judge, view | balloons: hits to pop |
| `chart.notes[i].kind` | `uint8_t` | e_chart_kind | all | |
| `chart.notes[i].has_end` | `uint8_t` | 0/1 | route, judge, view | 1 for a roll or balloon that got an end |
| `chart.notes[i].branch` | `uint8_t` | e_chart_branch | route | the branch it is written in; NONE outside |
| `chart.notes[i].gogo` | `uint8_t` | 0/1 | - | inside GOGOSTART..GOGOEND |
| `chart.note_count` | `uint32_t` | notes | tools | |
| `chart.measures` | `const t_chart_measure *` | - | run, view | barlines |
| `chart.measures[i].t_s` | `double` | chart s | run, view | |
| `chart.measures[i].bpm` | `double` | beats/min | view | |
| `chart.measures[i].scroll` | `double` | × | view | |
| `chart.measures[i].m` | `uint32_t` | measure m | run, view | 1-based |
| `chart.measures[i].gogo` | `uint8_t` | 0/1 | view | |
| `chart.measure_count` | `uint32_t` | measures | tools | |
| `chart.groups` | `const t_chart_group *` | - | route, branch, view | branch groups |
| `chart.groups[i].t_s` | `double` | chart s | view | where the branches start |
| `chart.groups[i].end_s` | `double` | chart s | view | where they end |
| `chart.groups[i].decide_s` | `double` | chart s | branch | the measure before: when the branch is chosen |
| `chart.groups[i].section_s` | `double` | chart s | branch | start of what's counted (may be -inf) |
| `chart.groups[i].x` | `double` | % or hits | branch | E from x |
| `chart.groups[i].y` | `double` | % or hits | branch | M from y |
| `chart.groups[i].m` | `uint32_t` | measure m | - | |
| `chart.groups[i].end_m` | `uint32_t` | measure m | - | |
| `chart.groups[i].by_rolls` | `uint8_t` | 0/1 | branch, view | 1: counts drumroll hits; 0: accuracy % |
| `chart.groups[i].first` | `uint8_t` | e_chart_branch | - | the branch written first (its barlines are kept) |
| `chart.groups[i].has_count` | `uint8_t` | 0..3 | route | distinct branches written |
| `chart.groups[i].has` | `uint8_t[3]` | e_chart_branch | route | the branches written, each once, in first-written order |
| `chart.group_count` | `uint32_t` | groups | tools | |
| `chart.offset_s` | `double` | s | run, judge, view | OFFSET: audio time = chart time - offset_s |

## input (writer: input; `input.cmds` also input_push)
| Field | Type | Unit | Readers | Meaning |
|---|---|---|---|---|
| `input.cmds[INPUT_CMD_CAP]` | queue of `t_cmd` | - | input | the inbox; full: drop, `cmds_dropped`++ |
| `input.cmds[i].type` | `uint8_t` | e_cmd_type | input | |
| `input.cmds[i].color` | `uint8_t` | e_input_color | input | CMD_HIT |
| `input.cmds[i].hand` | `uint8_t` | e_input_hand | input | CMD_HIT |
| `input.cmds[i].alternate` | `uint8_t` | 0/1 | input | CMD_START: the key layout lets hands alternate |
| `input.cmds[i].autoplay` | `uint8_t` | 0/1 | input | CMD_START |
| `input.cmds[i].offset_ms` | `int32_t` | ms | input | CMD_START: the player's calibration |
| `input.cmds[i].from` | `uint32_t` | measure m | input | CMD_START: first measure (0 or 1 = start) |
| `input.cmds[i].to` | `uint32_t` | measure m | input | CMD_START: last measure, 0 = to the end |
| `input.cmds[i].speed` | `double` | × | input | CMD_START: practice speed |
| `input.cmds[i].extra_lead_s` | `double` | chart s | input | CMD_START: lead-in on top of play.lead_s (the page swipe) |
| `input.cmds[i].from_s` | `double` | chart s | input | CMD_START: a time span's start (set when to_s > from_s; else measures) |
| `input.cmds[i].to_s` | `double` | chart s | input | CMD_START: the time span's end |
| `input.cmds[i].audio_s` | `double` | audio s | input | CMD_TIME, CMD_HIT: the heard audio position |
| `input.cmds[i].course` | `char[16]` | - | input | CMD_START: course name (`Ura` finds `Edit`) |
| `input.cmds_count` | `uint32_t` | items | input | |
| `input.cmds_dropped` | `uint32_t` | items | tools | never reset |
| `input.hits[INPUT_HIT_CAP]` | queue of `t_input_hit` | - | judge | this tick's key hits; full: drop, `hits_dropped`++ |
| `input.hits[i].audio_s` | `double` | audio s | judge | when the key was pressed (G-008) |
| `input.hits[i].color` | `uint8_t` | e_input_color | judge | |
| `input.hits[i].hand` | `uint8_t` | e_input_hand | judge | |
| `input.hits_count` | `uint32_t` | items | judge | |
| `input.hits_dropped` | `uint32_t` | items | tools | never reset |
| `input.start` | `t_input_start` | - | run | this tick's CMD_START |
| `input.start.course` | `char[16]` | - | run | as in CMD_START |
| `input.start.from` | `uint32_t` | measure m | run | as in CMD_START |
| `input.start.to` | `uint32_t` | measure m | run | as in CMD_START |
| `input.start.speed` | `double` | × | run | as in CMD_START |
| `input.start.offset_ms` | `int32_t` | ms | run | as in CMD_START |
| `input.start.extra_lead_s` | `double` | chart s | run | as in CMD_START |
| `input.start.from_s` | `double` | chart s | run | as in CMD_START |
| `input.start.to_s` | `double` | chart s | run | as in CMD_START |
| `input.start.alternate` | `uint8_t` | 0/1 | run | as in CMD_START |
| `input.start.autoplay` | `uint8_t` | 0/1 | run | as in CMD_START |
| `input.has_start` | `uint8_t` | 0/1 | run | a CMD_START came this tick |
| `input.stop` | `uint8_t` | 0/1 | run | a CMD_STOP came this tick |
| `input.has_now` | `uint8_t` | 0/1 | run | a CMD_TIME came this tick |
| `input.now_audio_s` | `double` | audio s | run | the last CMD_TIME of the tick |

## run (writer: run)
| Field | Type | Unit | Readers | Meaning |
|---|---|---|---|---|
| `run.phase` | `uint8_t` | e_run_phase | all | WAITING until CMD_START, then PLAYING, then OVER |
| `run.started_now` | `uint8_t` | 0/1 | route, view | the run started this tick |
| `run.ended_now` | `uint8_t` | 0/1 | judge, branch, score, view | the run ended this tick |
| `run.forfeit` | `uint8_t` | 0/1 | judge, branch, score, view | ended by CMD_STOP |
| `run.alternate` | `uint8_t` | 0/1 | score, view | slips are counted |
| `run.autoplay` | `uint8_t` | 0/1 | autoplay, view | |
| `run.course` | `uint32_t` | index | all | the course played |
| `run.from` | `uint32_t` | measure m | route, view | >= 1 |
| `run.to` | `uint32_t` | measure m | route, view | 0 = to the end |
| `run.from_s` | `double` | chart s | route, view | the time span's start; 0 with none |
| `run.to_s` | `double` | chart s | route, view | its end; a span is set when to_s > from_s (then it, not from/to, is the range) |
| `run.speed` | `double` | × | route, autoplay, judge, view | practice speed |
| `run.offset_s` | `double` | s | judge | the player's calibration (offset_ms / 1000) |
| `run.start_s` | `double` | chart s | - | chart time at the start (lead-in included) |
| `run.start_audio_s` | `double` | audio s | view | where the engine starts the audio |
| `run.end_s` | `double` | chart s | view | the run's end |
| `run.now_s` | `double` | chart s | all | song time now |
| `run.clear_pct` | `double` | % | score, view | the course's clear line |

## route (writer: route)
Layout: struct of arrays, because judge and score read one field of many notes.

| Field | Type | Unit | Readers | Meaning |
|---|---|---|---|---|
| `route.order[NOTE_CAP]` | `uint32_t` | note | autoplay, judge, branch, view | the notes in play, by time |
| `route.count` | `uint32_t` | notes | autoplay, judge, branch, view | |
| `route.hit_count` | `uint32_t` | notes | score | hit notes in play |
| `route.path[GROUP_CAP]` | `uint8_t` | e_chart_branch | tools | the branch laid in each group |
| `route.hand[NOTE_CAP]` | `uint8_t` | e_input_hand | autoplay, route_read | the hand assigned (R first) |
| `route.free[NOTE_CAP]` | `uint8_t` | 0/1 | score, view | either hand may play it |
| `route.seg[NOTE_CAP]` | `uint32_t` | stretch | route_read | which stretch of alternation |
| `route.flip[NOTE_CAP]` | `uint8_t` | 0/1 | route_read | by stretch: the labels are swapped to the hand used |
| `route.version` | `uint32_t` | lays | autoplay, judge | goes up each time the notes are laid |
| `route.branch_seen` | `uint32_t` | - | route | branch.version at the last lay |

## autoplay (writer: autoplay)
| Field | Type | Unit | Readers | Meaning |
|---|---|---|---|---|
| `autoplay.hits[AUTOPLAY_HIT_CAP]` | queue of `t_autoplay_hit` | - | judge | this tick's hits; full: drop, `hits_dropped`++ |
| `autoplay.hits[i].t_s` | `double` | chart s | judge | |
| `autoplay.hits[i].color` | `uint8_t` | e_input_color | judge | |
| `autoplay.hits[i].hand` | `uint8_t` | e_input_hand | judge | |
| `autoplay.hits_count` | `uint32_t` | items | judge | |
| `autoplay.hits_dropped` | `uint32_t` | items | tools | never reset |
| `autoplay.next` | `uint32_t` | position | autoplay | in route.order: the next hit note to play |
| `autoplay.route_seen` | `uint32_t` | - | autoplay | route.version `next` belongs to |
| `autoplay.mash_note` | `uint32_t` | note | autoplay | the balloon being mashed |
| `autoplay.mashing` | `uint8_t` | 0/1 | autoplay | |
| `autoplay.mash_s` | `double` | chart s | autoplay | the last mash |

## judge (writer: judge)
Layout: struct of arrays, by note.

| Field | Type | Unit | Readers | Meaning |
|---|---|---|---|---|
| `judge.grade[NOTE_CAP]` | `uint8_t` | e_judge_grade | autoplay, branch, view | NONE until judged |
| `judge.key_color[NOTE_CAP]` | `uint8_t` | e_input_color | view | the key that judged it; NONE for a miss |
| `judge.key_hand[NOTE_CAP]` | `uint8_t` | e_input_hand | view | |
| `judge.dt_s[NOTE_CAP]` | `double` | s real | view | early - / late +, for a pressed note |
| `judge.ghost[NOTE_CAP]` | `uint32_t` | presses | view | presses too early to count, before it |
| `judge.roll_hits[NOTE_CAP]` | `uint32_t` | hits | branch, view | hits on a roll or balloon |
| `judge.cursor` | `uint32_t` | position | judge | in route.order: the first unjudged hit note |
| `judge.route_seen` | `uint32_t` | - | judge | route.version the cursor belongs to |
| `judge.judged[JUDGE_JUDGED_CAP]` | queue of `t_judge_judged` | - | route (last tick), score | this tick's judgements; full: misses wait a tick |
| `judge.judged[i].note` | `uint32_t` | note | route, score | |
| `judge.judged[i].grade` | `uint8_t` | e_judge_grade | route, score | |
| `judge.judged[i].pressed` | `uint8_t` | 0/1 | score | a key hit (not a miss) |
| `judge.judged[i].color` | `uint8_t` | e_input_color | score | |
| `judge.judged[i].hand` | `uint8_t` | e_input_hand | route, score | NONE for a miss |
| `judge.judged[i].dt_s` | `double` | s real | score | |
| `judge.judged_count` | `uint32_t` | items | route, score | |
| `judge.drums[JUDGE_DRUM_CAP]` | queue of `t_judge_drum` | - | score, view | this tick's roll hits; full: drop, `drums_dropped`++ |
| `judge.drums[i].note` | `uint32_t` | note | view | |
| `judge.drums[i].hits` | `uint32_t` | hits | view | the note's roll_hits after it |
| `judge.drums[i].popped` | `uint8_t` | 0/1 | view | this hit popped the balloon |
| `judge.drums_count` | `uint32_t` | items | score, view | |
| `judge.drums_dropped` | `uint32_t` | items | tools | never reset |

## branch (writer: branch)
| Field | Type | Unit | Readers | Meaning |
|---|---|---|---|---|
| `branch.want[GROUP_CAP]` | `uint8_t` | e_chart_branch | route, view | decided branch; NONE = not yet, played as N |
| `branch.next` | `uint32_t` | group | branch | the next group to decide |
| `branch.version` | `uint32_t` | changes | route | goes up when a `want` changes |
| `branch.decisions[GROUP_CAP]` | queue of `t_branch_decision` | - | view | this tick's decisions |
| `branch.decisions[i].group` | `uint32_t` | group | view | |
| `branch.decisions[i].want` | `uint8_t` | e_chart_branch | view | |
| `branch.decisions[i].value` | `double` | % or hits | view | what was measured |
| `branch.decisions_count` | `uint32_t` | items | view | |

## score (writer: score)
| Field | Type | Unit | Readers | Meaning |
|---|---|---|---|---|
| `score.good` | `uint32_t` | notes | view | |
| `score.ok` | `uint32_t` | notes | view | |
| `score.bad` | `uint32_t` | notes | view | |
| `score.combo` | `uint32_t` | notes | view | |
| `score.max_combo` | `uint32_t` | notes | view | |
| `score.slips` | `uint32_t` | notes | view | same hand twice in a row |
| `score.checked` | `uint32_t` | notes | view | notes the slip check looked at |
| `score.drum` | `uint32_t` | hits | view | roll and balloon hits |
| `score.total` | `uint32_t` | notes | view | max(1, route.hit_count) |
| `score.points` | `uint32_t` | points | view | the score |
| `score.last_hand` | `uint8_t` | e_input_hand | score | hand of the last judgement; NONE after a miss |
| `score.gauge` | `double` | % | view | 0..100 |
| `score.gauge_shown` | `double` | % | view | gauge snapped to 0.1: shown, saved, and checked against the clear line |
| `score.m_good[MEASURE_CAP]` | `uint32_t` | notes | view | by measure m |
| `score.m_ok[MEASURE_CAP]` | `uint32_t` | notes | view | |
| `score.m_bad[MEASURE_CAP]` | `uint32_t` | notes | view | |
| `score.m_slip[MEASURE_CAP]` | `uint32_t` | notes | view | |
| `score.errs_s[NOTE_CAP]` | `double` | s real | score | dt of every GOOD and OK key hit |
| `score.errs_count` | `uint32_t` | items | view | |
| `score.marks[NOTE_CAP]` | list of `t_score_mark` | - | view | where it went wrong, in order |
| `score.marks[i].t_s` | `double` | chart s | view | the note's time |
| `score.marks[i].slip` | `uint8_t` | 0/1 | view | 0 = BAD, 1 = slip |
| `score.marks_count` | `uint32_t` | items | view | |
| `score.judged[JUDGE_JUDGED_CAP]` | queue of `t_score_judged` | - | view | this tick's judgements with combo and slip |
| `score.judged[i].note` | `uint32_t` | note | view | as in judge.judged |
| `score.judged[i].grade` | `uint8_t` | e_judge_grade | view | as in judge.judged |
| `score.judged[i].pressed` | `uint8_t` | 0/1 | view | as in judge.judged |
| `score.judged[i].color` | `uint8_t` | e_input_color | view | as in judge.judged |
| `score.judged[i].hand` | `uint8_t` | e_input_hand | view | as in judge.judged |
| `score.judged[i].dt_s` | `double` | s real | view | as in judge.judged |
| `score.judged[i].slip` | `uint8_t` | 0/1 | view | |
| `score.judged[i].combo` | `uint32_t` | notes | view | combo after it |
| `score.judged[i].combo_lost` | `uint32_t` | notes | view | the combo a BAD broke |
| `score.judged_count` | `uint32_t` | items | view | |
| `score.final` | `uint8_t` | 0/1 | view | the final figures below are set |
| `score.cleared` | `uint8_t` | 0/1 | view | not forfeit and gauge_shown >= clear_pct |
| `score.mean_s` | `double` | s real | view | mean of errs_s (+ = late) |
| `score.sd_s` | `double` | s real | view | spread of errs_s |
| `score.hist[SCORE_HIST_BINS]` | `uint32_t` | hits | view | errs_s in 40 bins over ± hist_range_s |

## view (writer: view)
| Field | Type | Unit | Readers | Meaning |
|---|---|---|---|---|
| `view.phase` | `uint8_t` | e_run_phase | engine | run.phase |
| `view.forfeit` | `uint8_t` | 0/1 | engine | run.forfeit |
| `view.alternate` | `uint8_t` | 0/1 | engine | run.alternate |
| `view.autoplay` | `uint8_t` | 0/1 | engine | run.autoplay |
| `view.from` | `uint32_t` | measure m | engine | run.from |
| `view.to` | `uint32_t` | measure m | engine | run.to |
| `view.speed` | `double` | × | engine | |
| `view.now_s` | `double` | chart s | engine | song time at this tick |
| `view.chart_offset_s` | `double` | s | engine | chart time = audio time + this |
| `view.start_audio_s` | `double` | audio s | engine | start the audio here |
| `view.course_name` | `char[16]` | - | engine | |
| `view.course_level` | `char[16]` | - | engine | |
| `view.good` | `uint32_t` | notes | engine | score.good |
| `view.ok` | `uint32_t` | notes | engine | score.ok |
| `view.bad` | `uint32_t` | notes | engine | score.bad |
| `view.combo` | `uint32_t` | notes | engine | score.combo |
| `view.max_combo` | `uint32_t` | notes | engine | score.max_combo |
| `view.points` | `uint32_t` | points | engine | score.points |
| `view.gauge` | `double` | % | engine | score.gauge (the fill) |
| `view.gauge_shown` | `double` | % | engine | score.gauge_shown |
| `view.clear_pct` | `double` | % | engine | run.clear_pct |
| `view.slips` | `uint32_t` | notes | engine | score.slips |
| `view.drum` | `uint32_t` | hits | engine | score.drum |
| `view.total` | `uint32_t` | notes | engine | score.total |
| `view.has_measure` | `uint8_t` | 0/1 | engine | a measure has started |
| `view.gogo` | `uint8_t` | 0/1 | engine | the current measure is gogo |
| `view.branch_now` | `uint8_t` | e_chart_branch | engine | branch being played now; NONE outside groups |
| `view.measure_t_s` | `double` | chart s | engine | start of the current measure (skin beat) |
| `view.measure_bpm` | `double` | beats/min | engine | |
| `view.notes[VIEW_NOTE_CAP]` | list of `t_view_note` | - | engine | notes near now, by time; full: drop, `notes_dropped`++ |
| `view.notes[i].t_s` | `double` | chart s | engine | chart note t_s |
| `view.notes[i].end_s` | `double` | chart s | engine | chart note end_s |
| `view.notes[i].bpm` | `double` | beats/min | engine | chart note bpm |
| `view.notes[i].scroll` | `double` | × | engine | chart note scroll |
| `view.notes[i].id` | `uint32_t` | note | engine | course note index |
| `view.notes[i].roll_hits` | `uint32_t` | hits | engine | judge.roll_hits |
| `view.notes[i].count` | `uint32_t` | hits | engine | balloon count |
| `view.notes[i].kind` | `uint8_t` | e_chart_kind | engine |  |
| `view.notes[i].has_end` | `uint8_t` | 0/1 | engine |  |
| `view.notes[i].grade` | `uint8_t` | e_judge_grade | engine | judge.grade |
| `view.notes[i].hand` | `uint8_t` | e_input_hand | engine | the label shown (route_hand_shown); NONE for non-hit notes |
| `view.notes[i].free` | `uint8_t` | 0/1 | engine | route.free: show R/L |
| `view.notes_count` | `uint32_t` | items | engine | |
| `view.notes_dropped` | `uint32_t` | items | engine | this tick |
| `view.bars[VIEW_BAR_CAP]` | list of `t_view_bar` | - | engine | barlines near now |
| `view.bars[i].t_s` | `double` | chart s | engine | measure start |
| `view.bars[i].bpm` | `double` | beats/min | engine |  |
| `view.bars[i].scroll` | `double` | × | engine |  |
| `view.bars_count` | `uint32_t` | items | engine | |
| `view.bars_dropped` | `uint32_t` | items | engine | this tick |
| `view.events[VIEW_EVENT_CAP]` | queue of `t_view_event` | - | engine | this tick's events; full: drop, `events_dropped`++ |
| `view.events[i].type` | `uint8_t` | e_view_event_type | engine | JUDGE, DRUM, BRANCH, OVER |
| `view.events[i].grade` | `uint8_t` | e_judge_grade | engine | JUDGE |
| `view.events[i].kind` | `uint8_t` | e_chart_kind | engine | JUDGE, DRUM |
| `view.events[i].pressed` | `uint8_t` | 0/1 | engine | JUDGE: a key hit, not a miss |
| `view.events[i].color` | `uint8_t` | e_input_color | engine | JUDGE: the key |
| `view.events[i].hand` | `uint8_t` | e_input_hand | engine | JUDGE |
| `view.events[i].slip` | `uint8_t` | 0/1 | engine | JUDGE |
| `view.events[i].popped` | `uint8_t` | 0/1 | engine | DRUM: the balloon popped |
| `view.events[i].branch` | `uint8_t` | e_chart_branch | engine | BRANCH: decided |
| `view.events[i].by_rolls` | `uint8_t` | 0/1 | engine | BRANCH |
| `view.events[i].forfeit` | `uint8_t` | 0/1 | engine | OVER |
| `view.events[i].note` | `uint32_t` | note | engine | JUDGE, DRUM |
| `view.events[i].combo` | `uint32_t` | notes | engine | JUDGE: after it |
| `view.events[i].combo_lost` | `uint32_t` | notes | engine | JUDGE: broken by a BAD |
| `view.events[i].hits` | `uint32_t` | hits | engine | DRUM: roll_hits after it |
| `view.events[i].group` | `uint32_t` | group | engine | BRANCH |
| `view.events[i].t_s` | `double` | chart s | engine | JUDGE, DRUM: the note; BRANCH: decide_s |
| `view.events[i].dt_s` | `double` | s real | engine | JUDGE |
| `view.events[i].value` | `double` | % or hits | engine | BRANCH: measured |
| `view.events[i].x` | `double` | % or hits | engine | BRANCH: E from |
| `view.events[i].y` | `double` | % or hits | engine | BRANCH: M from |
| `view.events_count` | `uint32_t` | items | engine | |
| `view.events_dropped` | `uint32_t` | items | engine | never reset |
| `view.marks[NOTE_CAP]` | list of `t_score_mark` | - | engine | copy of score.marks (song bar) |
| `view.marks[i].t_s` | `double` | chart s | engine | as in score.marks |
| `view.marks[i].slip` | `uint8_t` | 0/1 | engine | as in score.marks |
| `view.marks_count` | `uint32_t` | items | engine | |
| `view.density[VIEW_DENSITY_BINS]` | `double` | notes/s | engine | across the part played, set at the start |
| `view.span0_s` | `double` | chart s | engine | where the song bar starts |
| `view.span1_s` | `double` | chart s | engine | where it ends |
| `view.has_result` | `uint8_t` | 0/1 | engine | `result` is filled |
| `view.result` | `t_view_result` | - | engine | the run record's numbers, set on the tick the run ends |
| `view.result.good` | `uint32_t` | notes | engine | score.good |
| `view.result.ok` | `uint32_t` | notes | engine | score.ok |
| `view.result.bad` | `uint32_t` | notes | engine | score.bad |
| `view.result.total` | `uint32_t` | notes | engine | score.total |
| `view.result.points` | `uint32_t` | points | engine | score.points |
| `view.result.gauge_shown` | `double` | % | engine | score.gauge_shown |
| `view.result.max_combo` | `uint32_t` | notes | engine | score.max_combo |
| `view.result.drum` | `uint32_t` | hits | engine | score.drum |
| `view.result.slips` | `uint32_t` | notes | engine | score.slips |
| `view.result.checked` | `uint32_t` | notes | engine | score.checked |
| `view.result.hits` | `uint32_t` | hits | engine | score.errs_count |
| `view.result.mean_s` | `double` | s real | engine | score.mean_s |
| `view.result.sd_s` | `double` | s real | engine | score.sd_s |
| `view.result.hist[SCORE_HIST_BINS]` | `uint32_t` | hits | engine | score.hist |
| `view.result.cleared` | `uint8_t` | 0/1 | engine | score.cleared |
| `view.result.forfeit` | `uint8_t` | 0/1 | engine | run.forfeit |
| `view.result.clear_pct` | `double` | % | engine | run.clear_pct |
| `view.result.partial` | `uint8_t` | 0/1 | engine | from > 1, to > 0 or speed != 1 |
| `view.result.m_total` | `uint32_t` | measure m | engine | the course's last measure |
| `view.result.m_good[MEASURE_CAP]` | `uint32_t` | notes | engine | score.m_good |
| `view.result.m_ok[MEASURE_CAP]` | `uint32_t` | notes | engine | score.m_ok |
| `view.result.m_bad[MEASURE_CAP]` | `uint32_t` | notes | engine | score.m_bad |
| `view.result.m_slip[MEASURE_CAP]` | `uint32_t` | notes | engine | score.m_slip |
| `view.result.route[GROUP_CAP]` | `uint8_t` | e_chart_branch | engine | branch decided per group (N if none) |
| `view.result.group_count` | `uint32_t` | groups | engine | |
| `view.result.rows[NOTE_CAP]` | list of `t_view_row` | - | engine | every judged hit note, by time (the note log) |
| `view.result.rows[i].t_s` | `double` | chart s | engine | the note |
| `view.result.rows[i].dt_s` | `double` | s real | engine | judge.dt_s (pressed only) |
| `view.result.rows[i].bpm` | `double` | beats/min | engine | the note |
| `view.result.rows[i].measure` | `uint32_t` | measure m | engine | the note |
| `view.result.rows[i].ghost` | `uint32_t` | presses | engine | judge.ghost |
| `view.result.rows[i].kind` | `uint8_t` | e_chart_kind | engine |  |
| `view.result.rows[i].free` | `uint8_t` | 0/1 | engine | route.free |
| `view.result.rows[i].pressed` | `uint8_t` | 0/1 | engine | judge.key_color != NONE |
| `view.result.rows[i].color` | `uint8_t` | e_input_color | engine | judge.key_color |
| `view.result.rows[i].hand` | `uint8_t` | e_input_hand | engine | judge.key_hand |
| `view.result.rows[i].grade` | `uint8_t` | e_judge_grade | engine | judge.grade |
| `view.result.row_count` | `uint32_t` | items | engine | |

Invariants (STATE-10), asserted by each owner:
- `input.cmds_count <= INPUT_CMD_CAP`, `input.hits_count <= INPUT_HIT_CAP`
- `run.course < chart.course_count`, `run.phase < RUN_PHASE_COUNT`
- `route.count <= NOTE_CAP`, `route.hit_count <= route.count`
- `judge.judged_count <= JUDGE_JUDGED_CAP`, `judge.cursor <= route.count`
- `branch.next <= GROUP_CAP`
- `0 <= score.gauge <= 100`, `score.marks_count <= NOTE_CAP`
