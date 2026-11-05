class_name SkinPage
extends Control
## The skin page, in the street-print style: a workbench. The live lane lies on a full-width
## sheet of paper as the hero, and every part of it that can wear another skin (lane, notes,
## drum, hit effects, sounds) is a small label pinned beside it, like a parts diagram. Pick a
## part, then a skin for it from the list; hovering a choice previews it on the lane. Parts left
## on "Same as base skin" follow the base skin, so any mix is a hybrid skin.

signal done
signal base_picked(value: String)
signal part_picked(part: String, value: String)  ## value "" = same as the base skin
signal load_requested(dir: bool)

const Y := 250.0  ## the preview lane's centre on this page
const PAPER_TOP := 90.0  ## the bench: a full-width sheet of paper on the ink wall
const PAPER_FOOT := 474.0
const CYCLE := 5.0  ## s, the demo pattern
const SPEED := 500.0  ## px/s, as a 120 BPM song at scroll 1
const PATTERN := [[0.6, "d"], [0.85, "d"], [1.1, "k"], [1.6, "d"], [1.85, "k"], [2.1, "D"], [2.6, "K"], [3.1, "d"], [3.35, "d"]]
const ROLL := [3.7, 4.3]
const INFO := {
	"base": ["Base skin", "Everything comes from this skin unless a part below says otherwise."],
	"lane": ["Lane, left bar, judge mark", "The lane band, the bar at the left and the ring where notes are hit."],
	"notes": ["Notes, rolls, bar lines", "Don, ka, big notes, drumrolls, balloons and the measure lines."],
	"drum": ["Drum", "The drum at the left, and how its halves light up as you hit."],
	"effects": ["Hit explosion, judgement", "The flash at the judge mark and the GREAT / GOOD word."],
	"sounds": ["Sounds", "Hit sounds: don, ka, big notes and combo."],
}
const ORDER := ["base", "lane", "notes", "drum", "effects", "sounds"]
const SHORT := {"base": "BASE", "lane": "LANE", "notes": "NOTES", "drum": "DRUM", "effects": "EFFECTS", "sounds": "SOUNDS"}
const ROW_H := 30.0
const NONE := "<none>"  ## _hover_opt when no option is hovered ("" is a real value: same as base)

var base_value := "builtin"  ## set by main
var sel := "base"
var font: Font
var cjk: Font
var _view: TaikoSkin  ## what the lane shows
var _cache := {}  ## skin value -> TaikoSkin opened once
var _attached := {}  ## value -> true once its sounds are on this node
var _hits: Array = []  ## [Rect2, kind, value] from the last draw
var _hover := ""
var _hover_opt := ""  ## option value under the mouse; NONE when not over one
var _scroll := 0.0
var _t0 := 0
var _prev := 0.0
var _pads := {}
var _judge = null
var _hand := 0
var _click := AudioStreamPlayer.new()


func _ready() -> void:
	font = ThemeDB.fallback_font
	cjk = Look.load_cjk()
	_hover_opt = NONE
	var vp := get_viewport()
	size = vp.get_visible_rect().size
	vp.size_changed.connect(func(): size = vp.get_visible_rect().size)
	_click.bus = "Drum"
	add_child(_click)


func open() -> void:
	visible = true
	_t0 = Time.get_ticks_usec()
	_prev = 0.0
	_scroll = 0.0
	refresh()


## after the skin settings changed: rebuild what the lane shows
func refresh() -> void:
	_view = _compose(base_value, Settings.get_v("skin_parts"))


func _opened(value: String) -> TaikoSkin:
	if not _cache.has(value):
		_cache[value] = TaikoSkin.open(value)
	return _cache[value]


func _compose(base: String, picks: Dictionary) -> TaikoSkin:
	var s := _opened(base).shell()
	for part in picks:
		var v: String = picks[part]
		if v != "" and v != base:
			s.parts[part] = _opened(v)
	return s


func _label_of(value: String) -> String:
	for e in TaikoSkin.available():
		if e[1] == value:
			return e[0]
	return value.get_file().get_basename()


## the skin shown for `part` now, as text
func _current_text(part: String) -> String:
	if part == "base":
		return _label_of(base_value)
	var v: String = str(Settings.get_v("skin_parts").get(part, ""))
	return _label_of(v) if v != "" else "Same as base"


func _current_value(part: String) -> String:
	return base_value if part == "base" else str(Settings.get_v("skin_parts").get(part, ""))


# ---------- input ----------

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_ESCAPE:
			visible = false
			done.emit()
		KEY_UP, KEY_LEFT:
			sel = ORDER[posmod(ORDER.find(sel) - 1, ORDER.size())]
			_scroll = 0.0
		KEY_DOWN, KEY_RIGHT, KEY_TAB:
			sel = ORDER[posmod(ORDER.find(sel) + 1, ORDER.size())]
			_scroll = 0.0
		_:
			return
	get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h = _hit_at(event.position)
		var was := _hover + _hover_opt
		_hover = ""
		_hover_opt = NONE
		if h != null:
			_hover = "%s:%s" % [h[1], h[2]]
			if h[1] == "opt":
				_hover_opt = h[2]
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h else Control.CURSOR_ARROW
		if was != _hover + _hover_opt:
			_hover_changed()
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_scroll = maxf(0.0, _scroll - 1.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				_scroll += 1.0
			MOUSE_BUTTON_LEFT:
				var h = _hit_at(event.position)
				if h != null:
					_clicked(h)
		accept_event()


func _hit_at(pos: Vector2):
	for i in range(_hits.size() - 1, -1, -1):  # last drawn = on top
		if _hits[i][0].has_point(pos):
			return _hits[i]
	return null


func _clicked(h: Array) -> void:
	match h[1]:
		"part":
			sel = h[2]
			_scroll = 0.0
		"opt":
			if sel == "base":
				base_picked.emit(h[2])
			else:
				part_picked.emit(sel, h[2])
		"load":
			load_requested.emit(h[2] == "dir")
		"test":
			_test_sounds()
		"back":
			visible = false
			done.emit()


## hovering a choice shows it on the lane (and plays it, for sounds)
func _hover_changed() -> void:
	var picks: Dictionary = Settings.get_v("skin_parts").duplicate()
	var base := base_value
	if _hover_opt != NONE:
		if sel == "base":
			base = _hover_opt
		elif _hover_opt == "":
			picks.erase(sel)
		else:
			picks[sel] = _hover_opt
		if sel == "sounds":
			_hear(_hover_opt if _hover_opt != "" else base_value, "d")
	_view = _compose(base, picks)


# ---------- sounds ----------

func _hear(value: String, what: String) -> void:
	var s := _opened(value)
	if not _attached.has(value):
		_attached[value] = true
		s.attach(self)
	if not s.play(what):  # nothing in that skin: the built-in sound
		_click.stream = Sounds.drum("d" if what.ends_with("d") else "k")
		_click.play()


func _sound_value() -> String:
	var v: String = str(Settings.get_v("skin_parts").get("sounds", ""))
	return v if v != "" else base_value


func _test_sounds() -> void:
	var value := _sound_value() if _hover_opt == NONE else (_hover_opt if _hover_opt != "" else base_value)
	for k in [["d", 0.0], ["k", 0.22], ["bigd", 0.5], ["bigk", 0.8]]:
		get_tree().create_timer(k[1]).timeout.connect(func(): _hear(value, k[0]))


# ---------- drawing ----------

func _process(_delta: float) -> void:
	if visible and Settings.render_due:
		queue_redraw()


func _draw() -> void:
	if _view == null:
		return
	var W := size.x
	draw_rect(Rect2(0, 0, W, size.y), Palette.PRINT_INK)
	_hits.clear()
	UI.text(self, "SKINS", Vector2(40, 40), UI.LABEL, Color(Palette.PRINT_PAPER, 0.8), UI.CAPS)
	UI.text(self, "Click a part of the lane, or pick one below. Hover a choice to preview it.", Vector2(40, 64), UI.SMALL, Color(Palette.PRINT_GREY, 0.85))
	_back_chip(W)
	_draw_lane(W)
	_draw_parts_list()
	_draw_options(W)


## an interactive chip: paper on the ink wall, ink text; hover lights it up
func _chip(r: Rect2, label: String, hot: bool) -> void:
	var pts := UI.cut_panel_pts(r)
	UI.fill(self, pts, Palette.PRINT_STOCK if hot else Color(Palette.PRINT_STOCK, 0.22))
	UI.outline(self, pts, Color(Palette.PRINT_PAPER, 0.55 if hot else 0.3))
	UI.text(self, label, Vector2(r.position.x + 22.0, r.position.y + 25.0), UI.SMALL, Palette.PRINT_INK if hot else Palette.PRINT_PAPER, UI.CAPS)


func _back_chip(W: float) -> void:
	var r := Rect2(W - 150.0, 20.0, 116.0, 38.0)
	_chip(r, "BACK", _hover == "back:")
	_hits.append([r, "back", ""])


func _part_rect(part: String, W: float) -> Rect2:
	match part:
		"drum": return Rect2(Player.DRUM_X - 78, Y - 72, 156, 144)
		"effects": return Rect2(Player.JUDGE_X - 64, Y - 128, 128, 74)
		"notes": return Rect2(Player.JUDGE_X + 66, Y - 52, W - Player.JUDGE_X - 100, 104)
		"lane": return Rect2(0, Y - Player.LANE_H / 2.0 - 6, W, Player.LANE_H + 12)
	return Rect2()  # "sounds" has no region on the lane: its pinned label is its hit zone


## the parts-diagram feedback on the lane itself: a thin ink outline with a paper halo under it,
## so it reads on any skin's lane band (dark or light); a touch heavier when the part is the
## selection. Two polylines a frame at most, and only for the hovered or selected part.
func _part_outline(part: String, _W: float) -> void:
	var on: bool = sel == part
	if not on and _hover != "part:" + part:
		return
	var pts := UI.cut_panel_pts(_part_rect(part, _W))
	UI.outline(self, pts, Color(Palette.PRINT_STOCK, 0.9), 3.0 if on else 2.4)
	UI.outline(self, pts, Color(Palette.PRINT_INK, 0.95 if on else 0.6), 1.8 if on else 1.2)


## one pinned label of the parts diagram: small capitals, a leader line from the label's edge to
## a dot on the part itself (dot = ZERO for a part with nothing drawn: no line)
func _diagram_label(part: String, tp: Vector2, dot: Vector2) -> void:
	var ink := Palette.PRINT_INK
	var label: String = SHORT[part]
	var on := sel == part
	var hov := _hover == "part:" + part
	var tw := UI.tw(label, UI.LABEL, UI.CAPS)
	if dot != Vector2.ZERO:
		var start := Vector2(tp.x + tw / 2.0, tp.y + (8.0 if dot.y > tp.y else -14.0))
		draw_line(start, dot, Color(ink, 0.5 if on or hov else 0.28), 1.2, true)
		draw_circle(dot, 4.2, Palette.PRINT_STOCK)  # a paper halo: the dot reads on the dark lane too
		draw_circle(dot, 2.6, Color(ink, 0.9))
	var r := Rect2(tp.x - 10.0, tp.y - 14.0, tw + 20.0, 22.0)
	if on:
		UI.fill(self, UI.cut_panel_pts(r), ink)
		UI.text(self, label, tp, UI.LABEL, Palette.PRINT_STOCK, UI.CAPS)
	else:
		if hov:
			UI.outline(self, UI.cut_panel_pts(r), Color(ink, 0.65))
		UI.text(self, label, tp, UI.LABEL, Color(ink, 0.95 if hov else 0.62), UI.CAPS)
	_hits.append([r, "part", part])


func _draw_lane(W: float) -> void:
	var v := _view
	var now_s := (Time.get_ticks_usec() - _t0) / 1e6
	var now_ms := Time.get_ticks_msec()
	var T := fposmod(now_s, CYCLE)
	_demo_hits(T, now_s, now_ms)
	var top := Y - Player.LANE_H / 2.0
	var foot := Y + Player.LANE_H / 2.0
	# the bench: paper across the wall, its top edge on the shared slant, its shadow under it
	var pts := UI.slab_pts(0.0, PAPER_TOP, W, PAPER_FOOT, UI.SLANT * (PAPER_FOOT - PAPER_TOP))
	UI.fill(self, UI.moved(pts, UI.POSTER_SHADOW), Color(0, 0, 0, 0.5))
	UI.fill(self, pts, Palette.PRINT_STOCK)
	# printed dots bleeding from the sheet's cut corner, fading along the top edge: the band's
	# left edge lies on the sheet's own slanted cut. Constant shape = one baked texture, one
	# textured polygon a frame (the ink band below is the same: one baked screen + one fill).
	var lean := UI.SLANT * (PAPER_FOOT - PAPER_TOP)
	UI.halftone_in(self, UI.slant_pts(lean, lean + 280.0, PAPER_TOP, PAPER_TOP + 48.0), 10.0, 4.5,
		Vector3(0.9 + 0.0032 * lean + 0.004 * PAPER_TOP, -0.0032, -0.004), Color(Palette.PRINT_INK, 0.9))
	UI.text(self, "SKIN", Vector2(92.0, 410.0), 28, Palette.PRINT_INK, UI.BOLD)
	if not v.lane(self, W, Y, false):
		Look.lane(self, W, Y, false)
	if not v.target(self, Player.JUDGE_X, Y, false):
		Look.target(self, Y)
	if _judge and Settings.get_v("fx_explosion"):
		v.explosion(self, Player.JUDGE_X, Y, _judge, now_ms)
	for k in 2:  # this cycle and the next, so the pattern never runs dry
		var base_t := -T + k * CYCLE
		for bar in [0.0, CYCLE / 2.0]:
			var x: float = Player.JUDGE_X + (base_t + bar) * SPEED
			if x > Player.JUDGE_X - 40 and x < W and not v.barline(self, x, top, Player.LANE_H):
				Look.barline(self, x, Y)
		var rx1: float = Player.JUDGE_X + (base_t + ROLL[0]) * SPEED
		var rx2: float = Player.JUDGE_X + (base_t + ROLL[1]) * SPEED
		if rx2 > Player.JUDGE_X - 40 and rx1 < W:
			if not v.roll(self, maxf(rx1, Player.JUDGE_X), rx2, Y, "roll", 0):
				Look.roll(self, maxf(rx1, Player.JUDGE_X), rx2, Y, "roll")
		for n in PATTERN:
			var x: float = Player.JUDGE_X + (base_t + n[0]) * SPEED
			if x < Player.JUDGE_X - 40 or x > W + 60:
				continue
			if not v.note(self, Vector2(x, Y), n[1], 0):
				Look.note(self, Vector2(x, Y), n[1])
	if not v.bar_left(self, Y):
		Look.bar_left(self, Y)
	if not v.drum(self, Y, _pads, now_ms):
		Look.drum(self, Y, _pads, now_ms, Settings.get_v("fx_rings"))
	if _judge:
		if Settings.get_v("fx_explosion") and v.kind_of("effects") != "argon":
			Look.burst(self, Y, _judge, now_ms)
		if Settings.get_v("fx_judge") and not v.judge(self, font, Player.JUDGE_X, Y, _judge, now_ms):
			Look.judge(self, Y, _judge, now_ms, font, cjk)
	# the clickable parts: the regions over the drawing (outlined when hovered or selected),
	# then the labels pinned beside them
	for part in ["lane", "notes", "effects", "drum"]:  # later = on top when they overlap
		_hits.append([_part_rect(part, W), "part", part])
		_part_outline(part, W)
	_diagram_label("drum", Vector2(Player.DRUM_X - 108.0, top - 22.0), Vector2(Player.DRUM_X - 33.0, Y - 38.0))
	_diagram_label("effects", Vector2(Player.JUDGE_X + 88.0, top - 22.0), Vector2(Player.JUDGE_X, Y - 56.0))
	_diagram_label("lane", Vector2(Player.DRUM_X + 176.0, foot + 44.0), Vector2(Player.DRUM_X + 140.0, foot + 6.0))
	_diagram_label("notes", Vector2(W * 0.5, foot + 44.0), Vector2(W * 0.5 - 34.0, foot + 6.0))
	_diagram_label("sounds", Vector2(W - 262.0, foot + 44.0), Vector2.ZERO)
	# the ink band along the sheet's foot
	UI.ink_band(self, Rect2(0.0, PAPER_FOOT - 24.0, W, 24.0), Palette.PRINT_INK)


## the demo plays itself: each note that reaches the judge mark is "hit" on alternating hands
func _demo_hits(T: float, now_s: float, now_ms: int) -> void:
	var cur := T
	var prev := _prev
	_prev = T
	if cur < prev:  # the cycle wrapped
		prev = -0.001
	for n in PATTERN:
		if n[0] > prev and n[0] <= cur:
			var kind: String = n[1]
			var color := kind.to_lower()
			_hand += 1
			_pads[("R" if _hand % 2 == 0 else "L") + color] = now_ms
			_judge = {"grade": "good", "slip": false, "at": now_ms, "big": kind == "D" or kind == "K", "kind": kind}
			if sel == "sounds" and _hover_opt == NONE:
				_hear(_sound_value(), "bigd" if kind == "D" else "bigk" if kind == "K" else color)


func _row(r: Rect2, on: bool, hov: bool) -> void:
	# a cut paper strip on the wall: filled only when it is the selection (or hovered, faintly)
	if not on and not hov:
		return
	var pts := UI.cut_panel_pts(r)
	if on:
		UI.fill(self, pts, Palette.PRINT_STOCK)
	else:
		UI.fill(self, pts, Color(Palette.PRINT_STOCK, 0.1))


func _draw_parts_list() -> void:
	var x := 40.0
	var y := 512.0
	var w := 360.0
	UI.text(self, "PARTS", Vector2(x, y - 12.0), UI.LABEL, Color(Palette.PRINT_GREY, 0.9), UI.CAPS)
	for id in ORDER:
		var r := Rect2(x, y, w, ROW_H - 2.0)
		var on: bool = sel == id
		var hov: bool = _hover == "part:" + id
		_row(r, on, hov)
		var mixed: bool = id != "base" and Settings.get_v("skin_parts").has(id)
		UI.text(self, UI.fit(INFO[id][0], 200.0, UI.SMALL), Vector2(x + 14.0, y + 19.0), UI.SMALL,
			Palette.PRINT_INK if on else Color(Palette.PRINT_PAPER, 0.9 if hov else 0.75))
		UI.text(self, UI.fit(_current_text(id), 136.0, UI.LABEL, UI.CAPS), Vector2(x + w - 14.0, y + 19.0), UI.LABEL,
			Color(Palette.PRINT_INK, 0.7) if on else (Palette.PRINT_PAPER if mixed else Color(Palette.PRINT_GREY, 0.8)),
			UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		_hits.append([r, "part", id])
		y += ROW_H


func _draw_options(W: float) -> void:
	var x := 440.0
	var y := 512.0
	var w := 380.0
	UI.text(self, INFO[sel][0].to_upper(), Vector2(x, y - 12.0), UI.LABEL, Color(Palette.PRINT_GREY, 0.9), UI.CAPS)
	var rows: Array = []  # [label, value, kind]
	if sel != "base":
		rows.append(["Same as base skin", "", "opt"])
	for e in TaikoSkin.available():
		rows.append([e[0], e[1], "opt"])
	if sel == "base":
		rows.append(["Load skin file…", "file", "load"])
		rows.append(["Load skin folder…", "dir", "load"])
	var visible_rows := int((size.y - y - 16.0) / ROW_H)
	_scroll = clampf(_scroll, 0.0, maxf(0.0, rows.size() - visible_rows))
	var cur := _current_value(sel)
	for i in range(int(_scroll), mini(rows.size(), int(_scroll) + visible_rows)):
		var row: Array = rows[i]
		var r := Rect2(x, y + (i - int(_scroll)) * ROW_H, w, ROW_H - 2.0)
		var is_cur: bool = row[2] == "opt" and row[1] == cur
		var hov: bool = _hover == "%s:%s" % [row[2], row[1]]
		_row(r, is_cur, hov)
		var tcol := Palette.PRINT_INK if is_cur else (Color(Palette.PRINT_GREY, 0.9) if row[2] == "load" else Color(Palette.PRINT_PAPER, 0.9 if hov else 0.7))
		UI.text(self, UI.fit(row[0], w - 60.0, UI.SMALL), Vector2(x + 14.0, r.position.y + 19.0), UI.SMALL, tcol)
		if is_cur:
			UI.icon(self, "check", Vector2(r.end.x - 26.0, r.position.y + 13.0), 12.0, Palette.PRINT_INK)
		_hits.append([r, row[2], row[1]])
	if rows.size() > visible_rows:
		UI.text(self, "WHEEL: MORE", Vector2(x, y + visible_rows * ROW_H + 12.0), UI.LABEL, Color(Palette.PRINT_GREY, 0.8), UI.CAPS)
	# what the part covers, and the sounds test
	var ix := x + w + 40.0
	var dw := W - ix - 40.0
	UI.text(self, INFO[sel][0], Vector2(ix, y + 16.0), UI.SMALL, Palette.PRINT_PAPER)
	var lines := UI.wrap(INFO[sel][1], dw, UI.SMALL)
	for i in lines.size():
		UI.text(self, lines[i], Vector2(ix, y + 42.0 + i * 20.0), UI.SMALL, Color(Palette.PRINT_GREY, 0.95))
	if sel == "sounds":
		var tr := Rect2(ix, y + 130.0, 190.0, 38.0)
		_chip(tr, "TEST SOUNDS", _hover == "test:")
		_hits.append([tr, "test", ""])
		UI.text(self, "The demo plays hit sounds while this part is open.", Vector2(ix, y + 196.0), UI.LABEL, Color(Palette.PRINT_GREY, 0.8))
