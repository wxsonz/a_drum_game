class_name SettingsPage
extends Control
## Settings (F4 in the song list), in the street-print look (mockup E): a stack of index cards on the dark
## wall, one per section, fanned a little, each showing only its tab; the section in focus is the top card,
## big and readable. On the card, the setting being changed is the hero: its label in small capitals, its
## value printed very large on a slab of the cover's colour, its control under that; the rest of the section
## is the card's index, small, each line showing its own value. Everything is saved as you change it.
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
## PgUp / PgDn or 1-8 section · Esc / F4 back (main.gd). Mouse: click a line or a tab (a switch line flips, a
## choice's value steps on), drag the hero's slider, wheel over the index.
##
## Drawing is retained: the wall, its foot line, the card (tabs, paper, hero slab, halftone) and the index are
## canvas items whose _draw runs only when what they show changed, so an idle screen draws nothing per frame;
## the one per-frame layer is the Timing preview lane (a lane and up to eight discs). Per frame the page costs
## that lane's draw on the Timing card and, on every card, one signature of the values it prints (a dict hash
## and eight short strings, 20 times a second) so a value changed elsewhere shows here too. The halftone is the
## kit's baked texture (UI.halftone_in bakes a shape once, then it is one textured polygon), so it costs one
## polygon on a redraw and nothing while idle.

signal calibrate
signal open_skin_page
signal skin_chosen(value: String)
signal load_skin(dir: bool)
signal stats_changed(on: bool)
signal fullscreen_changed

## the design sheet: 1280 x 720, scaled to the window and centred (stretch "canvas_items" already scales
## the canvas, so this only matters for a window of another shape)
const DW := 1280.0
const DH := 720.0

const TAB_X := 30.0  ## a section's tab on the wall
const TAB_Y := 104.0
const TAB_W := 282.0
const TAB_H := 46.0
const TAB_STEP := 55.0

const CARD_AT := Vector2(300.0, 76.0)  ## the top card's top-left corner
const CARD_SIZE := Vector2(946.0, 610.0)
const LEAN := 22.0  ## its foot is pushed left this far: the shared slant of the print screens
const PAD := 44.0  ## its inner margin

const HERO_X0 := 846.0  ## the hero slab, in the card's right column
const HERO_X1 := 1224.0
const HERO_Y0 := 104.0
const HERO_Y1 := 486.0
const HERO_LEAN := 18.0

const ROWS_X := 344.0  ## the index: the card's left column
const ROWS_Y := 200.0
const ROWS_W := 456.0
const ROWS_H := 446.0

const HERO_STEPS := [132, 112, 96, 80, 64, 52, 44]  ## the value's size, from the largest that fits
const BPM := 120.0  ## the preview's song: the play lane's speed at scroll 1× is 500 px/s

var browser: Browser  ## the practice speed lives there
var practice_from := 1  ## the measure range for the next song (not saved, as before)
var practice_to := 0
var skin_value := "builtin"  ## the base skin in use (main keeps it up to date)
var cat := 0
var row := 0  ## focused row, an index into the visible rows of the section
var font: Font
var rows_view: Control  ## the card's index: clipped, and its own retained layer
var _lane: Control  ## the Timing preview: the one thing that redraws every frame
var _wall: Control  ## the dark wall and what is printed on it (behind everything)
var _foot: Control  ## its foot line (the keys, the promise), over the cards' shadows
var _cover = null
var _cats: Array = []
var _skins: Array = []  ## [[label, value]]
var _custom := {"bh": 0.7, "bs": 0.6, "ah": 0.12, "as": 0.8}  ## the "custom" theme as hue / saturation sliders
var _hp: Array = []  ## [Rect2, kind, row, arg] of the card, in page px, from its last draw
var _hr: Array = []  ## and of the index
var _hits: Array = []  ## the two, the index after the card (later = on top)
var _hover := ""
var _drag := -1  ## the slider being dragged (a visible row)
var _sy := 0.0  ## the index scrolls (eased) and where it is going
var _sy_t := 0.0
var _anim := {}  ## switch label -> 0..1 knob position
var _dt := 0.016
var _dirty := true  ## something changed: the retained layers draw again on the next drawn frame
var _u := 1.0  ## the design sheet -> the window
var _ox := 0.0
var _oy := 0.0
var _open_t := 0.0
var _test_at := 0.0  ## when the test hit should sound (typing a number shouldn't machine-gun it)
var _tests: Dictionary = {}
var _key_slot := 0  ## which drum key the Keys row is on
var _capture := -1  ## the drum key waiting for its new key to be pressed, -1 none
var _hero_geo := {}  ## text + width -> how the hero sets it (see _hero_geometry)
var _sig := 0  ## hash of every value the page shows: a change made elsewhere redraws it
var _sig_t := 0.0  ## and how long since it was last compared


func _ready() -> void:
	font = ThemeDB.fallback_font
	var vp := get_viewport()
	size = vp.get_visible_rect().size
	vp.size_changed.connect(func():
		size = vp.get_visible_rect().size
		_fit())
	mouse_filter = Control.MOUSE_FILTER_STOP
	_wall = Control.new()
	_wall.show_behind_parent = true
	_wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wall.draw.connect(_draw_wall)
	add_child(_wall)
	rows_view = Control.new()
	rows_view.clip_contents = true
	rows_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows_view.draw.connect(_draw_rows)
	add_child(rows_view)
	_lane = Control.new()
	_lane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lane.visible = false
	_lane.draw.connect(_draw_lane)
	rows_view.add_child(_lane)
	# the wall's foot line, over everything: a card's shadow lies on the wall's foot and dimmed it
	_foot = Control.new()
	_foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foot.draw.connect(_draw_foot)
	add_child(_foot)
	for color in ["d", "k"]:
		var p := AudioStreamPlayer.new()
		p.stream = Sounds.drum(color)
		p.bus = "Drum"
		add_child(p)
		_tests[color] = p
	_build()
	_fit()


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
	_sig = _signature()
	_sig_t = 0.0
	_dirty = true


func refresh_skins() -> void:
	_skins = TaikoSkin.available()
	_dirty = true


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


## the rows of the current section that are showing now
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
	_dirty = true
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
	_dirty = true


func _step_theme(d: int) -> void:
	var names := _themes()
	_pick_theme(names[posmod(names.find(Palette.theme_name) + d, names.size())])
	_dirty = true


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
			_dirty = true
		"choice":
			_step_choice(r, d)
		"themes":
			_step_theme(d)
		"layouts":
			_step_layout(d)
		"keys":
			_key_slot = posmod(_key_slot + d, 4)
			_dirty = true


func _activate() -> void:
	var rows := _vis()
	if row >= rows.size():
		return
	var r: Dictionary = rows[row]
	match r.t:
		"toggle":
			r.write.call(not r.read.call())
			_dirty = true
		"choice":
			_step_choice(r, 1)
		"themes":
			_step_theme(1)
		"layouts":
			_step_layout(1)
		"keys":
			_capture = _key_slot
			_dirty = true
		"action":
			r.fn.call()


func _step_layout(d: int) -> void:
	var l: Array = History.LAYOUTS
	Settings.set_v("layout", l[posmod(l.find(Settings.layout()) + d, l.size())])
	_dirty = true


## The next key pressed becomes drum key `_capture`. A key already in use swaps places with it, so no
## two drum keys share one. Esc cancels; Esc and the function keys can't be drum keys, they do other things.
func _capture_key(code: int) -> void:
	var slot := _capture
	_capture = -1
	_dirty = true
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
		_dirty = true


func _ensure_row_visible() -> void:
	var lay := _layout()
	if row >= lay.ys.size():
		return
	var top: float = lay.ys[row]
	var bottom: float = top + _row_h(_vis()[row])
	if top - 8.0 < _sy_t:
		_sy_t = maxf(0.0, top - 8.0)
	elif bottom + 8.0 > _sy_t + ROWS_H:
		_sy_t = bottom + 8.0 - ROWS_H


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
				_dirty = true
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


## page px -> design px
func _to_sheet(p: Vector2) -> Vector2:
	return (p - Vector2(_ox, _oy)) / _u


func _hit_at(pos: Vector2) -> Variant:
	for i in range(_hits.size() - 1, -1, -1):  # later = on top
		if _hits[i][0].has_point(pos):
			return _hits[i]
	return null


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h = _hit_at(event.position)
		var was := _hover
		_hover = "%s:%s" % [h[1], h[2]] if h != null else ""
		if _hover != was:
			_dirty = true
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
			var span := maxf(0.0, _layout().total - ROWS_H)
			_sy_t = clampf(_sy_t + (-60.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 60.0), 0.0, span)
			_dirty = true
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
			_dirty = true
		"toggle":
			row = h[2]
			rows[row].write.call(not rows[row].read.call())
			_dirty = true
		"prev", "next":
			row = h[2]
			_step_choice(rows[row], -1 if h[1] == "prev" else 1)
		"action":
			row = h[2]
			rows[row].fn.call()
		"theme":
			row = h[2]
			_pick_theme(_themes()[h[3]])
			_dirty = true
		"layout_pick":
			row = h[2]
			Settings.set_v("layout", History.LAYOUTS[h[3]])
			_dirty = true
		"key_slot":
			row = h[2]
			_key_slot = h[3]
			_capture = h[3]
			_dirty = true
		"row":
			row = h[2]
			if h[3] == "toggle":
				rows[row].write.call(not rows[row].read.call())
			elif h[3] == "step":
				_step_choice(rows[row], 1)
			_dirty = true


func _drag_to(x: float) -> void:
	var rows := _vis()
	if _drag < 0 or _drag >= rows.size():
		return
	var r: Dictionary = rows[_drag]
	for h in _hits:
		if h[1] == "slider" and h[2] == _drag:
			var track: Rect2 = h[3]
			_set_slider(r, lerpf(r.lo, r.hi, clampf((_to_sheet(Vector2(x, 0.0)).x - track.position.x) / maxf(1.0, track.size.x), 0.0, 1.0)))
			return


func _process(delta: float) -> void:
	if not visible:
		return
	_dt = delta
	_open_t = minf(1.0, _open_t + delta / 0.22)
	modulate = Color(1, 1, 1, 1.0 - pow(1.0 - _open_t, 3.0))
	var sy := lerpf(_sy, _sy_t, minf(1.0, delta * 14.0))
	if absf(sy - _sy) > 0.01:
		_sy = sy
		_dirty = true
	if _test_at > 0.0 and Time.get_ticks_msec() / 1000.0 >= _test_at:
		_test_at = 0.0
		_test()
	# a value changed elsewhere (F11, F3, an offset from the calibration) must show here too: the page
	# only redraws on _dirty, so its own copy of everything it prints is compared, 20 times a second
	_sig_t += delta
	if _sig_t >= 0.05:
		var sig := _signature()
		_sig_t = 0.0
		if sig != _sig:
			_sig = sig
			_dirty = true
	if _dirty and Settings.render_due:
		_dirty = false
		_hp.clear()
		_hr.clear()
		queue_redraw()
		rows_view.queue_redraw()
	if _lane.visible:  # the one thing that moves every frame
		_lane.queue_redraw()


## A cheap picture of everything the page prints that it does not own: the stored settings (F11 writes the
## fullscreen flag, F3 the overlay, the calibration the offset) and the eight tab summaries (practice range,
## the list's speed, the skin in use). Compared in _process; a change redraws the retained layers.
func _signature() -> int:
	var s := hash(Settings.values)
	for c in _cats:
		s = hash([s, c.summary.call()])
	return s


# ---------- the sheet ----------

func _fit() -> void:
	_u = maxf(0.35, minf(size.x / DW, size.y / DH))
	_ox = (size.x - DW * _u) / 2.0
	_oy = (size.y - DH * _u) / 2.0
	_wall.size = size
	_wall.queue_redraw()
	_foot.size = size
	_foot.queue_redraw()
	rows_view.position = Vector2(_ox + ROWS_X * _u, _oy + ROWS_Y * _u)
	rows_view.size = Vector2(ROWS_W * _u, ROWS_H * _u)
	_hero_geo.clear()
	_dirty = true


## the top card's paper: a slab whose foot is pushed left by LEAN
func _card_pts(at: Vector2, sz: Vector2) -> PackedVector2Array:
	return PackedVector2Array([at, at + Vector2(sz.x, 0.0), at + Vector2(sz.x - LEAN, sz.y), at + Vector2(-LEAN, sz.y)])


## where the top card's left edge is, at height y: a tab's click ends there, so a click on the card is the card's
func _card_edge(y: float) -> float:
	return CARD_AT.x - LEAN * (y - CARD_AT.y) / CARD_SIZE.y


## the colour the hero's slab is printed in: the song cover's, or a plain grey when nothing is playing
func _tint() -> Color:
	if _cover == null or _cover.size() <= 2:
		return Palette.PRINT_GREY
	var c := Color(_cover[2])
	# ink is printed on it: a dark cover's colour is lifted toward the paper so the value still reads
	if c.get_luminance() < 0.45:
		c = c.lerp(Palette.PRINT_STOCK, 0.55)
	return c


## the slab's dots: small at its top left, full at its foot, and darker as they grow
func _hero_ramp() -> Vector3:
	var w := HERO_X1 - HERO_X0
	var h := HERO_Y1 - HERO_Y0
	var ax := 0.85 / w
	var ay := 0.55 / h
	return Vector3(ax, ay, -0.30 - ax * HERO_X0 - ay * HERO_Y0)


## How the hero sets a value: it steps down from 132 px until it sits in two lines, then it is the size
## that fits; measured once per value and width.
func _hero_geometry(text: String) -> Dictionary:
	var key := "%f|%s" % [HERO_X1 - HERO_X0, text]
	var hit = _hero_geo.get(key)
	if hit != null:
		return hit
	if _hero_geo.size() > 200:
		_hero_geo.clear()
	var width := (HERO_X1 - HERO_X0) - 96.0
	var height := 194.0  ## between the label and the control
	var geo := {}
	for sz in HERO_STEPS:
		var lines := UI.wrap(text, width, sz, UI.NUM)
		var fits := lines.size() <= 2 and not lines.is_empty()
		for l in lines:
			fits = fits and UI.tw(l, sz, UI.NUM) <= width
		fits = fits and lines.size() * sz * 1.02 <= height
		if fits:
			geo = {"sz": sz, "lines": lines}
			break
	if geo.is_empty():
		var one := UI.fit(text, width, 44, UI.NUM)
		geo = {"sz": 44, "lines": [one]}
	_hero_geo[key] = geo
	return geo


func _value_text(r: Dictionary) -> String:
	match r.t:
		"slider":
			return r.fmt.call(float(r.read.call()))
		"toggle":
			return "ON" if bool(r.read.call()) else "OFF"
		"choice":
			var items: Array = r["items"].call()
			var cur: Variant = r.read.call()
			for e in items:
				if e[1] == cur:
					return String(e[0])
			return "—"
		"action":
			return r.button
		"layouts":
			return Settings.layout().to_upper()
		"keys":
			return Settings.keys_text()
		"themes":
			return Palette.theme_name
	return ""


## the item of a choice row that is showing (-1 none)
func _choice_index(r: Dictionary) -> int:
	var items: Array = r["items"].call()
	var cur: Variant = r.read.call()
	for k in items.size():
		if items[k][1] == cur:
			return k
	return -1


func _row_h(r: Dictionary) -> float:
	match r.t:
		"head": return 32.0
		"note": return 10.0 + 19.0 * UI.wrap(r.text, ROWS_W - 20.0, 13).size()
		"preview": return 148.0
	return 40.0


func _layout() -> Dictionary:
	var ys: Array = []
	var y := 4.0
	for r in _vis():
		ys.append(y)
		y += _row_h(r)
	return {"ys": ys, "total": y + 4.0}


# ---------- drawing: the wall ----------

func _draw_wall() -> void:
	_wall.draw_set_transform(Vector2(_ox, _oy), 0.0, Vector2(_u, _u))
	_wall.draw_rect(Rect2(-_ox / _u, -_oy / _u, size.x / _u, size.y / _u), Palette.PRINT_INK)
	# printed dots along the wall's foot on the left, under the tabs: the only texture on the wall
	var patch := UI.slab_pts(-40.0, 560.0, 268.0, 720.0, 30.0)
	UI.halftone_in(_wall, patch, 13.0, 5.0, Vector3(0.0, 1.6 / 300.0, -0.55), Color(Palette.PRINT_PAPER, 0.12))
	# the brand
	UI.fill(_wall, UI.slab_pts(TAB_X, 34.0, TAB_X + 22.0, 38.0, 4.0), Palette.PRINT_PAPER)
	UI.text(_wall, "TAIKO PRACTICE", Vector2(TAB_X + 30.0, 40.0), 11, Color(Palette.PRINT_PAPER, 0.85), UI.CAPS)


## the wall's foot: the keys, and the promise. Its own layer, over the cards' shadows: a shadow that fell on
## the wall's foot used to grey out the top of the key caps under the card.
func _draw_foot() -> void:
	_foot.draw_set_transform(Vector2(_ox, _oy), 0.0, Vector2(_u, _u))
	var x := TAB_X
	for hint in [["↑↓", "Row"], ["←→", "Change"], ["Shift", "Coarse"], ["Enter", "Switch"], ["Tab", "Section"], ["Esc", "Back"]]:
		x = UI.keycap(_foot, hint[0], hint[1], x, DH - 14.0, Color(Palette.PRINT_PAPER, 0.9), Color(Palette.PRINT_GREY, 0.8))
	UI.text(_foot, "SAVED AS YOU CHANGE THEM", Vector2(DW - TAB_X, DH - 14.0), 10, Color(Palette.PRINT_GREY, 0.75), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


# ---------- drawing: the card ----------

func _draw() -> void:
	_hp.clear()
	draw_set_transform(Vector2(_ox, _oy), 0.0, Vector2(_u, _u))
	var ink := Palette.PRINT_INK
	# 1. the stack: the paper edges of the cards under the top one, fanned a little (they show above and
	# left of the top card; the top card's own shadow falls the other way). They share the top card's lean
	# and are only moved: a turned under-card has its edges antialiased differently and the left side
	# came out as a stair of small steps.
	for k in 3:
		var at := CARD_AT + Vector2(-9.0 - k * 7.0, -7.0 - k * 6.0)
		UI.fill(self, _card_pts(at, CARD_SIZE), Color(Palette.PRINT_STOCK, 0.30 - k * 0.08))
	# 2. the tabs, before the card, so their right ends slide under it
	for i in _cats.size():
		_draw_tab(i)
	# 3. the top card: its shadow, then the paper
	UI.fill(self, _card_pts(CARD_AT + Vector2(13.0, 14.0), CARD_SIZE), Color(0, 0, 0, 0.5))
	var card := _card_pts(CARD_AT, CARD_SIZE)
	UI.fill(self, card, Palette.PRINT_STOCK)
	UI.outline(self, card, Color(ink, 0.12), 1.0)
	# 4. what the card says: which section, its name, its live summary
	var c: Dictionary = _cats[cat]
	UI.text(self, "%02d / %02d" % [cat + 1, _cats.size()], Vector2(ROWS_X, 112.0), 11, Color(ink, 0.55), UI.CAPS)
	UI.text(self, c.name, Vector2(ROWS_X, 160.0), 46, ink, UI.BOLD)
	UI.text(self, UI.fit(c.summary.call(), ROWS_W, 15), Vector2(ROWS_X, 188.0), 15, Color(ink, 0.62))
	# 5. the hero: the setting being changed, on its slab of the cover's colour
	_draw_hero()
	# 6. what the section is for, along the card's foot
	var dl := UI.wrap(c.desc, CARD_SIZE.x - 2.0 * PAD - 60.0, 14)
	var last := CARD_AT.y + CARD_SIZE.y - 32.0
	for k in dl.size():
		UI.text(self, dl[k], Vector2(ROWS_X, last - float(dl.size() - 1 - k) * 19.0), 14, Color(ink, 0.5))
	_hits = _hp + _hr
	_place_lane()


func _draw_tab(i: int) -> void:
	var ink := Palette.PRINT_INK
	var c: Dictionary = _cats[i]
	var on := i == cat
	var hov := _hover == "cat:%d" % i
	var fan := -3.0 * i  # one step per tab, the same for every one: a fan, not a stair that shifts with the focus
	var rect := Rect2(TAB_X + fan, TAB_Y + i * TAB_STEP, TAB_W - fan, TAB_H)
	# the clickable part ends at the card's edge: what slides under the card is not the tab's
	var edge := _card_edge(rect.get_center().y) - 2.0
	var hx := rect.position.x - 2.0
	_hit_sheet(Rect2(hx, rect.position.y - 2.0, maxf(6.0, edge - hx), rect.size.y + 4.0), "cat", i, 0)
	var pts := UI.slab_pts(rect.position.x, rect.position.y, rect.end.x, rect.end.y, 6.0)
	UI.fill(self, UI.moved(pts, Vector2(3.0, 4.0)), Color(0, 0, 0, 0.4))
	UI.fill(self, pts, ink if on else Color(Palette.PRINT_STOCK, 0.92 if hov else 0.86))
	var fg := Palette.PRINT_STOCK if on else ink
	UI.text(self, "%02d" % (i + 1), Vector2(rect.position.x + 18.0, rect.position.y + 30.0), 15, Color(fg, 0.9 if on else 0.55), UI.NUM)
	UI.text(self, c.name, Vector2(rect.position.x + 56.0, rect.position.y + 25.0), 19, fg, UI.BOLD if on else UI.REG)
	if on:
		UI.text(self, UI.fit(c.summary.call(), rect.size.x - 70.0, 12), Vector2(rect.position.x + 56.0, rect.position.y + 41.0), 12, Color(fg, 0.7))
	elif hov:
		UI.fill(self, UI.slab_pts(rect.end.x - 30.0, rect.position.y + 12.0, rect.end.x - 22.0, rect.end.y - 12.0, 4.0), Color(ink, 0.5))


func _draw_hero() -> void:
	var ink := Palette.PRINT_INK
	var rows := _vis()
	var slab := UI.slab_pts(HERO_X0, HERO_Y0, HERO_X1, HERO_Y1, HERO_LEAN)
	var col := _tint()
	UI.fill(self, UI.moved(slab, Vector2(6.0, 7.0)), Color(0, 0, 0, 0.28))
	UI.fill(self, slab, col)
	UI.halftone_in(self, slab, 15.0, 6.0, _hero_ramp(), Palette.ink_tinted(col))
	if rows.is_empty() or row >= rows.size():
		return
	var r: Dictionary = rows[row]
	UI.text(self, String(r.label).to_upper(), Vector2(HERO_X0 + 30.0, HERO_Y0 + 40.0), 12, Color(ink, 0.75), UI.CAPS)
	# the value: as large as the slab takes, centred between its label and its control
	var geo := _hero_geometry(_value_text(r))
	var sz: int = geo.sz
	var n: int = geo.lines.size()
	var cx := (HERO_X0 + HERO_X1) * 0.5 - HERO_LEAN * 0.5
	var mid := ((HERO_Y0 + 72.0) + (HERO_Y1 - 116.0)) * 0.5
	var lead := float(sz) * 1.02
	var first := mid - float(n - 1) * lead * 0.5 + float(sz) * 0.35
	for k in n:
		UI.text(self, geo.lines[k], Vector2(cx, first + float(k) * lead), sz, ink, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	_draw_hero_control(r)


## the control of the setting in focus, in the slab's foot: its own kind, the same hit as before
func _draw_hero_control(r: Dictionary) -> void:
	var ink := Palette.PRINT_INK
	var stock := Palette.PRINT_STOCK
	match r.t:
		"slider":
			var f := inverse_lerp(r.lo, r.hi, float(r.read.call()))
			var tx := HERO_X0 + 46.0
			var tw := (HERO_X1 - HERO_X0) - 92.0
			var ty := HERO_Y1 - 72.0
			if r.has("track"):  # a colour gradient to choose from
				var segs := 24
				for k in segs:
					var a := float(k) / segs
					var b := float(k + 1) / segs
					UI.fade_h(self, Rect2(tx + a * tw, ty - 5.0, tw / segs + 0.7, 10.0), r.track.call(a), r.track.call(b))
				self.draw_rect(Rect2(tx, ty - 5.0, tw, 10.0), Color(ink, 0.35), false, 1.0)
			else:
				self.draw_rect(Rect2(tx, ty - 3.0, tw, 6.0), Color(ink, 0.2))
				self.draw_rect(Rect2(tx, ty - 3.0, tw * f, 6.0), ink)
			UI.text(self, r.fmt.call(r.lo), Vector2(tx, ty + 28.0), 10, Color(ink, 0.55), UI.CAPS)
			UI.text(self, r.fmt.call(r.hi), Vector2(tx + tw, ty + 28.0), 10, Color(ink, 0.55), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
			var kx := tx + tw * f
			var hot := _drag == row or _hover == "slider:%d" % row
			self.draw_circle(Vector2(kx, ty), 12.0 if hot else 10.0, ink, true, -1, true)
			self.draw_circle(Vector2(kx, ty), 8.0 if hot else 6.5, stock, true, -1, true)
			_hit_sheet(Rect2(tx - 14.0, ty - 22.0, tw + 28.0, 46.0), "slider", row, Rect2(tx, ty, tw, 6.0))
		"toggle":
			var on := bool(r.read.call())
			var target := 1.0 if on else 0.0
			var a: float = move_toward(_anim.get(r.label, target), target, _dt * 9.0)
			_anim[r.label] = a
			if absf(a - target) > 0.004 and Settings.render_due:
				_dirty = true
			var bw := 96.0
			var sw := Rect2(HERO_X1 - 48.0 - bw, HERO_Y1 - 92.0, bw, 40.0)
			UI.fill(self, UI.slab_pts(sw.position.x, sw.position.y, sw.end.x, sw.end.y, 7.0), Color(ink, 0.16 + 0.62 * a))
			var kw := 32.0
			var kx2 := lerpf(sw.position.x + 5.0, sw.end.x - 5.0 - kw, a)
			self.draw_rect(Rect2(kx2, sw.position.y + 5.0, kw, sw.size.y - 10.0), Color(ink, 0.9) if a < 0.5 else stock)
			UI.text(self, "ON" if on else "OFF", Vector2(sw.position.x - 16.0, sw.get_center().y + 5.0), 12, Color(ink, 0.85), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
			_hit_sheet(Rect2(sw.position.x - 22.0, sw.position.y - 10.0, sw.size.x + 34.0, sw.size.y + 20.0), "toggle", row)
		"choice":
			var items: Array = r["items"].call()
			var cur := _choice_index(r)
			var cx := (HERO_X0 + HERO_X1) * 0.5 - HERO_LEAN * 0.5
			for side in 2:
				var ax := HERO_X0 + 52.0 if side == 0 else HERO_X1 - 52.0
				var hot: bool = _hover == ("prev:%d" % row if side == 0 else "next:%d" % row)
				UI.text(self, "◂" if side == 0 else "▸", Vector2(ax, HERO_Y1 - 62.0), 26, Color(ink, 1.0 if hot else 0.75), UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
			UI.text(self, "%d / %d" % [cur + 1, items.size()], Vector2(cx, HERO_Y1 - 64.0), 12, Color(ink, 0.65), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
			_hit_sheet(Rect2(HERO_X0 + 26.0, HERO_Y1 - 96.0, 56.0, 56.0), "prev", row)
			_hit_sheet(Rect2(HERO_X1 - 82.0, HERO_Y1 - 96.0, 56.0, 56.0), "next", row)
		"action":
			var b := Rect2(HERO_X0 + 52.0, HERO_Y1 - 92.0, (HERO_X1 - HERO_X0) - 104.0, 46.0)
			UI.fill(self, UI.slab_pts(b.position.x, b.position.y, b.end.x, b.end.y, 10.0), ink)
			UI.text(self, r.button, Vector2(b.position.x + 16.0, b.position.y + 28.0), 11, Color(stock, 0.95), UI.CAPS)
			if r.key != "":
				UI.text(self, r.key, Vector2(b.end.x - 16.0, b.position.y + 28.0), 11, Color(stock, 0.8), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
			_hit_sheet(b, "action", row)
		"layouts":
			var names: Array = History.LAYOUTS
			var cols := 3
			var cwd := ((HERO_X1 - HERO_X0) - 92.0) / cols
			var y0 := HERO_Y1 - 108.0
			for k in names.size():
				var name: String = names[k]
				var rr := Rect2(HERO_X0 + 46.0 + (k % cols) * cwd, y0 + (k / cols) * 38.0, cwd, 34.0)
				var on2 := name == Settings.layout()
				_layout_discs(self, name, rr.position.x + 2.0, rr.position.y + 11.0, 4.6, 10.5, 1.0 if on2 else 0.85)
				UI.text(self, name.to_upper(), Vector2(rr.position.x + 48.0, rr.position.y + 15.0), 11, Color(ink, 1.0 if on2 else 0.55), UI.CAPS)
				if on2:
					self.draw_rect(Rect2(rr.position.x, rr.position.y + 23.0, rr.size.x - 12.0, 3.0), stock)
				_hit_sheet(rr, "layout_pick", row, k)
		"keys":
			var keys: Array = Settings.get_v("keys")
			var l := Settings.layout()
			var kw2 := ((HERO_X1 - HERO_X0) - 96.0) / 4.0 - 8.0
			for k in 4:
				var kx3 := HERO_X0 + 46.0 + k * (kw2 + 8.0)
				var rr := Rect2(kx3, HERO_Y1 - 118.0, kw2, 68.0)
				var waiting := _capture == k
				var focus := _key_slot == k
				UI.fill(self, UI.slab_pts(rr.position.x, rr.position.y, rr.end.x, rr.end.y, 7.0), ink if waiting else Color(ink, 0.20 if focus else 0.07))
				if focus and not waiting:
					UI.outline(self, UI.slab_pts(rr.position.x, rr.position.y, rr.end.x, rr.end.y, 7.0), Color(ink, 0.9), 2.0)
				var fg := stock if waiting else ink
				self.draw_circle(rr.position + Vector2(16.0, 16.0), 6.0, Player.C_DON if l[k] == "d" else Player.C_KA, true, -1, true)
				UI.text(self, "L" if k < 2 else "R", rr.position + Vector2(kw2 - 8.0, 20.0), 9, Color(fg, 0.7), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
				var label := "PRESS…" if waiting else UI.fit(OS.get_keycode_string(int(keys[k])), kw2 - 8.0, 15, UI.NUM)
				UI.text(self, label, Vector2(rr.get_center().x, rr.position.y + 50.0), 10 if waiting else 15, fg, UI.CAPS if waiting else UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
				_hit_sheet(rr, "key_slot", row, k)
		"themes":
			# two rows of four, each swatch with its name under it: "Custom" is not Night purple, and the
			# name is the only thing that says which preset a dark swatch is
			var names2 := _themes()
			var cols := 4
			var gap := 6.0
			var cell := ((HERO_X1 - HERO_X0) - 48.0 - gap * (cols - 1)) / cols
			for k in names2.size():
				var name: String = names2[k]
				var rr := Rect2(HERO_X0 + 24.0 + (k % cols) * (cell + gap), HERO_Y1 - 102.0 + (k / cols) * 46.0, cell, 26.0)
				var on3 := name == Palette.theme_name
				var bg := Color(Palette.PRESETS[name][0]) if name != "Custom" else Color.from_hsv(_custom.bh, _custom.bs, 0.14)
				var ac := Color(Palette.PRESETS[name][1]) if name != "Custom" else Color.from_hsv(_custom.ah, _custom.as, 1.0)
				self.draw_rect(rr, bg.lightened(0.05))
				self.draw_rect(rr, ink if on3 else Color(ink, 0.22), false, 2.5 if on3 else 1.0)
				self.draw_rect(Rect2(rr.position.x + 5.0, rr.end.y - 9.0, rr.size.x - 10.0, 5.0), ac)
				UI.text(self, UI.fit(String(name).to_upper(), cell, 8, UI.CAPS), Vector2(rr.position.x, rr.end.y + 12.0), 8, Color(ink, 1.0 if on3 else 0.55), UI.CAPS)
				_hit_sheet(rr, "theme", row, k)
	# the first two keys that work here, under the slab on the paper's own ink
	var x := HERO_X0 + 6.0
	for pair in _row_keys(r.t):
		x = _cap(self, pair[0], pair[1], x, HERO_Y1 + 30.0)
	# the focused setting's own hint, under the keys
	if String(r.get("hint", "")) != "":
		var lines := UI.wrap(r.hint, (HERO_X1 - HERO_X0) - 20.0, 14)
		for k in lines.size():
			UI.text(self, lines[k], Vector2(HERO_X0 + 6.0, HERO_Y1 + 66.0 + k * 19.0), 14, Color(ink, 0.62))


## the keys that work on a control
func _row_keys(t: String) -> Array:
	match t:
		"slider": return [["←→", "Change"], ["Shift", "×10"]]
		"toggle": return [["Enter", "Switch"]]
		"choice": return [["←→", "Pick"]]
		"action": return [["Enter", "Press"]]
		"themes": return [["←→", "Theme"]]
		"layouts": return [["←→", "Layout"]]
		"keys": return [["←→", "Slot"], ["Enter", "Re-key"]]
	return []


## a key cap in ink on paper (UI.keycap draws white, for the wall); returns the x after it
func _cap(ci: CanvasItem, key: String, label: String, x: float, y: float) -> float:
	var ink := Palette.PRINT_INK
	var w := maxf(22.0, UI.tw(key, 11, UI.CAPS) + 14.0)
	var r := Rect2(x, y - 15.0, w, 19.0)
	ci.draw_rect(r, Color(ink, 0.08))
	ci.draw_rect(r, Color(ink, 0.45), false, 1.0)
	UI.text(ci, key, Vector2(x + w / 2.0, y), 11, Color(ink, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	var lw := UI.tw(label, 12)
	UI.text(ci, label, Vector2(x + w + 7.0, y), 12, Color(ink, 0.6))
	return x + w + 7.0 + lw + 14.0


# ---------- drawing: the index ----------

## a hit area of the card's sheet (design px), kept in the page's px
func _hit_sheet(r: Rect2, kind: String, idx: int, arg: Variant = 0) -> void:
	_hp.append([Rect2(Vector2(_ox, _oy) + r.position * _u, r.size * _u), kind, idx, arg])


## a hit area of the index, in the index's own design px, kept in the page's px
func _hit_row(r: Rect2, kind: String, idx: int, arg: Variant = 0) -> void:
	_hr.append([Rect2(Vector2(_ox, _oy) + (Vector2(ROWS_X, ROWS_Y) + r.position) * _u, r.size * _u), kind, idx, arg])


func _draw_rows() -> void:
	var rv := rows_view
	_hr.clear()
	rv.draw_set_transform(Vector2.ZERO, 0.0, Vector2(_u, _u))
	var rows := _vis()
	if not rows.is_empty():
		row = clampi(row, 0, rows.size() - 1)
		var lay := _layout()
		_sy_t = clampf(_sy_t, 0.0, maxf(0.0, lay.total - ROWS_H))
		for i in rows.size():
			var y: float = lay.ys[i] - _sy
			var h := _row_h(rows[i])
			if y + h < 0.0 or y > ROWS_H:
				continue
			_draw_row(rv, rows[i], i, y, h)
	_hits = _hp + _hr


func _draw_row(rv: Control, r: Dictionary, i: int, y: float, h: float) -> void:
	var ink := Palette.PRINT_INK
	var stock := Palette.PRINT_STOCK
	match r.t:
		"head":
			var t := String(r.text).to_upper()
			UI.text(rv, t, Vector2(2.0, y + 22.0), 11, Color(ink, 0.55), UI.CAPS)
			rv.draw_line(Vector2(UI.tw(t, 11, UI.CAPS) + 14.0, y + 18.0), Vector2(ROWS_W - 4.0, y + 18.0), Color(ink, 0.22), 1.0)
			return
		"note":
			var lines := UI.wrap(r.text, ROWS_W - 16.0, 13)
			for k in lines.size():
				UI.text(rv, lines[k], Vector2(2.0, y + 18.0 + k * 19.0), 13, Color(ink, 0.6))
			return
		"preview":
			return  # the lane is its own layer, placed by _place_lane
	var v: String = _value_text(r)
	var foc := i == row
	var hov := _hover == "row:%d" % i
	var rect := Rect2(0.0, y, ROWS_W, h - 6.0)
	# a switch is one click, as it was: the row itself; a choice steps on a click on its value
	_hit_row(rect, "row", i, "toggle" if r.t == "toggle" else "")
	if foc:
		UI.fill(rv, UI.slab_pts(rect.position.x, rect.position.y, rect.end.x, rect.end.y, 6.0), ink)
	elif hov:
		UI.fill(rv, UI.slab_pts(rect.position.x, rect.position.y, rect.end.x, rect.end.y, 6.0), Color(ink, 0.09))
		rv.draw_rect(Rect2(rect.position.x, rect.position.y + 5.0, 3.0, rect.size.y - 10.0), Color(ink, 0.6))
	var fg := stock if foc else ink
	UI.text(rv, r.label, Vector2(14.0, rect.position.y + 24.0), 15, Color(fg, 1.0 if foc else 0.95))
	# the value gets what the label leaves: a long one is cut, never printed over its label
	var lw := UI.tw(r.label, 15)
	var vw := maxf(24.0, rect.size.x - 14.0 - lw - 24.0 - 12.0)
	v = UI.fit(v, vw, 16, UI.NUM)
	UI.text(rv, v, Vector2(rect.end.x - 14.0, rect.position.y + 24.0), 16, Color(fg, 0.95) if foc else Color(ink, 0.85), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	if r.t == "choice":
		var vx := rect.end.x - 14.0 - UI.tw(v, 16, UI.NUM)
		_hit_row(Rect2(vx - 6.0, rect.position.y, rect.end.x - vx + 6.0, rect.size.y), "row", i, "step")


## where the preview lane sits in the index, and whether it is on screen at all
func _place_lane() -> void:
	var rows := _vis()
	var lay := _layout()
	var at := -1.0
	for i in rows.size():
		if rows[i].t == "preview":
			at = lay.ys[i] - _sy + 30.0
	if at < 0.0 or at > ROWS_H:
		_lane.visible = false
		return
	if not _lane.visible:
		_lane.visible = true
		_lane.queue_redraw()
	_lane.position = Vector2(2.0 * _u, at * _u)
	_lane.size = Vector2((ROWS_W - 12.0) * _u, 118.0 * _u)


## the lane the notes run down at the scroll speed that is set: a dark card on the paper, the judge mark,
## and the notes crossing it (the one layer that draws every frame)
func _draw_lane() -> void:
	var ci := _lane
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2(_u, _u))
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var w := ROWS_W - 12.0
	var lane := Rect2(0.0, 0.0, w, 96.0)
	UI.fill(ci, UI.slab_pts(lane.position.x, lane.position.y, lane.end.x, lane.end.y, 8.0), ink)
	ci.draw_rect(Rect2(lane.position.x, lane.position.y, 62.0, lane.size.y), Color(0.02, 0.02, 0.02, 0.5))
	ci.draw_line(lane.position, Vector2(lane.end.x, lane.position.y), Color(paper, 0.18), 1.0)
	ci.draw_line(Vector2(lane.position.x, lane.end.y), lane.end, Color(paper, 0.18), 1.0)
	var jx := lane.position.x + 104.0
	var cy := lane.get_center().y
	ci.draw_arc(Vector2(jx, cy), 28.0, 0.0, TAU, 40, Color(paper, 0.75), 2.5, true)
	# the play lane's speed, not a made-up one: a note travels (bpm/60) * PER_BEAT * scroll px a second
	var speed := BPM / 60.0 * Player.PER_BEAT * float(Settings.get_v("scroll"))
	var notes := [[0.05, "d"], [0.5, "d"], [0.95, "d"], [1.4, "k"], [1.85, "d"], [2.3, "k"], [2.75, "d"], [3.2, "d"]]
	var cycle := 0.45 * notes.size()  # one note every 0.45 s for exactly one lap: the lane never empties
	var t := fposmod(Time.get_ticks_msec() / 1000.0, cycle)
	for n in notes:
		for lap in [0.0, cycle]:
			var nx: float = jx + (n[0] + lap - t) * speed
			if nx < lane.position.x + 62.0 + 19.0 or nx > lane.end.x - 19.0:
				continue
			var col: Color = Player.C_DON if n[1] == "d" else Player.C_KA
			ci.draw_circle(Vector2(nx, cy), 17.0, col, true, -1, true)
			ci.draw_arc(Vector2(nx, cy), 17.0, 0.0, TAU, 32, Color(0.05, 0.06, 0.09), 3.0, true)
	UI.text(ci, "PREVIEW", Vector2(lane.position.x + 2.0, lane.end.y + 18.0), 11, Color(ink, 0.5), UI.CAPS)
	UI.text(ci, "%.1f× scroll  ·  %.2f s from the edge to the judge at %d BPM" % [float(Settings.get_v("scroll")), _lane_time(), int(BPM)],
		Vector2(lane.end.x - 2.0, lane.end.y + 18.0), 12, Color(ink, 0.6), UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)


## how long a note takes to cross the play lane at the scroll that is set: the play lane is the screen's width,
## its judge mark at Player.JUDGE_X, and a beat at BPM is PER_BEAT px at scroll 1× (1.73 s at 120 BPM, 1.0×)
func _lane_time() -> float:
	var speed := BPM / 60.0 * Player.PER_BEAT * float(Settings.get_v("scroll"))
	return (size.x - Player.JUDGE_X) / maxf(1.0, speed)


## four notes in a row: the layout, left to right. The gap in the middle is between your hands.
func _layout_discs(rv: Control, l: String, x: float, y: float, r: float, step: float, a := 1.0) -> void:
	for k in 4:
		var cx := x + k * step + (step * 0.45 if k >= 2 else 0.0)
		rv.draw_circle(Vector2(cx, y), r, Color(Player.C_DON if l[k] == "d" else Player.C_KA, a), true, -1, true)
