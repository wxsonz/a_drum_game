class_name SkinPage
extends Control
## The skin page: a live lane with the current skin, and every part of it clickable (lane,
## notes, drum, hit effects, sounds). Pick a part, then a skin for it from the list; hovering
## a choice previews it on the lane. Parts left on "Same as base skin" follow the base skin,
## so any mix is a hybrid skin.

signal done
signal base_picked(value: String)
signal part_picked(part: String, value: String)  ## value "" = same as the base skin
signal load_requested(dir: bool)

const Y := 214.0  ## the preview lane's height on this page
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
const ROW_H := 40.0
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
	var H := size.y
	draw_rect(Rect2(0, 0, W, H), Palette.bg)
	_hits.clear()
	draw_string(font, Vector2(40, 52), "Skin", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Palette.paper)
	draw_string(font, Vector2(40, 78), "Click a part of the lane, or pick one below. Hover a choice to preview it.", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Palette.mist)
	var back := Rect2(W - 130, 28, 100, 36)
	draw_style_box(_box(Palette.plate, Palette.rim, 1), back)
	draw_string(font, Vector2(back.position.x + 24, back.position.y + 24), "Back", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Palette.paper)
	_hits.append([back, "back", ""])
	_draw_lane(W)
	_draw_parts_list()
	_draw_options(W)


func _box(bg: Color, border: Color, width := 0, radius := 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb


func _part_rect(part: String, W: float) -> Rect2:
	match part:
		"drum": return Rect2(Player.DRUM_X - 78, Y - 72, 156, 144)
		"effects": return Rect2(Player.JUDGE_X - 64, Y - 128, 128, 74)
		"notes": return Rect2(Player.JUDGE_X + 66, Y - 52, W - Player.JUDGE_X - 100, 104)
		"lane": return Rect2(0, Y - Player.LANE_H / 2.0 - 6, W, Player.LANE_H + 12)
		"sounds": return Rect2(W - 190, Y - 128, 160, 36)
	return Rect2()


func _draw_lane(W: float) -> void:
	var v := _view
	var now_s := (Time.get_ticks_usec() - _t0) / 1e6
	var now_ms := Time.get_ticks_msec()
	var T := fposmod(now_s, CYCLE)
	_demo_hits(T, now_s, now_ms)
	var top := Y - Player.LANE_H / 2.0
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
	# the clickable parts: hover shows which, the selected one stays outlined
	for part in ["lane", "notes", "effects", "drum", "sounds"]:  # later = on top when they overlap
		_hits.append([_part_rect(part, W), "part", part])
	var sr := _part_rect("sounds", W)
	draw_style_box(_box(Color(Palette.plate, 0.9), Palette.accent if sel == "sounds" else Palette.rim, 2 if sel == "sounds" else 1, 18), sr)
	draw_string(font, sr.position + Vector2(18, 24), "Sounds", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Palette.paper)
	for part in ["lane", "notes", "drum", "effects", "sounds"]:
		var on: bool = sel == part
		var hov: bool = _hover == "part:" + part
		if on or hov:
			var r := _part_rect(part, W)
			if part != "sounds":
				draw_rect(r, Color(Palette.accent, 0.9 if on else 0.55), false, 2.0 if on else 1.5)
			var tag: String = INFO[part][0]
			if part != "sounds":
				var tw := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
				var tr := Rect2(r.position.x, r.position.y - 24, tw + 18, 22)
				if part == "lane":
					tr.position.y = top - 30.0
					tr.position.x = 12
				draw_style_box(_box(Palette.accent, Palette.accent, 0, 6), tr)
				draw_string(font, tr.position + Vector2(9, 16), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Palette.bg)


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


func _draw_parts_list() -> void:
	var x := 40.0
	var y := 346.0
	draw_string(font, Vector2(x, y - 12), "PARTS", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Palette.mist)
	for id in ORDER:
		var r := Rect2(x, y, 360, 52)
		var on: bool = sel == id
		var hov: bool = _hover == "part:" + id
		draw_style_box(_box(Palette.plate_on if on else Palette.plate, Palette.accent if on else Palette.mist if hov else Palette.rim, 2 if on else 1, 12), r)
		draw_string(font, Vector2(x + 16, y + 22), INFO[id][0], HORIZONTAL_ALIGNMENT_LEFT, 330, 16, Palette.paper)
		var cur := _current_text(id)
		var mixed: bool = id != "base" and Settings.get_v("skin_parts").has(id)
		draw_string(font, Vector2(x + 16, y + 43), cur, HORIZONTAL_ALIGNMENT_LEFT, 330, 14, Palette.accent if mixed or id == "base" else Palette.mist)
		_hits.append([r, "part", id])
		y += 58.0


func _draw_options(W: float) -> void:
	var x := 440.0
	var y := 346.0
	draw_string(font, Vector2(x, y - 12), "%s" % INFO[sel][0].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Palette.mist)
	var rows: Array = []  # [label, value, kind]
	if sel != "base":
		rows.append(["Same as base skin", "", "opt"])
	for e in TaikoSkin.available():
		rows.append([e[0], e[1], "opt"])
	if sel == "base":
		rows.append(["Load skin file…", "file", "load"])
		rows.append(["Load skin folder…", "dir", "load"])
	var visible_rows := int((size.y - y - 20.0) / ROW_H)
	_scroll = clampf(_scroll, 0.0, maxf(0.0, rows.size() - visible_rows))
	var cur := _current_value(sel)
	var w := 430.0
	for i in range(int(_scroll), mini(rows.size(), int(_scroll) + visible_rows)):
		var row: Array = rows[i]
		var r := Rect2(x, y + (i - int(_scroll)) * ROW_H, w, ROW_H - 4.0)
		var is_cur: bool = row[2] == "opt" and row[1] == cur
		var hov: bool = _hover == "%s:%s" % [row[2], row[1]]
		draw_style_box(_box(Palette.plate_on if is_cur else Palette.plate, Palette.accent if is_cur else Palette.mist if hov else Palette.rim, 2 if is_cur else 1, 10), r)
		draw_string(font, Vector2(x + 16, r.position.y + 25), row[0], HORIZONTAL_ALIGNMENT_LEFT, w - 70, 16, Palette.paper)
		if is_cur:
			draw_string(font, Vector2(r.end.x - 34, r.position.y + 25), "✓", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Palette.accent)
		_hits.append([r, row[2], row[1]])
	if rows.size() > visible_rows:
		draw_string(font, Vector2(x + w + 10, y + 16), "wheel: more", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Palette.mist)
	# what the part covers, and the sounds test
	var ix := x + w + 40.0
	draw_string(font, Vector2(ix, y + 6), INFO[sel][0], HORIZONTAL_ALIGNMENT_LEFT, size.x - ix - 30, 20, Palette.paper)
	draw_multiline_string(font, Vector2(ix, y + 34), INFO[sel][1], HORIZONTAL_ALIGNMENT_LEFT, size.x - ix - 30, 15, -1, Palette.mist)
	if sel == "sounds":
		var tr := Rect2(ix, y + 120, 180, 40)
		draw_style_box(_box(Palette.plate_on, Palette.accent if _hover == "test:" else Palette.rim, 2, 12), tr)
		draw_string(font, tr.position + Vector2(20, 26), "Test sounds", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Palette.paper)
		_hits.append([tr, "test", ""])
		draw_multiline_string(font, Vector2(ix, y + 190), "The demo plays hit sounds while this part is open.", HORIZONTAL_ALIGNMENT_LEFT, size.x - ix - 30, 13, -1, Color(Palette.mist, 0.8))
