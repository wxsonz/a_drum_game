class_name SettingsPage
extends Control
## Settings (F4 in the song list): one long page that scrolls. An index of the sections on the left
## shows where you are and jumps to a section when clicked. Each row is a setting with its own control
## right there: a slider, a switch, choices, a button. Everything is saved as you change it. Shapes are
## plain rectangles for now (a look of its own comes later).
##
##   Timing   offset, scroll speed (with a moving preview lane), calibration
##   Keys     what each drum key plays (kddk, kkdd...) and which keys they are
##   Sound    volumes, with a test hit (the mouse wheel sets them anywhere, too)
##   Look     colour theme, skin, what is drawn while you play
##   System   smoothness, fullscreen, the page swipe, the performance overlay
##   Songs    the folders the songs are in (G-011): add one, forget one
##
## Practice is its own page now (PRACTICE by PLAY in the song list).
## Keys: up/down row, left/right change (Shift = coarse), Enter / Space switch or press, Tab / Shift+Tab
## or PgUp / PgDn section, Esc / F4 back (main.gd). Mouse: click, drag a slider, wheel scrolls the page.

signal calibrate
signal open_skin_page
signal skin_chosen(value: String)
signal load_skin(dir: bool)
signal stats_changed(on: bool)
signal fullscreen_changed
signal add_song_folder  ## main opens the folder picker

const INDEX_X := 40.0  ## the section index
const INDEX_W := 200.0
const BODY_X := 280.0  ## the rows' column
const BODY_TOP := 96.0
const LABEL_W := 380.0  ## a row's label and hint; its control is to the right of it
const CTRL_W := 520.0
const ROW_H := 58.0
const HEAD_H := 64.0  ## a section's title
const BPM := 120.0  ## the preview's song: the play lane's speed at scroll 1x is 500 px/s

var browser: Browser
var practice_from := 1  ## kept for main's _practice_opts: the song list plays a whole song now
var practice_to := 0
var skin_value := "builtin"  ## the base skin in use (main keeps it up to date)
var row := 0  ## the focused row (an index into _rows())
var _cats: Array = []
var _skins: Array = []
var _custom := {"bh": 0.7, "bs": 0.6, "ah": 0.12, "as": 0.8}  ## the "custom" theme as hue / saturation sliders
var _custom_rates := false  ## Smoothness on Custom: the render and loop rates show
var _hits: Array = []  ## [Rect2, kind, row, arg] in page px, from the last draw
var _hover := ""
var _drag := -1  ## the slider row being dragged
var _sy := 0.0  ## the page's scroll (eased) and where it is going
var _sy_t := 0.0
var _open_t := 0.0
var _test_at := 0.0
var _tests: Dictionary = {}
var _key_slot := 0
var _capture := -1  ## the drum key waiting for its new key, -1 none
var _layout := {}  ## from _measure(): row tops, section tops, the page's height


func _ready() -> void:
	var vp := get_viewport()
	size = vp.get_visible_rect().size
	vp.size_changed.connect(func(): size = vp.get_visible_rect().size)
	mouse_filter = Control.MOUSE_FILTER_STOP
	for color in ["d", "k"]:
		var p := AudioStreamPlayer.new()
		p.stream = Sounds.drum(color)
		p.bus = "Drum"
		add_child(p)
		_tests[color] = p
	_build()
	Settings.song_folders_changed.connect(_on_folders_changed)


func open(_cover) -> void:
	refresh_skins()
	_custom_from_palette()
	_custom_rates = _smooth() == "custom"
	_open_t = 0.0
	_sy = 0.0
	_sy_t = 0.0
	_drag = -1
	_capture = -1
	row = _first_focusable(0, 1)
	visible = true


func refresh_skins() -> void:
	_skins = TaikoSkin.available()


# ---------- what there is ----------

func _slider(label: String, hint: String, lo: float, hi: float, step: float, getter: Callable, setter: Callable, fmt: Callable, opts := {}) -> Dictionary:
	var d := {"t": "slider", "label": label, "hint": hint, "lo": lo, "hi": hi, "step": step, "read": getter, "write": setter, "fmt": fmt}
	d.merge(opts)
	return d


func _toggle(label: String, hint: String, key: String, after := Callable()) -> Dictionary:
	var setter := func(on):
		Settings.set_v(key, on)
		if after.is_valid():
			after.call(on)
	return {"t": "toggle", "label": label, "hint": hint, "read": func(): return bool(Settings.get_v(key)), "write": setter}


func _choice(label: String, hint: String, items: Callable, getter: Callable, setter: Callable, opts := {}) -> Dictionary:
	var d := {"t": "choice", "label": label, "hint": hint, "items": items, "read": getter, "write": setter}
	d.merge(opts)
	return d


func _action(label: String, hint: String, button: String, fn: Callable) -> Dictionary:
	return {"t": "action", "label": label, "hint": hint, "button": button, "fn": fn}


func _note(text: String, when := Callable()) -> Dictionary:
	return {"t": "note", "text": text, "when": when}


func _build() -> void:
	var is_custom := func(): return Palette.theme_name == "Custom"
	var volume := func(key: String, label: String, hint: String):
		var setter := func(v): Settings.set_v(key, int(v))
		return _slider(label, hint, 0, 100, 1, func(): return float(Settings.get_v(key)), setter, func(v): return "%d" % v, {"test": true})
	var custom := func(key: String, label: String, track: Callable):
		var setter := func(v):
			_custom[key] = v
			_apply_custom()
		return _slider(label, "", 0.0, 1.0, 0.01, func(): return _custom[key], setter, func(v): return "%d%%" % roundi(v * 100.0), {"track": track, "when": is_custom})
	var fps_items := [["Screen", 0], ["60", 60], ["120", 120], ["144", 144], ["240", 240], ["360", 360], ["Unlimited", -1]]
	var loop_items := [["Auto", -1], ["500", 500], ["1000", 1000], ["2000", 2000], ["Unlimited", 0]]
	var rates := func(): return _custom_rates
	_cats = [
		{"name": "Timing", "rows": [
			_slider("Offset", "Positive: you hit late, so notes are judged later", -300, 300, 1,
				func(): return float(Settings.get_v("offset_ms")), func(v): Settings.set_v("offset_ms", int(v)), func(v): return "%+d ms" % v),
			_slider("Audio delay", "The sound system's delay: the notes wait for it, so they meet the music", 0, 300, 1,
				func(): return float(Settings.get_v("audio_delay_ms")), func(v): Settings.set_v("audio_delay_ms", int(v)), func(v): return "%d ms" % v),
			_slider("Scroll speed", "How quickly notes travel to the judge mark", 0.5, 4.0, 0.1,
				func(): return float(Settings.get_v("scroll")), func(v): Settings.set_v("scroll", v), func(v): return "%.1f×" % v),
			{"t": "preview", "label": "Preview", "hint": "The notes at the scroll speed you set"},
			_action("Calibration", "Tap along to a click; the game works out your offset (F2)", "CALIBRATE", func(): calibrate.emit()),
		]},
		{"name": "Keys", "rows": [
			{"t": "layouts", "label": "Layout", "hint": "Left to right, what each key plays. Each layout keeps its own scores"},
			{"t": "keys", "label": "Your keys", "hint": "Click one (or Enter), then press its new key"},
			_action("Reset keys", "Back to D F J K", "USE D F J K", func(): Settings.set_v("keys", [KEY_D, KEY_F, KEY_J, KEY_K])),
			_note("kkdd and ddkk have one colour per hand, so the colour decides the hand: hand labels and same-hand slips are off on those."),
		]},
		{"name": "Sound", "rows": [
			volume.call("vol_master", "Master", "Everything"),
			volume.call("vol_song", "Song", "The music"),
			volume.call("vol_drum", "Effects", "Your hits and the skin's sounds"),
			_action("Test", "Don, then ka, at the effects volume", "PLAY TEST", func(): _test(true)),
			_note("The mouse wheel sets these anywhere it isn't scrolling something."),
		]},
		{"name": "Look", "rows": [
			{"t": "themes", "label": "Colour theme", "hint": "Presets, or Custom to pick the colours"},
			custom.call("bh", "Background hue", func(f): return Color.from_hsv(f, 0.8, 0.5)),
			custom.call("bs", "Background tint", func(f): return Color.from_hsv(_custom.bh, f, 0.4)),
			custom.call("ah", "Accent hue", func(f): return Color.from_hsv(f, 0.85, 1.0)),
			custom.call("as", "Accent strength", func(f): return Color.from_hsv(_custom.ah, f, 1.0)),
			_choice("Skin", "How the lane, notes, drum and effects look", func(): return _skins, func(): return skin_value, func(v): skin_chosen.emit(v)),
			_action("Skin page", "Mix skins, load your own, hit effects (S)", "OPEN SKIN PAGE", func(): open_skin_page.emit()),
		]},
		{"name": "System", "rows": [
			_choice("Smoothness", "Smoothest reads keys most often, using a whole CPU core",
				func(): return [["Standard", "standard"], ["Smoothest", "smoothest"], ["Custom", "custom"]], _smooth, _set_smooth),
			_choice("Render rate", "How often a frame is drawn", func(): return fps_items, func(): return int(Settings.get_v("fps_cap")), func(v): Settings.set_v("fps_cap", v), {"when": rates}),
			_choice("Loop rate", "How often keys are read", func(): return loop_items, func(): return int(Settings.get_v("loop_hz")), func(v): Settings.set_v("loop_hz", v), {"when": rates}),
			_toggle("Fullscreen", "Smoother: other windows can't delay frames (F11)", "fullscreen", func(_on): fullscreen_changed.emit()),
			_slider("Page swipe", "How long the swipe between pages takes (0 = cut straight over)", 0, 1500, 25,
				func(): return float(Settings.get_v("swipe_ms")), func(v): Settings.set_v("swipe_ms", int(v)), func(v): return "off" if v == 0 else "%d ms" % v),
			_toggle("Performance overlay", "Frame rate, 1% low and a frame graph (F3)", "stats", func(on): stats_changed.emit(on)),
		]},
		{"name": "Songs", "rows": _song_rows()},
	]


## Settings > Songs: a row per song folder (the first gets new songs from the chart maker), and
## a button to add one. Built again when the folders change.
func _song_rows() -> Array:
	var rows: Array = [_action("Add a folder", "A folder of songs: one folder per song, each with a .tja and its audio, or .tkc charts. Or drop a folder on the window",
		"ADD FOLDER", func(): add_song_folder.emit())]
	var folders := Settings.song_folders()
	for i in folders.size():
		var f: String = folders[i]
		var n := DirAccess.get_directories_at(f).size() if DirAccess.dir_exists_absolute(f) else -1
		var hint := f + ("  (not found)" if n < 0 else "  (%d folders)" % n)
		if i == 0:
			hint += "  · new songs from the chart maker go here"
		if Settings.args.has("library"):
			rows.append(_note("%s: set by --library for this run" % f))
		elif folders.size() > 1 or Settings.get_v("song_folders").size() > 0:
			rows.append(_action(f.get_file() if f.get_file() != "" else f, hint, "REMOVE", func(): Settings.remove_song_folder(f)))
		else:
			rows.append(_note("%s%s" % [f, hint.trim_prefix(f)]))
	rows.append(_note("Removing a folder only takes its songs off the list; nothing is deleted. Your runs are kept by song folder name."))
	return rows


func _on_folders_changed() -> void:
	_build()
	var n := _rows().size()
	row = clampi(row, 0, maxi(0, n - 1))
	queue_redraw()


## Smoothness from the two rates: Standard (screen rate, loop auto), Smoothest (screen rate, loop
## unlimited), else Custom
func _smooth() -> String:
	if _custom_rates:
		return "custom"
	var fps := int(Settings.get_v("fps_cap"))
	var loop := int(Settings.get_v("loop_hz"))
	if fps == 0 and loop == -1:
		return "standard"
	if fps == 0 and loop == 0:
		return "smoothest"
	return "custom"


func _set_smooth(v: String) -> void:
	_custom_rates = v == "custom"
	if v == "standard":
		Settings.set_v("fps_cap", 0)
		Settings.set_v("loop_hz", -1)
	elif v == "smoothest":
		Settings.set_v("fps_cap", 0)
		Settings.set_v("loop_hz", 0)


## every row showing now, in order: [cat index, row dict]
func _rows() -> Array:
	var out: Array = []
	for c in _cats.size():
		for r in _cats[c].rows:
			if not r.has("when") or not r.when.is_valid() or r.when.call():
				out.append([c, r])
	return out


func _focusable(r: Dictionary) -> bool:
	return r.t in ["slider", "toggle", "choice", "action", "themes", "layouts", "keys"]


func _first_focusable(from: int, dir: int) -> int:
	var rows := _rows()
	var i := from
	while i >= 0 and i < rows.size():
		if _focusable(rows[i][1]):
			return i
		i += dir
	return clampi(from, 0, maxi(0, rows.size() - 1))


# ---------- custom colours ----------

func _custom_from_palette() -> void:
	var bg := Palette.bg
	var ac := Palette.accent
	_custom = {"bh": bg.h, "bs": clampf(bg.s, 0.0, 1.0), "ah": ac.h, "as": ac.s}


func _apply_custom() -> void:
	Palette.use_custom(Color.from_hsv(_custom.bh, _custom.bs, 0.14), Color.from_hsv(_custom.ah, _custom.as, 1.0))


func _themes() -> Array:
	return Palette.PRESETS.keys() + ["Custom"]


func _pick_theme(name: String) -> void:
	if name == "Custom":
		_apply_custom()
	else:
		Palette.use_preset(name)
		_custom_from_palette()


# ---------- doing things ----------

func _set_slider(r: Dictionary, v: float) -> bool:
	var snapped_v := clampf(snappedf(v - r.lo, r.step) + r.lo, r.lo, r.hi)
	if is_equal_approx(float(r.read.call()), snapped_v):
		return false
	r.write.call(snapped_v)
	return true


func _step_choice(r: Dictionary, d: int) -> void:
	var items: Array = r["items"].call()
	if items.is_empty():
		return
	var cur: Variant = r.read.call()
	var i := 0
	for k in items.size():
		if items[k][1] == cur:
			i = k
	r.write.call(items[posmod(i + d, items.size())][1])


func _adjust(d: int, coarse: bool) -> void:
	var rows := _rows()
	if row >= rows.size():
		return
	var r: Dictionary = rows[row][1]
	match r.t:
		"slider":
			if _set_slider(r, float(r.read.call()) + d * r.step * (10.0 if coarse else 1.0)) and r.get("test", false):
				_test_at = Time.get_ticks_msec() / 1000.0 + 0.25
		"toggle":
			r.write.call(d > 0)
		"choice":
			_step_choice(r, d)
		"themes":
			var names := _themes()
			_pick_theme(names[posmod(names.find(Palette.theme_name) + d, names.size())])
		"layouts":
			_step_layout(d)
		"keys":
			_key_slot = posmod(_key_slot + d, 4)


func _activate() -> void:
	var rows := _rows()
	if row >= rows.size():
		return
	var r: Dictionary = rows[row][1]
	match r.t:
		"toggle":
			r.write.call(not r.read.call())
		"choice":
			_step_choice(r, 1)
		"themes":
			_adjust(1, false)
		"layouts":
			_step_layout(1)
		"keys":
			_capture = _key_slot
		"action":
			r.fn.call()


func _step_layout(d: int) -> void:
	var l: Array = History.LAYOUTS
	Settings.set_v("layout", l[posmod(l.find(Settings.layout()) + d, l.size())])


## The next key pressed becomes drum key `_capture`. A key already in use swaps places with it, so no
## two drum keys share one. Esc cancels; Esc and the function keys can't be drum keys.
func _capture_key(code: int) -> void:
	var slot := _capture
	_capture = -1
	if code == KEY_ESCAPE or code == 0 or (code >= KEY_F1 and code <= KEY_F12):
		return
	var keys: Array = Settings.get_v("keys").duplicate()
	var other := keys.find(code)
	if other >= 0:
		keys[other] = keys[slot]
	keys[slot] = code
	Settings.set_v("keys", keys)
	_key_slot = slot


func _test(both := false) -> void:
	_tests.d.play()
	if both:
		get_tree().create_timer(0.22).timeout.connect(func(): _tests.k.play())


## scroll so the focused row shows
func _ensure_row_visible() -> void:
	if _layout.is_empty() or row >= _layout.ys.size():
		return
	var top: float = _layout.ys[row]
	var bottom: float = top + _row_h(_rows()[row][1])
	var view_h := size.y - BODY_TOP - 24.0
	if top - 70.0 < _sy_t:
		_sy_t = maxf(0.0, top - 70.0)
	elif bottom + 24.0 > _sy_t + view_h:
		_sy_t = bottom + 24.0 - view_h


func _jump_to(c: int) -> void:
	if _layout.is_empty():
		return
	_sy_t = clampf(float(_layout.cat_y[c]), 0.0, _max_scroll())
	var rows := _rows()
	for i in rows.size():
		if rows[i][0] == c and _focusable(rows[i][1]):
			row = i
			return


func _max_scroll() -> float:
	return maxf(0.0, float(_layout.get("total", 0.0)) - (size.y - BODY_TOP - 24.0))


## the section the page is on: the last whose title has passed the top
func _current_cat() -> int:
	if _layout.is_empty():
		return 0
	var c := 0
	for i in _cats.size():
		if float(_layout.cat_y[i]) <= _sy + 40.0:
			c = i
	if _sy >= _max_scroll() - 1.0 and _max_scroll() > 0.0:
		c = _cats.size() - 1  # at the very bottom: the last section, however short
	return c


# ---------- input ----------

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed:
		return
	var code: Key = event.physical_keycode
	if _capture >= 0:
		if not event.echo:
			_capture_key(int(code) if code != KEY_NONE else int(event.keycode))
		get_viewport().set_input_as_handled()
		return
	var handled := true
	match code:
		KEY_UP, KEY_DOWN:
			var d := -1 if code == KEY_UP else 1
			var to := _first_focusable(row + d, d)
			var rows := _rows()
			if to < rows.size() and _focusable(rows[to][1]) and to != row:
				row = to
				_ensure_row_visible()
		KEY_LEFT, KEY_RIGHT:
			_adjust(-1 if code == KEY_LEFT else 1, event.shift_pressed)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if not event.echo:
				_activate()
		KEY_TAB, KEY_PAGEUP, KEY_PAGEDOWN:
			if not event.echo:
				var d := -1 if code == KEY_PAGEUP or (code == KEY_TAB and event.shift_pressed) else 1
				_jump_to(posmod(_current_cat() + d, _cats.size()))
		_:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()


## the page scrolls with the wheel anywhere on its rows
func wheel_used() -> bool:
	return get_local_mouse_position().x >= BODY_X - 20.0


func _hit_at(pos: Vector2) -> Variant:
	for i in range(_hits.size() - 1, -1, -1):
		if _hits[i][0].has_point(pos):
			return _hits[i]
	return null


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h = _hit_at(event.position)
		_hover = "%s:%s:%s" % [h[1], h[2], h[3]] if h != null else ""
		if _drag >= 0:
			_drag_to(event.position.x)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != null else Control.CURSOR_ARROW
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_click(event.position)
			elif _drag >= 0:
				var rows := _rows()
				if _drag < rows.size() and rows[_drag][1].get("test", false):
					_test()
				_drag = -1
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_sy_t = clampf(_sy_t + (-70.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 70.0), 0.0, _max_scroll())
		accept_event()


func _click(pos: Vector2) -> void:
	var h = _hit_at(pos)
	if h == null:
		return
	var rows := _rows()
	var i: int = h[2]
	if i >= 0 and i < rows.size():
		row = i
	match h[1]:
		"cat":
			_jump_to(h[3])
		"slider":
			_drag = i
			_drag_to(pos.x)
		"toggle":
			rows[i][1].write.call(not rows[i][1].read.call())
		"item":
			rows[i][1].write.call(rows[i][1]["items"].call()[h[3]][1])
		"prev", "next":
			_step_choice(rows[i][1], -1 if h[1] == "prev" else 1)
		"action":
			rows[i][1].fn.call()
		"theme":
			_pick_theme(_themes()[h[3]])
		"layout_pick":
			Settings.set_v("layout", History.LAYOUTS[h[3]])
		"key_slot":
			_key_slot = h[3]
			_capture = h[3]


func _drag_to(x: float) -> void:
	var rows := _rows()
	if _drag < 0 or _drag >= rows.size():
		return
	var r: Dictionary = rows[_drag][1]
	for h in _hits:
		if h[1] == "slider" and h[2] == _drag:
			var track: Rect2 = h[0]
			_set_slider(r, lerpf(r.lo, r.hi, clampf((x - track.position.x) / maxf(1.0, track.size.x), 0.0, 1.0)))
			return


func _process(delta: float) -> void:
	if not visible:
		return
	_open_t = minf(1.0, _open_t + delta / 0.22)
	modulate = Color(1, 1, 1, 1.0 - pow(1.0 - _open_t, 3.0))
	_sy = lerpf(_sy, _sy_t, minf(1.0, delta * 14.0))
	if _test_at > 0.0 and Time.get_ticks_msec() / 1000.0 >= _test_at:
		_test_at = 0.0
		_test()
	if Settings.render_due:
		queue_redraw()


# ---------- drawing ----------

func _row_h(r: Dictionary) -> float:
	match r.t:
		"preview":
			return 150.0
		"note":
			return 40.0
		"themes":
			return 92.0
		"layouts":
			return 92.0
	return ROW_H


## where everything goes: each row's top and each section's title, in page px from the body's top
func _measure() -> void:
	var ys: Array = []
	var cat_y: Array = []
	var y := 0.0
	var rows := _rows()
	var last_cat := -1
	for i in rows.size():
		var c: int = rows[i][0]
		if c != last_cat:
			if last_cat >= 0:
				y += 28.0
			cat_y.append(y)
			y += HEAD_H
			last_cat = c
		ys.append(y)
		y += _row_h(rows[i][1])
	_layout = {"ys": ys, "cat_y": cat_y, "total": y + 40.0}


func _draw() -> void:
	_measure()
	_hits.clear()
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var grey := Palette.PRINT_GREY
	draw_rect(Rect2(Vector2.ZERO, size), ink)
	var top := BODY_TOP
	var rows := _rows()
	var ctrl_x := BODY_X + LABEL_W
	# the rows (clipped to the body: they slide under the head)
	for i in rows.size():
		var y: float = top + float(_layout.ys[i]) - _sy
		var r: Dictionary = rows[i][1]
		var h := _row_h(r)
		if y + h < top - 4.0 or y > size.y:
			continue
		var on := i == row
		if on and _focusable(r):
			draw_rect(Rect2(BODY_X - 14.0, y + 4.0, LABEL_W + CTRL_W + 28.0, h - 8.0), Color(paper, 0.06))
			draw_rect(Rect2(BODY_X - 14.0, y + 4.0, 3.0, h - 8.0), Palette.accent)
		match r.t:
			"note":
				UI.text(self, UI.fit(r.text, LABEL_W + CTRL_W, UI.SMALL), Vector2(BODY_X, y + 24.0), UI.SMALL, Color(grey, 0.75))
				continue
			"preview":
				UI.text(self, r.label, Vector2(BODY_X, y + 26.0), UI.SMALL, paper)
				UI.text(self, r.hint, Vector2(BODY_X, y + 46.0), UI.LABEL, Color(grey, 0.8))
				_draw_lane(Rect2(ctrl_x, y + 10.0, CTRL_W, 96.0))
				continue
		UI.text(self, r.label, Vector2(BODY_X, y + 26.0), UI.SMALL, paper)
		if r.get("hint", "") != "":
			UI.text(self, UI.fit(r.hint, LABEL_W - 20.0, UI.LABEL), Vector2(BODY_X, y + 45.0), UI.LABEL, Color(grey, 0.8))
		_draw_control(i, r, Rect2(ctrl_x, y + 10.0, CTRL_W, h - 20.0))
	# section titles, over the rows
	for c in _cats.size():
		var y: float = top + float(_layout.cat_y[c]) - _sy
		if y + HEAD_H < top - 4.0 or y > size.y:
			continue
		UI.text(self, _cats[c].name.to_upper(), Vector2(BODY_X, y + 38.0), 22, paper, UI.BOLD)
		draw_line(Vector2(BODY_X, y + 50.0), Vector2(BODY_X + LABEL_W + CTRL_W, y + 50.0), Color(paper, 0.14), 1.0)
	# the head, over what scrolls under it
	draw_rect(Rect2(0.0, 0.0, size.x, top), ink)
	draw_line(Vector2(BODY_X, top - 1.0), Vector2(BODY_X + LABEL_W + CTRL_W, top - 1.0), Color(paper, 0.1), 1.0)
	UI.text(self, "SETTINGS", Vector2(INDEX_X, 46.0), 22, paper, UI.BOLD)
	UI.text(self, "SAVED AS YOU CHANGE THEM  ·  ESC OR F4 BACK", Vector2(INDEX_X, 70.0), 9, Color(grey, 0.8), UI.CAPS)
	# the index
	var cur := _current_cat()
	for c in _cats.size():
		var r := Rect2(INDEX_X, BODY_TOP + 8.0 + c * 44.0, INDEX_W, 38.0)
		var hov: bool = _hover.begins_with("cat:-1:%d" % c)
		if c == cur:
			draw_rect(r, Color(paper, 0.1))
			draw_rect(Rect2(r.position, Vector2(3.0, r.size.y)), Palette.accent)
		elif hov:
			draw_rect(r, Color(paper, 0.05))
		UI.text(self, _cats[c].name, r.position + Vector2(16.0, 25.0), UI.SMALL, paper if c == cur else Color(paper, 0.6))
		_hits.append([r, "cat", -1, c])
	# the scroll bar
	var view_h := size.y - BODY_TOP - 24.0
	var total: float = _layout.total
	if total > view_h:
		var bx := BODY_X + LABEL_W + CTRL_W + 30.0
		var bh := maxf(30.0, view_h * view_h / total)
		var by := BODY_TOP + (view_h - bh) * (_sy / maxf(1.0, _max_scroll()))
		draw_rect(Rect2(bx, BODY_TOP, 3.0, view_h), Color(paper, 0.06))
		draw_rect(Rect2(bx, by, 3.0, bh), Color(paper, 0.35))


func _hot(kind: String, i: int, arg: Variant = 0) -> bool:
	return _hover == "%s:%s:%s" % [kind, i, arg]


func _draw_control(i: int, r: Dictionary, c: Rect2) -> void:
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	var grey := Palette.PRINT_GREY
	var accent := Palette.accent
	match r.t:
		"slider":
			var v := float(r.read.call())
			var k: float = (v - r.lo) / maxf(0.0001, r.hi - r.lo)
			var track := Rect2(c.position.x, c.position.y + c.size.y / 2.0 - 3.0, c.size.x - 110.0, 6.0)
			draw_rect(track, Color(paper, 0.12))
			if r.has("track"):  # a colour row: its track shows the colours
				for s in 24:
					var f := float(s) / 24.0
					draw_rect(Rect2(track.position.x + f * track.size.x, track.position.y, track.size.x / 24.0 + 0.5, track.size.y), r.track.call(lerpf(r.lo, r.hi, f)))
			else:
				draw_rect(Rect2(track.position, Vector2(track.size.x * k, track.size.y)), accent if i == row else Color(paper, 0.7))
			var kx: float = track.position.x + track.size.x * k
			draw_rect(Rect2(kx - 6.0, track.get_center().y - 11.0, 12.0, 22.0), paper)
			UI.text(self, r.fmt.call(v), Vector2(c.end.x, c.position.y + c.size.y / 2.0 + 7.0), UI.SMALL, paper, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
			_hits.append([track.grow_individual(8.0, 16.0, 8.0, 16.0), "slider", i, 0])
		"toggle":
			var on: bool = r.read.call()
			var sw := Rect2(c.position.x, c.position.y + c.size.y / 2.0 - 12.0, 52.0, 24.0)
			draw_rect(sw, accent if on else Color(paper, 0.16))
			var kx: float = sw.end.x - 22.0 if on else sw.position.x + 2.0
			draw_rect(Rect2(kx, sw.position.y + 2.0, 20.0, 20.0), ink if on else paper)
			UI.text(self, "ON" if on else "OFF", Vector2(sw.end.x + 14.0, sw.get_center().y + 5.0), UI.LABEL, paper if on else grey, UI.CAPS)
			_hits.append([Rect2(c.position.x, c.position.y, 140.0, c.size.y), "toggle", i, 0])
		"choice":
			var items: Array = r["items"].call()
			var cur: Variant = r.read.call()
			var widths: Array = []
			var total := 0.0
			for it in items:
				var w := UI.tw(str(it[0]), UI.LABEL, UI.CAPS) + 24.0
				widths.append(w)
				total += w + 4.0
			if total <= c.size.x:  # every choice as its own button
				var x := c.position.x
				for k in items.size():
					var b := Rect2(x, c.position.y + c.size.y / 2.0 - 16.0, widths[k], 32.0)
					var sel: bool = items[k][1] == cur
					draw_rect(b, paper if sel else Color(paper, 0.18 if _hot("item", i, k) else 0.07))
					UI.text(self, str(items[k][0]).to_upper(), b.get_center() + Vector2(0.0, 4.0), UI.LABEL, ink if sel else paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
					_hits.append([b, "item", i, k])
					x += widths[k] + 4.0
			else:  # too many: one value between arrows
				var name := ""
				for it in items:
					if it[1] == cur:
						name = str(it[0])
				var pr := Rect2(c.position.x, c.position.y + c.size.y / 2.0 - 16.0, 32.0, 32.0)
				var nr := Rect2(c.position.x + 300.0, pr.position.y, 32.0, 32.0)
				draw_rect(pr, Color(paper, 0.18 if _hot("prev", i) else 0.07))
				draw_rect(nr, Color(paper, 0.18 if _hot("next", i) else 0.07))
				UI.text(self, "‹", pr.get_center() + Vector2(0.0, 6.0), UI.SMALL, paper, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
				UI.text(self, "›", nr.get_center() + Vector2(0.0, 6.0), UI.SMALL, paper, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
				UI.text(self, UI.fit(name, 250.0, UI.SMALL), Vector2(pr.end.x + 134.0, pr.get_center().y + 5.0), UI.SMALL, paper, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
				_hits.append([pr, "prev", i, 0])
				_hits.append([nr, "next", i, 0])
		"action":
			var w := UI.tw(r.button, UI.LABEL, UI.CAPS) + 40.0
			var b := Rect2(c.position.x, c.position.y + c.size.y / 2.0 - 17.0, w, 34.0)
			draw_rect(b, paper if _hot("action", i) else Color(paper, 0.12))
			UI.text(self, r.button, b.get_center() + Vector2(0.0, 4.0), UI.LABEL, ink if _hot("action", i) else paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
			_hits.append([b, "action", i, 0])
		"themes":
			var names := _themes()
			for k in names.size():
				var b := Rect2(c.position.x + k * 72.0, c.position.y + 4.0, 66.0, 40.0)
				var col: Array = Palette.PRESETS.get(names[k], ["#333333", "#888888"])
				var bg := Color(col[0]) if names[k] != "Custom" else Color.from_hsv(_custom.bh, _custom.bs, 0.2)
				var ac := Color(col[1]) if names[k] != "Custom" else Color.from_hsv(_custom.ah, _custom.as, 1.0)
				draw_rect(b, bg)
				draw_rect(Rect2(b.position.x + 8.0, b.end.y - 12.0, b.size.x - 16.0, 5.0), ac)
				var sel: bool = Palette.theme_name == names[k]
				draw_rect(b, paper if sel else Color(paper, 0.4 if _hot("theme", i, k) else 0.12), false, 2.0 if sel else 1.0)
				UI.text(self, names[k].to_upper(), Vector2(b.get_center().x, b.end.y + 16.0), 8, paper if sel else grey, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
				_hits.append([b, "theme", i, k])
		"layouts":
			var cur := Settings.layout()
			var ls: Array = History.LAYOUTS
			for k in ls.size():
				var b := Rect2(c.position.x + k * 86.0, c.position.y + 4.0, 80.0, 44.0)
				var sel: bool = ls[k] == cur
				draw_rect(b, Color(paper, 0.14) if sel else Color(paper, 0.06 if not _hot("layout_pick", i, k) else 0.12))
				if sel:
					draw_rect(b, paper, false, 2.0)
				for d in 4:
					var cx := b.position.x + 14.0 + d * 15.0 + (6.0 if d >= 2 else 0.0)
					draw_circle(Vector2(cx, b.get_center().y), 6.0, Player.C_DON if ls[k][d] == "d" else Player.C_KA, true, -1, true)
				UI.text(self, ls[k].to_upper(), Vector2(b.get_center().x, b.end.y + 16.0), 9, paper if sel else grey, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
				_hits.append([b, "layout_pick", i, k])
		"keys":
			var keys: Array = Settings.get_v("keys")
			var l := Settings.layout()
			for k in 4:
				var b := Rect2(c.position.x + k * 70.0 + (16.0 if k >= 2 else 0.0), c.position.y + c.size.y / 2.0 - 18.0, 62.0, 36.0)
				var waiting := _capture == k
				var col := Player.C_DON if l[k] == "d" else Player.C_KA
				draw_rect(b, Color(col, 0.9) if waiting else Color(paper, 0.16 if _hot("key_slot", i, k) else 0.08))
				draw_rect(Rect2(b.position.x, b.end.y - 4.0, b.size.x, 4.0), col)
				var label := "PRESS…" if waiting else OS.get_keycode_string(int(keys[k])) if k < keys.size() else "?"
				UI.text(self, label, b.get_center() + Vector2(0.0, 5.0), UI.SMALL if not waiting else 9, ink if waiting else paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
				_hits.append([b, "key_slot", i, k])


## the lane the notes run down at the scroll speed that is set (drawn every frame while it shows)
func _draw_lane(r: Rect2) -> void:
	var paper := Palette.PRINT_PAPER
	draw_rect(r, Color(0.02, 0.02, 0.02))
	draw_rect(Rect2(r.position.x, r.position.y, 54.0, r.size.y), Color(paper, 0.05))
	var jx := r.position.x + 96.0
	var cy := r.get_center().y
	draw_arc(Vector2(jx, cy), 28.0, 0.0, TAU, 40, Color(paper, 0.75), 2.5, true)
	var speed := BPM / 60.0 * Player.PER_BEAT * float(Settings.get_v("scroll"))
	var notes := [[0.05, "d"], [0.5, "d"], [0.95, "d"], [1.4, "k"], [1.85, "d"], [2.3, "k"], [2.75, "d"], [3.2, "d"]]
	var cycle := 0.45 * notes.size()
	var t := fposmod(Time.get_ticks_msec() / 1000.0, cycle)
	for n in notes:
		for lap in [0.0, cycle]:
			var nx: float = jx + (n[0] + lap - t) * speed
			if nx < r.position.x + 54.0 + 19.0 or nx > r.end.x - 19.0:
				continue
			draw_circle(Vector2(nx, cy), 17.0, Player.C_DON if n[1] == "d" else Player.C_KA, true, -1, true)
			draw_arc(Vector2(nx, cy), 17.0, 0.0, TAU, 32, Color(0.05, 0.06, 0.09), 3.0, true)
	var lt := (1280.0 - Player.JUDGE_X) / maxf(1.0, speed)
	UI.text(self, "%.1f× scroll  ·  %.2f s from the edge to the judge at %d BPM" % [float(Settings.get_v("scroll")), lt, int(BPM)],
		Vector2(r.end.x, r.end.y + 20.0), UI.LABEL, Color(Palette.PRINT_GREY, 0.8), UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
