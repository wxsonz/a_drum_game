# G-007 Speed curves in .tkc; the maker's timing strip and live preview

- Date: 2026-11-05
- Status: accepted (the human, 2026-11-05)

## Decision
- A `scroll` line may be eased (`ease X1 Y1 X2 Y2` or `linear`): the speed
  runs to the next `scroll` line's along a cubic Bézier, by musical length
  (quarter notes). game/CHART_FORMAT.md section 4b fixes the arithmetic so
  the maker and the core give the same bits.
- Each note keeps the speed it gets where it sits (TJA #SCROLL / osu! SV
  behaviour), not "the whole lane speeds up": the human's choice, and it
  keeps TJA/osu! export exact per note. The core already plays per-note
  scroll; only core/chart learns the curve (contract B12).
- The chart maker gets a timing strip under each 8-bar row (tempo, meter,
  go-go band, barlines, sections, the speed curve with keyframes and
  Bézier handles) and a live preview of the play lane as the game draws
  it, at the cursor and while the music plays.
- Copy/paste of bars copies notes only (the human: "the context is supposed
  to be notes only").

## Why
The human wants notes that gradually speed up or slow down, edited by
dragging keyframes and curve handles, and to see the result as the game
shows it without starting a test play.

## Rules affected
G-006 (one more `scroll` form), core/chart CONTRACT B12.
