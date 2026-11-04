# DATA.md: data tables (DATA-2)

> One section per file in `data/`. Updated in the same change as the file.
> `data/ratings.json` is not a data table: it's the rating tool's output,
> read by the browser (G-002), and not in git. `chart.tja` is the run's
> chart, passed like a data file (G-004).

## data/judge.csv
- Loaded into: `data.judge`
- Named rows the code uses (DATA-7): `data.row_good`, `data.row_ok`,
  `data.row_bad` (rows `good`, `ok`, `bad`)

| Column | Type | Unit | Range | Meaning |
|---|---|---|---|---|
| name | string | - | good, ok, bad | the grade |
| window_s | double | s of real time | > 0 | a hit within this (abs) gets the grade; `bad` is also how late a note becomes a miss and how early a press is ignored |
| gauge | double | gauge steps | -1..1 | gauge change per note, × 100 / notes in the run |
| accuracy | double | - | 0..1 | what the grade counts for a branch's accuracy |
| points | double | - | >= 0 | score weight; score = points / (good points × notes) × score_max |

## data/course.csv
- Loaded into: `data.course`
- Rows are found by a course's base name (`data_clear_pct`)

| Column | Type | Unit | Range | Meaning |
|---|---|---|---|---|
| name | string | - | unique, ≤ 15 chars | course name as the chart writes it (`Edit` is Ura) |
| clear_pct | double | % of the gauge | 0..100 | the clear line |

## data/play.csv (one row)
- Loaded into: `data.play`

| Column | Type | Unit | Range | Meaning |
|---|---|---|---|---|
| lead_s | double | chart s | >= 0 | lead-in before the first measure played |
| end_pad_s | double | chart s | >= 0 | the run lasts this long after the course's last note (whole song) |
| over_pad_s | double | chart s | >= 0 | the run ends this long after its end |
| break_reset_s | double | s of real time | > 0 | a gap this long makes the next note free (either hand) |
| clear_default_pct | double | % | 0..100 | clear line of a course with no row in course.csv |
| score_max | double | points | > 0 | score of an all-GOOD run, before drumroll points |
| drum_points | double | points | >= 0 | points per roll or balloon hit |
| hist_range_s | double | s of real time | > 0 | the run's timing histogram covers ± this |
| auto_balloon_s | double | s of real time | > 0 | autoplay mashes a balloon this often |
