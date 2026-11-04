class_name SettingsPage
extends Control
## The settings screen (F4 in the song list), in the same language as the browser: the song's cover
## blurred behind everything, a wheel of categories on the left and one glass plate on the right
## holding only that category's settings. Controls are drawn here (sliders, switches, steppers,
## theme swatches) so they match the rest of the game, and everything is saved as you change it.
##
##   Practice     range of measures and speed for the next song
##   Timing       offset, scroll speed (with a moving preview lane), calibration
##   Keys         what each drum key plays (kddk, kkdd...) and which keys they are
##   Sound        volumes, with a test hit
##   Look         the colour theme: presets, or your own colours
##   Skin         base skin, the skin page, loading a skin
##   Play screen  hand labels and hit effects
##   Display      frame rates, the stats overlay, fullscreen
##
## Keys: ↑↓ row · ←→ change (Shift = coarse) · Enter / Space switch or press · Tab / Shift+Tab or
## PgUp / PgDn or 1-8 category · Esc / F4 back (main.gd). Mouse: click, drag the sliders, wheel.

signal calibrate
signal open_skin_page
signal skin_chosen(value: String)
signal load_skin(dir: bool)
signal stats_changed(on: bool)
signal fullscreen_changed

const LIST_X := 28.0
const LIST_W := 290.0
const CAT_H := 66.0
const PANEL_X := 346.0
const CONTROL_W := 300.0  ## sliders and steppers
const VALUE_W := 104.0  ## the number to the right of a slider

var browser: Browser  ## the practice speed lives there
var practice_from := 1  ## the measure range for the next song (not saved, as before)
var practice_to := 0
var skin_value := "builtin"  ## the base skin in use (main keeps it up to date)
var cat := 0
var row := 0  ## focused row, an index into the visible rows of the category
var font: Font
var rows_view: Control  ## clips the rows to the plate
var _cover = null
var _cats: Array = []
var _skins: Array = []  ## [[label, value]]
var _custom := {"bh": 0.7, "bs": 0.6, "ah": 0.12, "as": 0.8}  ## the "custom" theme as hue / saturation sliders
var _hits: Array = []  ## [Rect2, kind, row, arg] from the last draw
var _hover := ""
var _drag := -1  ## the slider being dragged (a visible row)
var _sy := 0.0  ## rows scroll (eased) and where it is going
var _sy_t := 0.0
var _anim := {}  ## switch label -> 0..1 knob position
var _dt := 0.016
var _view_w := 880.0  ## width of the rows (notes wrap to it)
var _open_t := 0.0
var _test_at := 0.0  ## when the test hit should sound (typing a number shouldn't machine-gun it)
var _tests: Dictionary = {}
var _key_slot := 0  ## which drum key the Keys row is on
var _capture := -1  ## the drum key waiting for its new key to be pressed, -1 none


func _ready() -> void:
	font = ThemeDB.fallback_font
	var vp := get_viewport()
	size = vp.get_visible_rect().size
	vp.size_changed.connect(func(): size = vp.get_visible_rect().size)
	mouse_filter = Control.MOUSE_FILTER_STOP
	rows_view = Control.new()
	rows_view.clip_contents = true
	rows_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows_view.draw.connect(_draw_rows)
	add_child(rows_view)
	for color in ["d", "k"]:
		var p := AudioStreamPlayer.new()
		p.stream = Sounds.drum(color)
		p.bus = "Drum"
		add_child(p)
		_tests[color] = p
	_build()


func open(cover) -> void:
	_cover = cover
	refresh_skins()
	_custom_from_palette()
	_open_t = 0.0
	_sy = 0.0
	_sy_t = 0.0
	_drag = -1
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


func _choice(label: String, hint: String, items: Callable, getter: Callable, setter: Callable) -> Dictionary:
	return {"t": "choice", "label": label, "hint": hint, "items": items, "read": getter, "write": setter}


func _action(label: String, hint: String, button: String, key: String, fn: Callable) -> Dictionary:
	return {"t": "action", "label": label, "hint": hint, "button": button, "key": key, "fn": fn}


func _note(text: String) -> Dictionary:
	return {"t": "note", "text": text}


func _head(text: String, when := Callable()) -> Dictionary:
	return {"t": "head", "text": text, "when": when}


func _build() -> void:
	var is_custom := func(): return Palette.theme_name == "Custom"
	var volume := func(key: String, label: String):
		var setter := func(v): Settings.set_v(key, int(v))
		return _slider(label, "", 0, 100, 1, func(): return float(Settings.get_v(key)), setter, func(v): return "%d" % v, {"test": true})
	var custom := func(key: String, label: String, track: Callable):
		var setter := func(v):
			_custom[key] = v
			_apply_custom()
		return _slider(label, "", 0.0, 1.0, 0.01, func(): return _custom[key], setter, func(v): return "%d%%" % roundi(v * 100.0), {"track": track, "when": is_custom})
	var fps_items := [["Screen refresh (auto)", 0], ["30", 30], ["60", 60], ["90", 90], ["120", 120], ["144", 144], ["165", 165], ["240", 240], ["360", 360], ["Unlimited", -1]]
	var loop_items := [["Auto", -1], ["250", 250], ["500", 500], ["1000", 1000], ["2000", 2000], ["Unlimited", 0]]
	_cats = [
		{"name": "Practice", "desc": "Which part of a song to play, and how fast. Applies to the next song you start.",
			"summary": func(): return "m%d–%s  ·  %s×" % [practice_from, "end" if practice_to == 0 else str(practice_to), ("%.2f" % browser.speed).trim_suffix("0")],
			"rows": [
				_slider("From measure", "Start the song here", 1, 400, 1, func(): return float(practice_from), func(v): practice_from = int(v), func(v): return "m%d" % v),
				_slider("To measure", "Stop here (end = play to the end)", 0, 400, 1, func(): return float(practice_to), func(v): practice_to = int(v), func(v): return "end" if v == 0 else "m%d" % v),
				_slider("Speed", "Also changes the preview in the song list (Ctrl + wheel there)", Browser.SPEED_MIN, Browser.SPEED_MAX, Browser.SPEED_STEP,
					func(): return browser.speed, func(v): browser.set_speed(v), func(v): return "%.2f×" % v),
				_note("Chart sections are by measure number; the song list shows how long the song is."),
			]},
		{"name": "Timing", "desc": "When notes arrive and how fast they move. Calibrate once, then forget it.",
			"summary": func(): return "%+d ms  ·  scroll %.1f×" % [int(Settings.get_v("offset_ms")), float(Settings.get_v("scroll"))],
			"rows": [
				_slider("Offset", "Positive: you hit late, so the notes are judged later", -300, 300, 1,
					func(): return float(Settings.get_v("offset_ms")), func(v): Settings.set_v("offset_ms", int(v)), func(v): return "%+d ms" % v),
				_slider("Scroll speed", "How quickly notes travel to the judge mark", 0.5, 4.0, 0.1,
					func(): return float(Settings.get_v("scroll")), func(v): Settings.set_v("scroll", v), func(v): return "%.1f×" % v),
				_action("Calibration", "Tap along to a click; the game works out your offset", "OPEN CALIBRATION", "F2", func(): calibrate.emit()),
				{"t": "preview", "label": "Preview"},
			]},
		{"name": "Keys", "desc": "What each drum key plays. Every layout keeps its own scores, lamps, progress and diagnosis.",
			"summary": func(): return "%s  ·  %s" % [Settings.layout().to_upper(), Settings.keys_text()],
			"rows": [
				{"t": "layouts", "label": "Layout", "hint": "Left to right, the colour of each key"},
				{"t": "keys", "label": "Your keys", "hint": "Click one, or Enter, then press its new key"},
				_action("Reset keys", "Back to D F J K", "USE D F J K", "", func(): Settings.set_v("keys", [KEY_D, KEY_F, KEY_J, KEY_K])),
				_note("kkdd and ddkk have one colour per hand, so the colour decides the hand: hand labels and same-hand slips are off on those, and alternation isn't scored."),
			]},
		{"name": "Sound", "desc": "Volumes. A song's preview keeps playing in the list behind this, so you can set the song volume by ear.",
			"summary": func(): return "%d  ·  %d  ·  %d" % [int(Settings.get_v("vol_master")), int(Settings.get_v("vol_song")), int(Settings.get_v("vol_drum"))],
			"rows": [
				volume.call("vol_master", "Master"),
				volume.call("vol_song", "Song"),
				volume.call("vol_drum", "Drum"),
				_action("Test hit", "Don, then ka, at the drum volume", "PLAY TEST SOUNDS", "", func(): _test(true)),
			]},
		{"name": "Look", "desc": "Pick a colour theme, or make your own. Every screen follows it at once.",
			"summary": func(): return Palette.theme_name,
			"rows": [
				{"t": "themes", "label": "Colour theme", "hint": "Presets, or Custom to choose the colours"},
				_head("Your colours", is_custom),
				custom.call("bh", "Background hue", func(f): return Color.from_hsv(f, 0.8, 0.5)),
				custom.call("bs", "Background tint", func(f): return Color.from_hsv(_custom.bh, f, 0.4)),
				custom.call("ah", "Accent hue", func(f): return Color.from_hsv(f, 0.85, 1.0)),
				custom.call("as", "Accent strength", func(f): return Color.from_hsv(_custom.ah, f, 1.0)),
			]},
		{"name": "Skin", "desc": "How the lane, notes, drum and effects look. osu! taiko skins work too.",
			"summary": func(): return _skin_label(skin_value),
			"rows": [
				_choice("Base skin", "", func(): return _skins, func(): return skin_value, func(v): skin_chosen.emit(v)),
				_action("Skin page", "Mix parts of different skins: lane, notes, drum, effects, sounds", "OPEN THE SKIN PAGE", "S", func(): open_skin_page.emit()),
				_action("Add a skin", "An .osk or .zip file", "LOAD SKIN FILE…", "", func(): load_skin.emit(false)),
				_action("Add a skin", "A folder with a skin.ini", "LOAD SKIN FOLDER…", "", func(): load_skin.emit(true)),
			]},
		{"name": "Play screen", "desc": "What is drawn while you play. These work with any skin.",
			"summary": func(): return "%d of 5 on" % ["hands", "fx_explosion", "fx_judge", "fx_rings", "fx_fly"].filter(func(k): return bool(Settings.get_v(k))).size(),
			"rows": [
				_toggle("Hand labels", "R and L under the notes", "hands"),
				_toggle("Explosion", "A flash at the judge mark on each hit", "fx_explosion"),
				_toggle("Judgement text", "GOOD / OK / BAD, or GREAT with the argon skin", "fx_judge"),
				_toggle("Particles", "Rings, and the gauge flashing", "fx_rings"),
				_toggle("Flying notes", "Hit notes jump up to the gauge", "fx_fly"),
			]},
		{"name": "Display", "desc": "Frame rates and the window. Steady beats high: match your screen's refresh or an even divisor of it.",
			"summary": func(): return "%s  ·  %s" % ["fullscreen" if Settings.get_v("fullscreen") else "windowed", _fps_label(int(Settings.get_v("fps_cap")))],
			"rows": [
				_choice("Render rate", "How often a frame is drawn", func(): return fps_items, func(): return int(Settings.get_v("fps_cap")), func(v): Settings.set_v("fps_cap", v)),
				_choice("Loop rate", "How often keys are read", func(): return loop_items, func(): return int(Settings.get_v("loop_hz")), func(v): Settings.set_v("loop_hz", v)),
				_slider("Page swipe", "How long the striped swipe between pages takes (0 = cut straight over)", 0, 1500, 25,
					func(): return float(Settings.get_v("swipe_ms")), func(v): Settings.set_v("swipe_ms", int(v)), func(v): return "off" if v == 0 else "%d ms" % v),
				_toggle("Performance overlay", "Frame rate, 1% low and a frame graph (F3)", "stats", func(on): stats_changed.emit(on)),
				_toggle("Fullscreen", "Smoother: other windows can't delay frames (F11)", "fullscreen", func(_on): fullscreen_changed.emit()),
			]},
	]


func _skin_label(value: String) -> String:
	for e in _skins:
		if e[1] == value:
			return e[0]
	return value.get_file().get_basename()


func _fps_label(v: int) -> String:
	return "auto" if v == 0 else "unlimited" if v < 0 else "%d fps" % v


## the rows of the current category that are showing now
func _vis() -> Array:
	return _cats[cat].rows.filter(func(r): return not r.has("when") or r.when.call())


func _focusable(r: Dictionary) -> bool:
	return r.t in ["slider", "toggle", "choice", "action", "themes", "layouts", "keys"]


func _first_focusable(from: int, dir: int) -> int:
	var rows := _vis()
	var i := from
	while i >= 0 and i < rows.size():
		if _focusable(rows[i]):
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
	row = clampi(row, 0, maxi(0, _vis().size() - 1))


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


func _step_theme(d: int) -> void:
	var names := _themes()
	_pick_theme(names[posmod(names.find(Palette.theme_name) + d, names.size())])


func _adjust(d: int, coarse: bool) -> void:
	var rows := _vis()
	if row >= rows.size():
		return
	var r: Dictionary = rows[row]
	match r.t:
		"slider":
			if _set_slider(r, float(r.read.call()) + d * r.step * (10.0 if coarse else 1.0)) and r.get("test", false):
				_test_at = Time.get_ticks_msec() / 1000.0 + 0.25
		"toggle":
			r.write.call(d > 0)
		"choice":
			_step_choice(r, d)
		"themes":
			_step_theme(d)
		"layouts":
			_step_layout(d)
		"keys":
			_key_slot = posmod(_key_slot + d, 4)


func _activate() -> void:
	var rows := _vis()
	if row >= rows.size():
		return
	var r: Dictionary = rows[row]
	match r.t:
		"toggle":
			r.write.call(not r.read.call())
		"choice":
			_step_choice(r, 1)
		"themes":
			_step_theme(1)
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
## two drum keys share one. Esc cancels; Esc and the function keys can't be drum keys, they do other things.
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


func _select_cat(i: int) -> void:
	i = posmod(i, _cats.size())
	if i != cat:
		cat = i
		_sy = 0.0
		_sy_t = 0.0
		_drag = -1
		row = _first_focusable(0, 1)


func _ensure_row_visible() -> void:
	var lay := _layout()
	if row >= lay.ys.size():
		return
	var top: float = lay.ys[row]
	var bottom: float = top + _row_h(_vis()[row])
	var vh := rows_view.size.y
	if top - 8.0 < _sy_t:
		_sy_t = maxf(0.0, top - 8.0)
	elif bottom + 8.0 > _sy_t + vh:
		_sy_t = bottom + 8.0 - vh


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
			var rows := _vis()
			if to < rows.size() and _focusable(rows[to]) and to != row:
				row = to
				_ensure_row_visible()
		KEY_LEFT, KEY_RIGHT:
			_adjust(-1 if code == KEY_LEFT else 1, event.shift_pressed)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if not event.echo:
				_activate()
		KEY_TAB:
			if not event.echo:
				_select_cat(cat + (-1 if event.shift_pressed else 1))
		KEY_PAGEUP:
			_select_cat(cat - 1)
		KEY_PAGEDOWN:
			_select_cat(cat + 1)
		_:
			if code >= KEY_1 and code < KEY_1 + _cats.size() and not event.echo:
				_select_cat(code - KEY_1)
			else:
				handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _hit_at(pos: Vector2) -> Variant:
	for i in range(_hits.size() - 1, -1, -1):  # later = on top
		if _hits[i][0].has_point(pos):
			return _hits[i]
	return null


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h = _hit_at(event.position)
		_hover = "%s:%s" % [h[1], h[2]] if h != null else ""
		if _drag >= 0:
			_drag_to(event.position.x)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != null else Control.CURSOR_ARROW
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_click(event.position)
			elif _drag >= 0:
				var rows := _vis()
				if _drag < rows.size() and rows[_drag].get("test", false):
					_test()
				_drag = -1
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var span := maxf(0.0, _layout().total - rows_view.size.y)
			_sy_t = clampf(_sy_t + (-60.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 60.0), 0.0, span)
		accept_event()


func _click(pos: Vector2) -> void:
	var h = _hit_at(pos)
	if h == null:
		return
	var rows := _vis()
	match h[1]:
		"cat":
			_select_cat(h[2])
		"slider":
			row = h[2]
			_drag = h[2]
			_drag_to(pos.x)
		"toggle":
			row = h[2]
			rows[row].write.call(not rows[row].read.call())
		"prev", "next":
			row = h[2]
			_step_choice(rows[row], -1 if h[1] == "prev" else 1)
		"action":
			row = h[2]
			rows[row].fn.call()
		"theme":
			row = h[2]
			_pick_theme(_themes()[h[3]])
		"layout_pick":
			row = h[2]
			Settings.set_v("layout", History.LAYOUTS[h[3]])
		"key_slot":
			row = h[2]
			_key_slot = h[3]
			_capture = h[3]
		"row":
			row = h[2]


func _drag_to(x: float) -> void:
	var rows := _vis()
	if _drag < 0 or _drag >= rows.size():
		return
	var r: Dictionary = rows[_drag]
	for h in _hits:
		if h[1] == "slider" and h[2] == _drag:
			var track: Rect2 = h[3]
			_set_slider(r, lerpf(r.lo, r.hi, clampf((x - track.position.x) / track.size.x, 0.0, 1.0)))
			return


func _process(delta: float) -> void:
	if not visible:
		return
	_dt = delta
	_open_t = minf(1.0, _open_t + delta / 0.22)
	modulate = Color(1, 1, 1, 1.0 - pow(1.0 - _open_t, 3.0))
	_sy = lerpf(_sy, _sy_t, minf(1.0, delta * 14.0))
	if _test_at > 0.0 and Time.get_ticks_msec() / 1000.0 >= _test_at:
		_test_at = 0.0
		_test()
	if Settings.render_due:
		_hits.clear()  # redrawn below: the page first, then its rows add theirs
		queue_redraw()
		rows_view.queue_redraw()


# ---------- layout ----------

func _wrap(text: String, width: float, size: int) -> Array:
	var lines: Array = []
	var cur := ""
	for word in text.split(" "):
		var trial := word if cur == "" else cur + " " + word
		if UI.tw(trial, size) > width and cur != "":
			lines.append(cur)
			cur = word
		else:
			cur = trial
	if cur != "":
		lines.append(cur)
	return lines


func _row_h(r: Dictionary) -> float:
	match r.t:
		"head": return 44.0
		"note": return 22.0 + 18.0 * _wrap(r.text, _view_w - 80.0, 13).size()
		"themes": return 132.0
		"layouts": return 138.0
		"keys": return 126.0
		"preview": return 176.0
	return 64.0


func _layout() -> Dictionary:
	var ys: Array = []
	var y := 6.0
	for r in _vis():
		ys.append(y)
		y += _row_h(r)
	return {"ys": ys, "total": y + 6.0}


# ---------- drawing ----------

func _draw() -> void:
	var W := size.x
	var H := size.y
	var tint: Color = _cover[2] if _cover else Palette.accent.darkened(0.2)
	draw_rect(Rect2(0, 0, W, H), Palette.bg)
	if _cover:
		draw_texture_rect(_cover[1], Rect2(0, 0, W, H), false, Color(1, 1, 1, 0.5))
	draw_rect(Rect2(0, 0, W, H), Color(Palette.bg, 0.5))
	UI.fade_h(self, Rect2(0, 0, W * 0.5, H), Color(Palette.bg, 0.85), Color(Palette.bg, 0.0))
	UI.fade_v(self, Rect2(0, H - 200, W, 200), Color(Palette.bg, 0.0), Color(Palette.bg, 0.8))
	UI.glow(self, Vector2(PANEL_X + 300, 160), 480.0, Color(tint, 0.18))
	_draw_categories(H)
	_draw_plate(W, H)
	var x := LIST_X
	for hint in [["↑↓", "Row"], ["←→", "Change"], ["Shift", "Coarse"], ["Enter", "Switch"], ["Tab", "Category"], ["Esc", "Back"]]:
		x = UI.keycap(self, hint[0], hint[1], x, H - 18.0, Color(Palette.paper, 0.85), Color(Palette.mist, 0.8))
	UI.text(self, "SAVED AS YOU CHANGE THEM", Vector2(W - 36, H - 18), 10, Color(Palette.mist, 0.8), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_categories(H: float) -> void:
	draw_rect(Rect2(LIST_X, 38, 18, 2), Palette.accent)
	UI.text(self, "TAIKO PRACTICE", Vector2(LIST_X + 26, 44), 11, Color(Palette.paper, 0.8), UI.CAPS)
	UI.text(self, "Settings", Vector2(LIST_X, 98), 34, Palette.paper, UI.BOLD)
	for i in _cats.size():
		var c: Dictionary = _cats[i]
		var rect := Rect2(LIST_X, 132.0 + i * CAT_H, LIST_W, CAT_H - 6.0)
		var on := i == cat
		var hov := _hover == "cat:%d" % i
		_hits.append([rect, "cat", i, 0])
		if on:
			UI.shadow(self, rect, 10.0, 0.5)
			UI.plate(self, rect, Color(Palette.bg.darkened(0.25), 0.8), Color(1, 1, 1, 0.18), 10.0, Color(Palette.bg.darkened(0.25), 0.5))
			draw_rect(Rect2(rect.position.x, rect.position.y + 4.0, 3.0, rect.size.y - 8.0), Palette.accent)
			UI.glow(self, Vector2(rect.position.x + 16.0, rect.get_center().y), 80.0, Color(Palette.accent, 0.18))
		elif hov:
			UI.fade_h(self, rect, Color(1, 1, 1, 0.07), Color(1, 1, 1, 0.0))
		UI.text(self, "%02d" % (i + 1), Vector2(rect.position.x + 18.0, rect.position.y + 36.0), 13, Palette.accent if on else Color(Palette.mist, 0.8), UI.NUM)
		UI.text(self, c.name, Vector2(rect.position.x + 54.0, rect.position.y + 28.0), 18, Palette.paper if on else Color(Palette.paper, 0.78), UI.BOLD if on else UI.REG)
		UI.text(self, UI.fit(c.summary.call(), LIST_W - 70.0, 12), Vector2(rect.position.x + 54.0, rect.position.y + 46.0), 12, Color(Palette.mist, 0.95 if on else 0.75))


func _draw_plate(W: float, H: float) -> void:
	var full_w := W - PANEL_X - 36.0
	_view_w = full_w - 16.0
	var c0: Dictionary = _cats[cat]
	var head_h := 84.0 + _wrap(c0.desc, full_w - 100.0, 14).size() * 20.0
	# as tall as its rows need, within reason: the cover shows below a short one
	var plate_h := clampf(head_h + 20.0 + float(_layout().total) + 8.0, 360.0, H - 70.0 - 48.0)
	var plate := Rect2(PANEL_X, 70.0, full_w, plate_h)
	UI.shadow(self, plate, 18.0, 0.6)
	UI.plate(self, plate, Color(Palette.bg.darkened(0.3), 0.82), Color(1, 1, 1, 0.14), 16.0, Color(Palette.bg.darkened(0.3), 0.7))
	var c: Dictionary = _cats[cat]
	UI.text(self, "%02d / %02d" % [cat + 1, _cats.size()], Vector2(plate.end.x - 36.0, plate.position.y + 38.0), 11, Color(Palette.mist, 0.8), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	UI.text(self, c.name, Vector2(plate.position.x + 40.0, plate.position.y + 54.0), 30, Palette.paper, UI.BOLD)
	var desc_lines := _wrap(c.desc, plate.size.x - 100.0, 14)
	for k in desc_lines.size():
		UI.text(self, desc_lines[k], Vector2(plate.position.x + 40.0, plate.position.y + 80.0 + k * 20.0), 14, Color(Palette.mist, 0.95))
	var top := plate.position.y + 84.0 + desc_lines.size() * 20.0
	draw_line(Vector2(plate.position.x + 40.0, top), Vector2(plate.end.x - 40.0, top), Color(1, 1, 1, 0.12), 1.0)
	rows_view.position = Vector2(plate.position.x + 8.0, top + 6.0)
	rows_view.size = Vector2(plate.size.x - 16.0, plate.end.y - top - 14.0)
	# a faint "more" cue at the bottom when the rows run on
	var span: float = _layout().total - rows_view.size.y
	if span > 4.0 and _sy < span - 4.0:
		UI.fade_v(self, Rect2(rows_view.position.x, plate.end.y - 56.0, rows_view.size.x, 42.0), Color(Palette.bg.darkened(0.3), 0.0), Color(Palette.bg.darkened(0.3), 0.8))
		UI.text(self, "▾ MORE", Vector2(plate.get_center().x, plate.end.y - 22.0), 10, Color(Palette.mist, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)


## a hit area in the rows' own coordinates, kept in the page's
func _hit(r: Rect2, kind: String, idx: int, arg: Variant = 0) -> void:
	var g := Rect2(r.position + rows_view.position, r.size).intersection(Rect2(rows_view.position, rows_view.size))
	if g.size.x > 0.0 and g.size.y > 0.0:
		_hits.append([g, kind, idx, arg])


func _draw_rows() -> void:
	var rv := rows_view
	var rows := _vis()
	if rows.is_empty():
		return
	row = clampi(row, 0, rows.size() - 1)
	var lay := _layout()
	_sy_t = clampf(_sy_t, 0.0, maxf(0.0, lay.total - rv.size.y))
	for i in rows.size():
		var y: float = lay.ys[i] - _sy
		var h := _row_h(rows[i])
		if y + h < 0.0 or y > rv.size.y:
			continue
		_draw_row(rv, rows[i], i, y, h)


func _draw_row(rv: Control, r: Dictionary, i: int, y: float, h: float) -> void:
	var paper := Palette.paper
	var mist := Palette.mist
	var acc := Palette.accent
	var w := rv.size.x
	var x0 := 32.0
	var right := w - 32.0
	var rect := Rect2(8.0, y, w - 16.0, h - 4.0)
	match r.t:
		"head":
			UI.text(rv, String(r.text).to_upper(), Vector2(x0, y + 30.0), 11, acc, UI.CAPS)
			rv.draw_line(Vector2(x0 + UI.tw(String(r.text).to_upper(), 11, UI.CAPS) + 14.0, y + 26.0), Vector2(right, y + 26.0), Color(1, 1, 1, 0.1), 1.0)
			return
		"note":
			var lines := _wrap(r.text, w - 80.0, 13)
			for k in lines.size():
				UI.text(rv, lines[k], Vector2(x0, y + 22.0 + k * 18.0), 13, Color(mist, 0.8))
			return
		"preview":
			_draw_preview(rv, y, w)
			return
	# a focusable row: its highlight, then label and hint
	var focus := i == row
	var hov := _hover == "row:%d" % i
	_hit(rect, "row", i)
	if focus:
		UI.plate(rv, rect, Color(1, 1, 1, 0.055), Color(1, 1, 1, 0.1), 8.0)
		rv.draw_rect(Rect2(rect.position.x, rect.position.y + 4.0, 3.0, rect.size.y - 8.0), acc)
	elif hov:
		rv.draw_rect(rect, Color(1, 1, 1, 0.03))
	var has_hint: bool = r.get("hint", "") != ""
	var ly := y + (26.0 if has_hint else h / 2.0 + 3.0)
	var label_w := right - CONTROL_W - VALUE_W - x0 - 28.0 if r.t == "slider" else right - 330.0 - x0
	if r.t == "themes" or r.t == "layouts" or r.t == "keys":
		label_w = right - x0
	UI.text(rv, r.label, Vector2(x0, ly), 16, Color(paper, 1.0 if focus else 0.9))
	if has_hint:
		UI.text(rv, UI.fit(r.hint, label_w, 12), Vector2(x0, y + 45.0), 12, Color(mist, 0.85))
	match r.t:
		"slider": _draw_slider(rv, r, i, y, h, right)
		"toggle": _draw_toggle(rv, r, i, y, h, right, rect)
		"choice": _draw_choice(rv, r, i, y, right)
		"action": _draw_action(rv, r, i, y, right)
		"themes": _draw_themes(rv, i, y, x0, right)
		"layouts": _draw_layouts(rv, i, y, x0, right)
		"keys": _draw_keys(rv, i, y, x0, right)


func _draw_slider(rv: Control, r: Dictionary, i: int, y: float, h: float, right: float) -> void:
	var acc := Palette.accent
	var v: float = float(r.read.call())
	var f := inverse_lerp(r.lo, r.hi, v)
	var tx := right - VALUE_W - 16.0 - CONTROL_W
	var ty := y + h / 2.0 - 2.0
	var track := Rect2(tx, ty - 2.0, CONTROL_W, 4.0)
	if r.has("track"):  # a colour gradient to choose from
		var segs := 24
		for k in segs:
			var a := float(k) / segs
			var b := float(k + 1) / segs
			UI.fade_h(rv, Rect2(tx + a * CONTROL_W, ty - 4.0, CONTROL_W / segs + 0.6, 8.0), r.track.call(a), r.track.call(b))
		rv.draw_rect(Rect2(tx, ty - 4.0, CONTROL_W, 8.0), Color(1, 1, 1, 0.2), false, 1.0)
	else:
		rv.draw_rect(track, Color(1, 1, 1, 0.16))
		rv.draw_rect(Rect2(track.position, Vector2(track.size.x * f, track.size.y)), acc)
	var kx := tx + CONTROL_W * f
	var hot := _drag == i or _hover == "slider:%d" % i or i == row
	rv.draw_circle(Vector2(kx, ty), 10.0 if hot else 8.0, Color(0, 0, 0, 0.35), true, -1, true)
	rv.draw_circle(Vector2(kx, ty), 8.5 if hot else 7.0, acc, true, -1, true)
	rv.draw_circle(Vector2(kx, ty), 5.0 if hot else 4.0, Palette.paper, true, -1, true)
	UI.text(rv, r.fmt.call(v), Vector2(right, ty + 6.0), 17, acc if (i == row or _drag == i) else Palette.paper, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	_hit(Rect2(tx - 12.0, y + 8.0, CONTROL_W + 24.0, h - 20.0), "slider", i, Rect2(tx + rv.position.x, ty, CONTROL_W, 4.0))


func _draw_toggle(rv: Control, r: Dictionary, i: int, y: float, h: float, right: float, rect: Rect2) -> void:
	var on: bool = bool(r.read.call())
	var target := 1.0 if on else 0.0
	var a: float = move_toward(_anim.get(r.label, target), target, _dt * 9.0)
	_anim[r.label] = a
	var sw := Rect2(right - 54.0, y + h / 2.0 - 14.0, 54.0, 24.0)
	var acc := Palette.accent
	UI.plate(rv, sw, Color(acc, 0.85 * a) if a > 0.01 else Color(1, 1, 1, 0.07), Color(acc, 1.0).lerp(Color(1, 1, 1, 0.3), 1.0 - a), 7.0)
	var kw := 22.0
	var kx := lerpf(sw.position.x + 4.0, sw.end.x - 4.0 - kw, a)
	rv.draw_rect(Rect2(kx, sw.position.y + 4.0, kw, sw.size.y - 8.0), Palette.bg if a > 0.5 else Color(Palette.paper, 0.85))
	UI.text(rv, "ON" if on else "OFF", Vector2(sw.position.x - 14.0, sw.position.y + 16.0), 10, acc if on else Color(Palette.mist, 0.8), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	_hit(rect, "toggle", i)


func _draw_choice(rv: Control, r: Dictionary, i: int, y: float, right: float) -> void:
	var items: Array = r["items"].call()
	var cur: Variant = r.read.call()
	var label := "—"
	for e in items:
		if e[1] == cur:
			label = e[0]
	var box := Rect2(right - CONTROL_W, y + 14.0, CONTROL_W, 36.0)
	var hl := _hover == "prev:%d" % i
	var hr := _hover == "next:%d" % i
	UI.plate(rv, box, Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.16), 8.0)
	for side in 2:
		var ax := box.position.x + 20.0 if side == 0 else box.end.x - 20.0
		var hot := hl if side == 0 else hr
		UI.text(rv, "◂" if side == 0 else "▸", Vector2(ax, box.position.y + 24.0), 14, Palette.accent if hot or i == row else Color(Palette.mist, 0.85), UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
	UI.text(rv, UI.fit(label, CONTROL_W - 84.0, 14), Vector2(box.get_center().x, box.position.y + 24.0), 14, Palette.paper, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
	_hit(Rect2(box.position, Vector2(40.0, box.size.y)), "prev", i)
	_hit(Rect2(box.position.x + 40.0, box.position.y, box.size.x - 80.0, box.size.y), "next", i)
	_hit(Rect2(box.end.x - 40.0, box.position.y, 40.0, box.size.y), "next", i)


func _draw_action(rv: Control, r: Dictionary, i: int, y: float, right: float) -> void:
	var box := Rect2(right - CONTROL_W, y + 14.0, CONTROL_W, 36.0)
	var hov := _hover == "action:%d" % i
	var acc := Palette.accent
	UI.plate(rv, box, Color(acc, 0.22 if hov else 0.1), Color(acc, 0.9 if hov or i == row else 0.45), 8.0)
	UI.text(rv, r.button, Vector2(box.position.x + 18.0, box.position.y + 23.0), 11, Palette.paper, UI.CAPS)
	if r.key != "":
		UI.keycap(rv, r.key, "", box.end.x - 14.0 - maxf(22.0, UI.tw(r.key, 11, UI.CAPS) + 14.0), box.position.y + 26.0, Color(Palette.paper, 0.85), Color(0, 0, 0, 0))
	_hit(box, "action", i)


## four notes in a row: the layout, left to right. The gap in the middle is between your hands.
func _layout_discs(rv: Control, l: String, x: float, y: float, r: float, step: float, a := 1.0) -> void:
	for k in 4:
		var cx := x + k * step + (step * 0.45 if k >= 2 else 0.0)
		rv.draw_circle(Vector2(cx, y), r, Color(Player.C_DON if l[k] == "d" else Player.C_KA, a), true, -1, true)


func _draw_layouts(rv: Control, i: int, y: float, x0: float, right: float) -> void:
	var names: Array = History.LAYOUTS
	var cur := Settings.layout()
	var tw := minf(124.0, (right - x0 - 10.0 * (names.size() - 1)) / names.size())
	for k in names.size():
		var name: String = names[k]
		var rect := Rect2(x0 + k * (tw + 10.0), y + 58.0, tw, 68.0)
		var on := name == cur
		var hot := _hover == "layout_pick:%d" % i and rect.has_point(rv.get_local_mouse_position())
		UI.plate(rv, rect, Color(Palette.accent, 0.16) if on else Color(1, 1, 1, 0.08 if hot else 0.04), Palette.accent if on else Color(1, 1, 1, 0.2), 8.0)
		var step := (tw - 44.0) / 3.45
		_layout_discs(rv, name, rect.position.x + 22.0, rect.position.y + 22.0, 8.0, step)
		UI.text(rv, name.to_upper(), Vector2(rect.position.x + 12.0, rect.position.y + 48.0), 11, Palette.paper if on else Palette.mist, UI.CAPS)
		UI.text(rv, "ALTERNATE" if History.is_alternating(name) else "BY COLOUR", Vector2(rect.position.x + 12.0, rect.position.y + 61.0), 8, Color(Palette.mist, 0.8), UI.CAPS)
		_hit(rect, "layout_pick", i, k)


## the four drum keys as key caps, with the note each one plays above it
func _draw_keys(rv: Control, i: int, y: float, x0: float, _right: float) -> void:
	var keys: Array = Settings.get_v("keys")
	var l := Settings.layout()
	var w := 74.0
	for k in 4:
		var kx := x0 + k * (w + 10.0) + (34.0 if k >= 2 else 0.0)
		var rect := Rect2(kx, y + 60.0, w, 56.0)
		var waiting := _capture == k
		var focus := i == row and _key_slot == k
		var hot := _hover == "key_slot:%d" % i and rect.has_point(rv.get_local_mouse_position())
		UI.plate(rv, rect, Color(Palette.accent, 0.25) if waiting else Color(1, 1, 1, 0.1 if hot else 0.05), Palette.accent if waiting or focus else Color(1, 1, 1, 0.24), 8.0)
		rv.draw_circle(rect.position + Vector2(16, 16), 7.0, Player.C_DON if l[k] == "d" else Player.C_KA, true, -1, true)
		UI.text(rv, "L" if k < 2 else "R", rect.position + Vector2(w - 10.0, 21.0), 10, Palette.mist, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		var label := "PRESS…" if waiting else UI.fit(OS.get_keycode_string(int(keys[k])), w - 12.0, 16, UI.NUM)
		UI.text(rv, label, rect.position + Vector2(w / 2.0, 46.0), 11 if waiting else 16, Palette.accent if waiting else Palette.paper, UI.CAPS if waiting else UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		_hit(rect, "key_slot", i, k)


func _draw_themes(rv: Control, i: int, y: float, x0: float, right: float) -> void:
	var names := _themes()
	var tw := minf(106.0, (right - x0 - 10.0 * (names.size() - 1)) / names.size())
	for k in names.size():
		var name: String = names[k]
		var rect := Rect2(x0 + k * (tw + 10.0), y + 62.0, tw, 58.0)
		var on := name == Palette.theme_name
		var bg := Color("#201a3a") if name == "Custom" else Color(Palette.PRESETS[name][0])
		var ac := Color.from_hsv(_custom.ah, _custom.as, 1.0) if name == "Custom" else Color(Palette.PRESETS[name][1])
		if name == "Custom":
			bg = Color.from_hsv(_custom.bh, _custom.bs, 0.14)
		UI.plate(rv, rect, bg.lightened(0.05), Color(Palette.accent, 1.0) if on else Color(1, 1, 1, 0.2), 8.0)
		if on:
			UI.plate(rv, rect.grow(2.0), Color(0, 0, 0, 0), Color(Palette.accent, 0.5), 9.0)
		rv.draw_rect(Rect2(rect.position.x + 8.0, rect.end.y - 18.0, rect.size.x * 0.4, 5.0), ac)
		rv.draw_rect(Rect2(rect.position.x + 8.0 + rect.size.x * 0.4 + 4.0, rect.end.y - 18.0, 14.0, 5.0), Color(Color.WHITE, 0.55))
		UI.text(rv, name.to_upper(), Vector2(rect.position.x + 8.0, rect.position.y + 20.0), 9, Color(Color.WHITE, 0.9), UI.CAPS)
		_hit(rect, "theme", i, k)


## a lane with a few notes going past at the current scroll speed
func _draw_preview(rv: Control, y: float, w: float) -> void:
	var x0 := 32.0
	var right := w - 32.0
	UI.text(rv, "PREVIEW", Vector2(x0, y + 22.0), 11, Palette.accent, UI.CAPS)
	UI.text(rv, "%.1f× scroll: notes cross the lane in %.1f s" % [float(Settings.get_v("scroll")), (right - x0 - 70.0) / (420.0 * float(Settings.get_v("scroll")))],
		Vector2(right, y + 22.0), 12, Color(Palette.mist, 0.85), UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
	var lane := Rect2(x0, y + 36.0, right - x0, 96.0)
	rv.draw_rect(lane, Color(Palette.plate, 0.9))
	rv.draw_rect(Rect2(lane.position.x, lane.position.y, 70.0, lane.size.y), Color(Palette.panel, 0.95))
	rv.draw_line(lane.position, Vector2(lane.end.x, lane.position.y), Color(1, 1, 1, 0.16), 1.0)
	rv.draw_line(Vector2(lane.position.x, lane.end.y), lane.end, Color(1, 1, 1, 0.16), 1.0)
	var jx := lane.position.x + 120.0
	var cy := lane.get_center().y
	rv.draw_arc(Vector2(jx, cy), 30.0, 0.0, TAU, 40, Color(Palette.mist, 0.8), 2.5, true)
	var speed := 420.0 * float(Settings.get_v("scroll"))
	var cycle := 3.6
	var t := fposmod(Time.get_ticks_msec() / 1000.0, cycle)
	for n in [[0.5, "d"], [0.95, "d"], [1.4, "k"], [1.85, "d"], [2.3, "k"], [2.75, "d"], [3.2, "d"]]:
		for lap in [0.0, cycle]:
			var nx: float = jx + (n[0] + lap - t) * speed
			if nx < lane.position.x + 70.0 or nx > lane.end.x - 10.0:
				continue
			var col: Color = Player.C_DON if n[1] == "d" else Player.C_KA
			rv.draw_circle(Vector2(nx, cy), 19.0, col, true, -1, true)
			rv.draw_arc(Vector2(nx, cy), 19.0, 0.0, TAU, 32, Color(0.05, 0.06, 0.09), 3.0, true)
