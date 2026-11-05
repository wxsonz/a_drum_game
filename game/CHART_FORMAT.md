# CHART_FORMAT.md: the taiko chart file (`.tkc`), version 1

> Our own chart format (G-006). One file is one difficulty of one song.
> The chart maker writes it; the core plays it; TJA and osu! `.osu`/`.osz`
> are export (and import) targets. The file name never matters: a file is
> a chart because of its first line, and everything about it is read from
> inside and checked.

## 1. The file
- UTF-8, no byte-order mark. Line ends LF or CRLF.
- **Line 1 is exactly** `taiko-chart 1` (the magic line; `1` is the format
  version). A file whose first line is anything else is not a chart.
- `#` starts a comment to the end of the line, except inside `"..."`.
  Blank lines and comments are ignored. Spaces and tabs separate words;
  runs of them count as one.
- Any error makes the whole file invalid. An error names its line number
  and what is wrong (e.g. `line 14: two notes at 9:2`).

## 2. Header: `key: value`, one per line, before the first other line
| Key | Required | Value |
|---|---|---|
| `id` | yes | 32 lowercase hex digits: a random 128-bit id, made once, never changed (rename, move or edit keep it) |
| `title` | yes | text |
| `artist` | no | text |
| `audio` | yes | the audio file, relative to the chart file's folder |
| `audio-sha256` | yes | 64 lowercase hex digits: SHA-256 of the audio file's bytes |
| `rate` | yes | the audio's sample rate, an integer (e.g. `48000`) |
| `offset` | yes | integer: the **sample** of the audio where bar 1, beat 0 falls (may be negative) |
| `preview` | no | integer sample where the song list's preview starts (default: `offset`) |
| `name` | yes | the difficulty's name, text (e.g. `my Oni`) |
| `kind` | yes | `easy`, `normal`, `hard`, `oni` or `ura` |
| `level` | yes | integer 1..20 |
| `creator` | no | text |
| `source` | yes | `made`, `tja` or `osu`; may be followed by free text (where it came from) |

Unknown keys are errors, except keys that start with `x-` (kept by tools,
ignored by the game). Text values run to the end of the line, trimmed.

## 3. Positions
A position is `BAR:BEAT` or `BAR:BEAT+NUM/DEN`:
- `BAR` 1-based integer; `BEAT` 0-based integer, below the bar's beat
  count (its meter's numerator; a beat is defined in section 4); `NUM/DEN` a fraction of one beat with
  0 < NUM < DEN <= 192, in lowest terms.
- Examples: `1:0` (bar 1, its first beat), `12:2+1/3`, `40:3+3/4`.
- A position is exact (a rational number of beats). Times are worked out
  from positions only when needed; nothing accumulates rounding.

## 4. Timing map (lines anywhere after the header)
| Line | Meaning |
|---|---|
| `tempo POS BPM` | from POS on, BPM quarter notes a minute (decimal, 0.000001..1000000). Required at `1:0`. |
| `meter BAR NUM/DEN` | from bar BAR on, NUM beats of 1/DEN (default `4/4`). Bar starts only. |
| `scroll POS X` | from POS on, scroll speed X (decimal, 0.000001..1000000, default 1) |
| `scroll POS X ease X1 Y1 X2 Y2` / `scroll POS X linear` | a speed curve: from POS the speed runs from X to the **next** `scroll` line's X along a cubic Bézier (section 4b). X1, X2, Y1, Y2 decimals in 0..1; `linear` = `ease 0 0 1 1`. An eased `scroll` with no later `scroll` line is an error. |
| `gogo POS - POS` | go-go time from the first position up to (not including) the second |
| `barline BAR off` / `barline BAR on` | hide / show barlines from bar BAR on (default on; bar starts only). Version 1 checks and keeps it for the maker and the converters; the core does not act on it (its TJA reader ignores `#BARLINEOFF` too) |
| `end BAR` | the chart's last bar (optional): bars run from 1 to BAR, or to the last bar holding a note if that is later. For an outro or silence after the last note, so the run ends where the music does. At most one. |

**A beat** is one note of the bar's meter denominator (a 1/DEN note): bar
`B` has NUM beats. **BPM counts quarter notes**, as in TJA and osu!, so one
beat lasts `(4 / DEN) * 60 / BPM` seconds (a 6/8 bar: six eighth-note
beats, three quarter notes long). The time of a position = `offset / rate`
+ the seconds of everything before it, through the tempo map in order.

## 4b. Speed curves (G-007)
Scroll speed belongs to each note, as in TJA and osu! taiko: a note flies
at the speed it gets where it sits, and keeps it while on screen (notes
may catch up with each other). A step `scroll` line holds its speed until
the next one; an eased one moves it to the next one's speed:
- Its span runs from its POS (`A`, speed `a`) to the next `scroll` line's
  POS (`B`, speed `b`). The **progress** of a position P in the span is
  `p = q(P - A) / q(B - A)`, where `q(...)` is a musical length in quarter
  notes (a bar of `NUM/DEN` is `4 * NUM / DEN` quarter notes): exact, and
  the same whatever the tempo.
  It is worked out as an exact fraction (integers) and turned into a double
  by ONE division of its reduced numerator by its reduced denominator (both
  converted to double first): never as a difference of two doubles, which
  drifts by an ulp with thirds. (A reader may fall back to doubles only when
  a reduced numerator or denominator exceeds 2^53.)
- The curve is the cubic Bézier through (0,0), (X1,Y1), (X2,Y2), (1,1).
  Find `u` with `x(u) = p` by bisection: `lo = 0, hi = 1`, 64 times:
  `m = (lo + hi) / 2`; if `x(m) < p` then `lo = m` else `hi = m`; then
  `u = (lo + hi) / 2`. With `w = 1 - u`:
  `x(u) = 3*w*w*u*X1 + 3*w*u*u*X2 + u*u*u` (and `y(u)` the same with Y1,
  Y2), in doubles, in exactly this order, so every reader gets the same
  bits. The speed at P is `a + (b - a) * y(u)`.
- A note gets the speed at its position (a roll or balloon: at its start).
  A bar's barline gets the speed at the bar's start. At `B` itself the next
  line rules.
- Y1, Y2 in 0..1 keep the speed between `a` and `b` (no overshoot in
  version 1).
- Export: TJA writes a `#SCROLL` before each note (and bar) inside a curve,
  osu! an inherited timing point per note: what each note flies at is kept
  exactly (to the digits written); the curve itself is not (an import gives
  steps).

## 5. Notes
After a line `notes`, one note per line: `POS TYPE [ARGS]`.
| TYPE | Note |
|---|---|
| `d` / `k` | don / ka |
| `D` / `K` | big don / big ka |
| `roll to POS` | drumroll from POS to the second POS |
| `ROLL to POS` | big drumroll |
| `balloon HITS to POS` | balloon popped by HITS hits (integer >= 1), ending at POS |

Two notes at one position, a roll or balloon that ends at or before it
starts, or a note inside a roll or balloon: errors.

## 6. Structure (the maker's; the game plays what it expands to)
- `section LABEL BAR-BAR`: a labelled stretch of bars (`intro`, `drop`...).
  LABEL is one word or `"quoted text"`. Sections may not overlap.
- **Patterns ("blueprints")** come in two forms; NAME is one word or
  `"quoted text"`:
  - Short form: `pattern NAME GRID CELLS...`: a one-grid rhythm. GRID is
    the cell length, `1/N` of a beat (N in 1, 2, 3, 4, 6, 8, 12, 16). CELLS
    are `d k D K .` (`.` = rest), each its own word; `|` may be written
    between cells (its own word) and means nothing.
  - Block form: a line `pattern NAME`, then note lines, then a line `end`.
    Each note line is `OFF TYPE [ARGS]` as in section 5, but OFF (and a
    roll's or balloon's `to OFF`) is a **relative offset in beats from the
    use's position**: `BEATS` or `BEATS+NUM/DEN` (BEATS an integer >= 0;
    NUM/DEN as in section 3), e.g. `0 d`, `1+1/2 k`, `4 roll to 6`,
    `9+1/3 D`, `12 balloon 8 to 14`. Beats are counted forward from the
    use through the bars it crosses, each bar's beats in that bar's own
    meter. A block may span any number of bars and hold any note type.
    Blocks may not contain other `pattern`, `use`, timing or `section`
    lines, and may not nest.
- `use NAME POS [POS...]`: the pattern placed at each POS (its offset 0
  there). Every use is linked: changing the pattern changes them all. A
  use may run past the end of its row, section or bar: it simply continues
  ("spills") as far as it needs.
- The notes a file plays are the `notes` lines plus every use expanded.
  An expanded note that lands on another note, or inside a roll: error.

## 6b. Strictness (decided 2026-11-05; each is an error unless it says OK)
- A header key written twice; two patterns with one name; two timing lines
  of the same kind at one position; `gogo` with its end at or before its
  start, or two `gogo` ranges that overlap; a section with a reversed range
  or an empty label; HITS above 4294967295; `rate` 0 or below; numbers in
  exponent form (`1e2`: plain decimals only).
- After the `notes` line only note lines may follow (timing, `pattern`,
  `use`, `section` lines go before it).
- Text values may be written `"quoted"`; a `#` in a text value starts a
  comment unless the value is quoted.
- The first word of `source` is exactly `made`, `tja` or `osu`.
- Pattern cells are one-character words; `|` is its own word (`d|k`:
  error).
- UTF-8 must be valid (no overlong forms, no surrogates).
- OK: lines may start with blanks; timing, `pattern`, `use` and `section`
  lines may come in any order (a position is checked against the bar's
  meter wherever that is written); a `use` may come before its `pattern`;
  pattern cells may run across a bar line; `notes` may have no lines; a
  note exactly at a roll's or balloon's end.
- Errors name a line: a missing header key names the last header line; a
  missing `tempo` at 1:0 or a missing `notes` line names the file's last
  line. Only the line number and that it is an error are fixed; the words
  after `line N: ` may change (except `two notes at BAR:BEAT...`).

## 6c. Blueprint files (the chart maker's global shelf)
A global blueprint lives in its own file in the editor folder
(`editor/blueprints/`, any file name), not in a chart:
```
taiko-blueprint 1
id:      32 lowercase hex (as a chart's)
name:    verse stream
creator: wxz                 (optional)
pattern
0      d
0+1/2  k
1      roll to 2
end
```
Line 1 is exactly `taiko-blueprint 1`; then the header keys `id`, `name`
(required), `creator` (optional), in the rules of section 2; then exactly
one block in the block form above, its first line `pattern` with no
name. Dropping a global blueprint into a chart copies it into that chart
as a `pattern` block (named by its `name`); from then on it is the
chart's own. The core never reads blueprint files.

## 7. What the game checks when it loads a chart
1. Line 1 is the magic line, and the version is one it reads (1).
2. Every required header key is there and valid (sections 2 to 6).
3. The audio file exists, and its SHA-256 equals `audio-sha256`
   (otherwise: "audio changed since this chart was made": the offset only
   holds for that exact audio).
4. Caps: the core's chart caps (game/FIELDS.md) apply.
A chart that fails is still listed by the browser, with the reason, and
cannot be played.

## 8. To and from other formats (the maker's converters)
- **To TJA:** each bar is written on the smallest grid that holds all its
  notes; `tempo` → `BPM:`/`#BPMCHANGE`, `meter` → `#MEASURE`, `scroll` →
  `#SCROLL`, `gogo` → `#GOGOSTART/#GOGOEND`, `barline` → `#BARLINEOFF/ON`,
  balloons → `BALLOON:` in order, `offset` → `OFFSET:` (seconds), the
  `kind` → the `COURSE:` slot. Exact.
- **To osu! (`.osu`, mode 1):** times rounded to whole ms here only;
  `tempo`/`meter` → uninherited timing points, `scroll` → inherited points,
  `gogo` → kiai, don/ka/big via hit sounds, rolls → sliders, balloons →
  spinners. Several files of one song → one `.osz` with the audio.
- **From TJA:** exact. **From osu!:** each note's ms time is snapped to the
  nearest grid position (snaps of section 6) under its timing point; a
  note further than 2 ms from any snap is reported.

## 9. Example
```
taiko-chart 1
id:           6f1c2a9e0b7d4c3a8e5f9b1d2c4a6e80
title:        1・2・3
artist:       After the Rain
audio:        1・2・3.ogg
audio-sha256: 3b4c...(64 hex)
rate:         48000
offset:       5184             # bar 1 starts at sample 5184 (0.108 s)
preview:      1823616
name:         my Oni
kind:         oni
level:        7
creator:      wxz
source:       made

tempo  1:0   182
meter  1     4/4
gogo   33:0 - 41:0
scroll 17:0  1.5

section intro 1-8
pattern A 1/4  d . d k | d k k .
pattern "verse fill"
0      d
1+1/2  k
3      roll to 4+1/2
end
use A 9:0 12:0 25:0
use "verse fill" 15:2

notes
9:3+1/2  D
18:0     roll to 18:3
20:0     balloon 12 to 21:0
```

## Not in version 1
Branches (Normal/Expert/Master), kusudama, lyrics, per-note scroll beyond
`scroll` lines, video. A TJA with branches imports one branch (the
importer asks which) and says so.
