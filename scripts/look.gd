class_name Look
extends RefCounted
## The built-in look of each lane piece, drawn by the player whenever the skin has nothing for
## a piece, and by the skin page's preview. Everything draws on `ci` at the lane's height Y.

const DRUM_GLOW_MS := 160.0  ## a hit half keeps its colour this long, easing back
const BURST_MS := 260.0
const JUDGE_MS := 520.0  ## how long a judgement stays up
const JUDGE_SIZE := 30
const JUDGE_KANJI := {"good": "良", "ok": "可", "bad": "不可"}  # as the cabinet
const JUDGE_WORD := {"good": "GOOD", "ok": "OK", "bad": "BAD"}  # without a CJK face
const JUDGE_COL := {"good": Color("#ffd34d"), "ok": Color("#e8e8e8"), "bad": Color("#5a7cff")}


## kanji for the judgement and combo: null when no installed font has them
static func load_cjk() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Noto Sans CJK JP", "Noto Sans CJK", "Source Han Sans JP",
		"Yu Gothic", "Meiryo", "MS Gothic", "Hiragino Sans", "sans-serif"])
	f.font_weight = 700
	return f if f.has_char("良".unicode_at(0)) and f.has_char("コ".unicode_at(0)) else null


static func lane(ci: CanvasItem, W: float, Y: float, gogo: bool) -> void:
	var top := Y - Player.LANE_H / 2.0
	UI.fade_v(ci, Rect2(0, top - 26.0, W, 26.0), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.3))  # a soft shadow round the lane
	UI.fade_v(ci, Rect2(0, top + Player.LANE_H, W, 26.0), Color(0, 0, 0, 0.3), Color(0, 0, 0, 0.0))
	ci.draw_rect(Rect2(0, top, W, Player.LANE_H), Color(Palette.gogo if gogo else Palette.plate, 0.9))  # glass: the cover shows faintly through
	ci.draw_rect(Rect2(Player.PANEL_W, top + Player.LANE_H * 0.1, W, Player.LANE_H * 0.8), Color(0, 0, 0, 0.25))  # hit band
	ci.draw_line(Vector2(0, top), Vector2(W, top), Color(1, 1, 1, 0.16), 1.0)
	ci.draw_line(Vector2(0, top + Player.LANE_H), Vector2(W, top + Player.LANE_H), Color(1, 1, 1, 0.16), 1.0)
	if gogo:  # go-go time breathes here, as the lane does on the cabinet
		var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 0.55)
		ci.draw_rect(Rect2(0, top, W, Player.LANE_H), Color(1.0, 0.75, 0.88, 0.04 + 0.05 * pulse))


static func target(ci: CanvasItem, Y: float) -> void:
	ci.draw_arc(Vector2(Player.JUDGE_X, Y), Player.BIG_R, 0, TAU, 64, Palette.rim.lightened(0.15), 2, true)
	ci.draw_arc(Vector2(Player.JUDGE_X, Y), Player.NOTE_R, 0, TAU, 64, Palette.mist, 3, true)


static func bar_left(ci: CanvasItem, Y: float) -> void:
	var top := Y - Player.LANE_H / 2.0
	ci.draw_rect(Rect2(0, top, Player.PANEL_W, Player.LANE_H), Color(Palette.panel, 0.95))
	ci.draw_rect(Rect2(Player.PANEL_W - 3, top, 3, Player.LANE_H), Color(Palette.accent, 0.55))
	ci.draw_line(Vector2(0, top), Vector2(Player.PANEL_W, top), Color(1, 1, 1, 0.16), 1.0)
	ci.draw_line(Vector2(0, top + Player.LANE_H), Vector2(Player.PANEL_W, top + Player.LANE_H), Color(1, 1, 1, 0.16), 1.0)


static func barline(ci: CanvasItem, x: float, Y: float) -> void:
	var top := Y - Player.LANE_H / 2.0
	ci.draw_line(Vector2(x, top), Vector2(x, top + Player.LANE_H), Palette.rim, 2)


## alpha < 1 for a note already judged
static func note(ci: CanvasItem, pos: Vector2, kind: String, alpha := 1.0) -> void:
	var big := kind == "D" or kind == "K"
	var col := Player.C_DON if kind.to_lower() == "d" else Player.C_KA
	col.a = alpha
	var r := Player.BIG_R if big else Player.NOTE_R
	ci.draw_circle(pos, r, col, true, -1, true)
	ci.draw_arc(pos, r, 0, TAU, 48, Color(0.05, 0.06, 0.09, col.a), 3, true)


## roll head to end (drumroll) — the balloon is a plain pink disc
static func roll(ci: CanvasItem, x1: float, x2: float, Y: float, kind: String) -> void:
	var r := Player.BIG_R if kind == "bigroll" else Player.NOTE_R
	var col := Player.C_BALLOON if kind == "balloon" else Player.C_ROLL
	if kind != "balloon":
		ci.draw_rect(Rect2(x1, Y - r, maxf(0, x2 - x1), r * 2), col)
		ci.draw_circle(Vector2(x2, Y), r, col, true, -1, true)
	ci.draw_circle(Vector2(x1, Y), r, col, true, -1, true)


## drum: two halves, each a ring (ka) round a face (don), lit by the pad times in `pads`
## ("Ld", "Rk" ... -> ms). The hit rings out from the head when `rings` is on.
static func drum(ci: CanvasItem, Y: float, pads: Dictionary, t: int, rings: bool, layout := "kddk") -> void:
	var last := 1000000
	var glow := {"k": Player.C_KA.lightened(0.25), "d": Player.C_DON.lightened(0.2)}
	for side in [["L", PI / 2.0, PI * 1.5, layout[0], layout[1]], ["R", -PI / 2.0, PI / 2.0, layout[3], layout[2]]]:
		# the outer part and the inner part: each is a key, lit in the colour that key plays
		var age_o: int = t - pads.get(side[0] + "k", -100000)
		var age_i: int = t - pads.get(side[0] + "d", -100000)
		var ko := 1.0 - Player._ease_out(float(age_o) / DRUM_GLOW_MS)
		var ki := 1.0 - Player._ease_out(float(age_i) / DRUM_GLOW_MS)
		_half_disc(ci, Y, 56, side[1], side[2], Palette.plate.lerp(glow[side[3]], ko))
		_half_disc(ci, Y, 40, side[1], side[2], Palette.paper.lerp(glow[side[4]], ki))
		last = mini(last, mini(age_o, age_i))
	ci.draw_line(Vector2(Player.DRUM_X, Y - 56), Vector2(Player.DRUM_X, Y + 56), Palette.panel, 3)
	if last < DRUM_GLOW_MS + 40 and rings:
		var p := float(last) / (DRUM_GLOW_MS + 40)
		ci.draw_arc(Vector2(Player.DRUM_X, Y), 56.0 + 16.0 * Player._ease_out(p), 0, TAU, 48,
			Color(Palette.paper, 0.5 * (1.0 - p)), 3.0 * (1.0 - p) + 1.0, true)


static func _half_disc(ci: CanvasItem, Y: float, r: float, a0: float, a1: float, col: Color) -> void:
	var pts := PackedVector2Array([Vector2(Player.DRUM_X, Y)])
	for i in 33:
		var a := lerpf(a0, a1, i / 32.0)
		pts.append(Vector2(Player.DRUM_X + cos(a) * r, Y + sin(a) * r))
	ci.draw_colored_polygon(pts, col)
	UI.soften(ci, pts.slice(1), col, false)  # the round edge only (the straight one meets the other half)


## ring at the judge mark on a hit: gold for GOOD, white for OK
static func burst(ci: CanvasItem, Y: float, j: Dictionary, now: int) -> void:
	if j.grade == "bad":
		return
	var p: float = (now - j.at) / BURST_MS
	if p >= 1.0:
		return
	var r0 := Player.BIG_R if j.big else Player.NOTE_R
	var col := Palette.accent if j.grade == "good" else Palette.paper
	col.a = 1.0 - p
	ci.draw_arc(Vector2(Player.JUDGE_X, Y), r0 + 28.0 * (1.0 - (1.0 - p) ** 3), 0, TAU, 64, col, 6.0 * (1.0 - p) + 1.0, true)
	col.a = 0.35 * (1.0 - p)
	ci.draw_circle(Vector2(Player.JUDGE_X, Y), r0, col, true, -1, true)


## The transform a caller has drawn under (the skin page's tiles scale the play screen's pieces
## into them): pieces that set their own transform build on it. Identity everywhere else.
static var outer := Transform2D.IDENTITY


## the judgement word, inside the lane above the judge circle as on the cabinet (the gauge sits
## just above the lane, so anything drawn higher collides with it)
static func judge(ci: CanvasItem, Y: float, j: Dictionary, now: int, font: Font, cjk: Font) -> void:
	var p: float = float(now - j.at) / JUDGE_MS  # 0 at the hit, 1 when it is gone
	if p >= 1.0:
		return
	var grow: float = 1.0 + 0.45 * (1.0 - Player._ease_out(p / 0.18))
	var face: Font = cjk if cjk else font
	var size := JUDGE_SIZE if cjk else 22
	var txt: String = JUDGE_KANJI[j.grade] if cjk else JUDGE_WORD[j.grade]
	var col: Color = JUDGE_COL[j.grade]
	col.a = 1.0 if p < 0.55 else clampf((1.0 - p) / 0.45, 0.0, 1.0)
	var wide := face.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var base := Vector2(Player.JUDGE_X, Y - 32.0 - 6.0 * Player._ease_out(p))
	ci.draw_set_transform_matrix(outer * Transform2D(0.0, Vector2(grow, grow), 0.0, base))
	ci.draw_string_outline(face, Vector2(-wide / 2.0, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0.07, 0.02, 0.06, col.a * 0.85))
	ci.draw_string(face, Vector2(-wide / 2.0, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	ci.draw_set_transform_matrix(outer)
