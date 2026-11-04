# Mascot notes

Findings from the Don-chan attempts, for designing our own mascot. The mascot is currently
removed from the game; the top-left corner is left free (the song title starts at x = 156).

## What the official Don-chan looks like

Studied from official stills (soundtrack covers: the close-up face in `covers/DON’T CUT` and
`covers/Tenyou no Mai`, the full-body jumping pose in `covers/KUSANAGI`). For looking only;
none of it was copied. Sizes are in head radii (r = 1 is the outer edge of the cream rim).

- **Head:** a round orange-red drum face (about #EA572C) inside a thick cream rim (#F8EDDB,
  rim width about 0.22). One black outline around the whole figure, about 0.06 thick.
- **Body:** a short teal drum body (#3EB6CB, darker underside) under the head, only about 0.4
  tall below the rim. Two stubby cream feet below it.
- **Arms:** fat cream sausages with big round mitten fists (fist wider than the arm). Cartoon
  stretch: raised arms are visibly longer than hanging ones. A raised arm leaves from behind
  the head's rim.
- **Eyes:** plain solid black ovals, no highlights, wide apart (about ±0.43) and above centre.
- **Mouth:** the wide open smile. The top edge dips to a sharp point at the centre with the two
  corners curling up (a bold "ω" turned over); the bottom is one big round curve. Dark red
  fill (#C4381F) with a lighter tongue (#E9593A), thin black outline. Clear gap between the eyes
  and the mouth corners, or the face reads as scowling.
- **Katsu** is the same figure in blue.

## Animation the game could use

The official game animates him per state. What we have to drive it (all in `player.gd`):

- Beat: `beats = (now - cur.t) * cur.bpm / 60` from the current measure `cur`.
- Go-go time: `cur.gogo`. Gauge cleared: `run.stats.gauge >= run.clear`. Combo: `run.stats.combo`.
- Last judgement: `run.judge` = `{grade, at (ms), big, kind, slip}`. No hand in it.

States tried: idle bounce on the beat, strike on each hit, go-go (arms up, bigger hops,
sparkles), cleared, miss (sweat drop, droopy). A skin can also carry its own states: osu!taiko
skins ship a mascot ("pippidon") as frame sequences.

### osu!taiko mascot frames

`taiko_sim/skins/Taiko.osk` contains them (the loader's `_keep` filter in `skin.gd` currently
drops them, since only `taiko-*` images are kept):

| state | frames | when (osu!) |
|---|---|---|
| `pippidonidle0..7` | 8 | normal play |
| `pippidonclear0..6` | 7 | gauge above the clear line |
| `pippidonkiai0..3` | 4 | go-go (kiai) time |
| `pippidonfail0..1` | 2 | failing |

Frames play across the beat (idle: one cycle per beat at the song's BPM), and the canvas is
about 435 × 413. If our mascot is drawn as frames instead, this is the natural layout for it.

## Why my version felt janky (guesses; not diagnosed)

- Too many motions at once: hop, lean, two arms pumping out of phase, hit strikes and jumps, all
  procedural sine waves at different phases. Hand-drawn character animation has few, clear poses.
- No anticipation or follow-through: a hit snapped straight to the pose and straight back.
- Arms as plain straight capsules read as sticks; the squash was a uniform scale about the feet,
  which also distorts the outline.
- The beat is steady while the strikes are not, so the two rhythms fight each other.

## Technical findings

- Do not draw shapes under `draw_set_transform` with a scale: the antialiasing feather scales
  with it and everything goes blurry. Map the points to pixels yourself, or draw to a
  `SubViewport` / use sprites.
- `draw_colored_polygon` is not antialiased. Overdraw an antialiased `draw_polyline` in the same
  colour for a clean edge.
- `draw_multiline_colors` needs one colour per line, not two per line.
- Keep state (arm to strike next, last seen hit) outside the draw call; `static var` works.
- Room in the corner: x 0 to about 150, y 0 to about 190. The lane starts at y = 195 and the
  score is drawn at about y = 205.
- A mascot can be a skin part: add it to `TaikoSkin.PARTS`, to `SkinPage.INFO` and `ORDER`, and
  give `TaikoSkin` a method that delegates to `parts.mascot` like the other parts do. The skin
  page then lists it automatically.
