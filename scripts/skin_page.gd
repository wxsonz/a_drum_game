class_name SkinPage
extends Control
## The skin page, in the street-print style. The live lane lies on a sheet of paper at the top; under
## it every part that can wear another skin (lane, notes, drum, hit effects, sounds) has its own tile:
## the part drawn on its own, and a dropdown of skins under it. Hovering a choice tries it on the tile
## and on the lane. Parts left on "Same as base skin" follow the base skin (its own row), so any mix
## is a hybrid skin. The full list of parts is a drawer at the bottom: hidden, it slides up when the
## pointer reaches the bottom edge, and for a moment after a pick, saying what changed.

signal done
signal base_picked(value: String)
signal part_picked(part: String, value: String)  ## value "" = same as the base skin
signal load_requested(dir: bool)
signal song_wanted  ## the lane should play the song selected in the list (main loads it: show_song / song_failed)

const Y := 196.0  ## the preview lane's centre on this page
const PAPER_TOP := 84.0  ## the bench: a full-width sheet of paper on the ink wall
const PAPER_FOOT := 318.0
const TILES_Y := 346.0  ## the part tiles
const TILE_H := 214.0
const BASE_Y := 590.0  ## the base skin row
const DRAWER_H := 356.0  ## its rows: base and every tile
const TOAST_S := 2.4  ## how long the drawer peeks up after a pick
const PEEK_H := 58.0  ## the drawer's height when it peeks: one row
const SLIDE_S := 0.22  ## the drawer's and the bar's slide
const VIEW_H := 236.0  ## the song lane's strip (a SubViewport), centred on Y
const LOOP_S := 20.0  ## the song lane plays this long from the song's preview point, then again
const CYCLE := 5.0  ## s, the demo pattern
const SPEED := 500.0  ## px/s, as a 120 BPM song at scroll 1
const PATTERN := [[0.6, "d"], [0.85, "d"], [1.1, "k"], [1.6, "d"], [1.85, "k"], [2.1, "D"], [2.6, "K"], [3.1, "d"], [3.35, "d"]]
const ROLL := [3.7, 4.3]
const INFO := {
	"base": ["Base skin", "Everything comes from this skin unless a part below says otherwise."],
	"lane": ["Lane, left bar, judge mark", "The lane band, the bar at the left and the ring where notes are hit."],
	"notes": ["Notes, rolls, bar lines", "Don, ka, big notes, drumrolls, balloons and the measure lines."],
	"drum": ["Drum", "The drum at the left, and how its halves light up as you hit."],
	"explosion": ["Hit explosion", "The flash at the judge mark on each hit."],
	"judgement": ["Judgement text", "GOOD / OK / BAD (GREAT with the argon skin) over the judge mark."],
	"particles": ["Particles", "Rings on the drum, and the gauge flashing as hit notes land."],
	"flying": ["Flying notes", "Hit notes jump up to the gauge."],
	"hands": ["Hand labels", "R and L under the notes."],
	"sounds": ["Sounds", "Hit sounds: don, ka, big notes and combo."],
}
const ORDER := ["base", "lane", "notes", "drum", "explosion", "judgement", "particles", "flying", "hands", "sounds"]
const SHORT := {"base": "BASE", "lane": "LANE", "notes": "NOTES", "drum": "DRUM", "explosion": "EXPLOSION",
	"judgement": "JUDGEMENT", "particles": "PARTICLES", "flying": "FLYING NOTES", "hands": "HAND LABELS", "sounds": "SOUNDS"}
const TILES := ["lane", "notes", "drum", "explosion", "judgement", "particles", "flying", "hands", "sounds"]
## the tiles a skin draws (they have a skin dropdown); the rest are the game's own, on or off only
const SKINNED := ["lane", "notes", "drum", "explosion", "judgement", "sounds"]
## each tile's on/off: a setting of its own, or "" = in Settings parts_off (TaikoSkin.is_off)
const SWITCH := {"lane": "", "notes": "", "drum": "", "sounds": "", "explosion": "fx_explosion",
	"judgement": "fx_judge", "particles": "fx_rings", "flying": "fx_fly", "hands": "hands"}
const TILE_W := 224.0  ## the tile row scrolls sideways when it doesn't fit
const TILE_GAP := 16.0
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
var _shift := 0.0  ## the tile row's scroll, px (eased toward _shift_to)
var _shift_to := 0.0
var _fly: Array = []  ## the demo's hit notes on their way up: {kind, at}
var _landed := -100000  ## when the last one landed (the flash at its end, with particles)
var _click := AudioStreamPlayer.new()
var _open := ""  ## the part whose dropdown is open ("" none)
var _dd_hi := -1  ## the dropdown row the keys are on
var _drawer := 0.0  ## 0 hidden .. 1 up (eased)
var _drawer_p := 0.0  ## the drawer's progress, linear; _drawer is it eased
var _toast := ""  ## the part just picked: the drawer peeks up with only its row
var _toast_from := ""  ## what it wore before
var _toast_at := -100.0
var song_mode := false  ## the lane plays the selected song (else the demo pattern)
var _song_note := ""  ## what the song lane is doing, when it isn't playing: loading, or why not
var _song_name := ""
var _svp: SubViewport  ## the song lane: a Player in preview mode, autoplay, no sound
var _spl: Player
var _s_args: Array = []  ## [entry, parsed, course name, bar] to start it again
var _s_at := 0.0
var _s_end := 0.0
var song_title := ""  ## the song selected in the list (main sets it when the page opens)
var _audio := AudioStreamPlayer.new()  ## the song, playing under its lane
var _clock := SongClock.new()  ## the heard time of _audio, smooth (the lane follows it, as in play)
var _s_t0 := 0.0  ## where the loop starts (a bar's start), audio seconds
var _paused := false
var lane_auto := true  ## the song lane plays itself; off: you play it with your drum keys
var _hold_t := 0.0


func _ready() -> void:
	font = ThemeDB.fallback_font
	cjk = Look.load_cjk()
	_hover_opt = NONE
	var vp := get_viewport()
	size = vp.get_visible_rect().size
	vp.size_changed.connect(func(): size = vp.get_visible_rect().size)
	_click.bus = "Drum"
	add_child(_click)
	_audio.bus = "Song"
	add_child(_audio)


func open() -> void:
	visible = true
	if song_mode:
		_want_song()
	_t0 = Time.get_ticks_usec()
	_prev = 0.0
	_scroll = 0.0
	refresh()


## after the skin settings changed: rebuild what the lane shows
func refresh() -> void:
	_view = _compose(base_value, Settings.get_v("skin_parts"))
	if _spl:
		_spl.set_skin(_view)


# ---------- the song lane ----------

func _want_song() -> void:
	_drop_song()
	_song_note = "Loading the song…"
	song_wanted.emit()


## main: the song's chart is read; play a stretch of it from its preview point
func show_song(entry: Dictionary, parsed: Dictionary, course_name: String, audio: AudioStream = null) -> void:
	if not visible or not song_mode:
		return
	_drop_song()
	var course: Dictionary = parsed.courses[0]
	for c in parsed.courses:
		if c.name == course_name or (course_name == "Ura" and c.name == "Edit"):
			course = c
	var t0 := float(entry.get("pv", 0.0)) if entry.get("pv") != null else 0.0
	var bar := 1
	_s_t0 = 0.0
	for m in course.get("measures", []):
		if float(m.t) <= t0:
			bar = int(m.m)
			_s_t0 = float(m.t)  # the loop starts on the bar: the audio and the run start together
	_audio.stream = audio
	_paused = false
	_svp = SubViewport.new()
	_svp.size = Vector2i(int(size.x), int(VIEW_H))
	_svp.transparent_bg = true
	_svp.disable_3d = true
	_svp.gui_disable_input = true
	_svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_svp)
	_spl = Player.new()
	_spl.preview = true
	_spl.preview_bare = true
	_spl.preview_drum = true
	_spl.autoplay = lane_auto
	_spl.preview_play = true  # its sounds are the skin's: you hear what you pick
	_spl.preview_clock = _clock
	_spl.position = Vector2(0.0, VIEW_H / 2.0 - Player.LANE_Y)
	_svp.add_child(_spl)
	_spl.set_skin(_view)
	_spl.preview_chart = FileAccess.get_file_as_bytes(Settings.library.path_join(str(entry.get("tja", ""))))  # a preview opens the core on bytes
	_s_args = [entry, parsed, course_name, bar]
	_song_name = str(entry.get("title", ""))
	_song_note = ""
	_restart_song()


func song_failed(why: String) -> void:
	_drop_song()
	_song_note = why


func _restart_song() -> void:
	_spl.results = null
	_spl.setup(_s_args[0], _s_args[1], _s_args[2], null)
	_spl.start({"from": _s_args[3], "to": 0, "speed": 1.0, "lead": 0.0})
	if _spl.run == null or _spl.core == null:
		song_failed("The core would not open this chart")
		return
	_spl.preview_step(0.0)  # the run's first tick: the core says where it starts
	_s_at = _spl.preview_start_s()
	_spl.preview_step(_s_at)
	_s_end = _s_at + LOOP_S
	if _audio.stream != null and not _paused:
		_clock.stop()
		_clock.start(_audio, _s_at)


func _drop_song() -> void:
	_clock.stop()
	_audio.stop()
	if _spl != null:
		_spl.stop()
		_spl.run = null
	if _svp != null:
		_svp.queue_free()
	_svp = null
	_spl = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		_drop_song()  # nothing ticks behind the song list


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
	if _spl != null and _open == "" and _spl.preview_key(int(event.physical_keycode), Settings.pressed_usec(int(event.physical_keycode))):
		get_viewport().set_input_as_handled()  # a drum key: the song lane's (a hit when you play it, a sound on autoplay)
		return
	match event.physical_keycode:
		KEY_ESCAPE:
			if _open != "":
				_close_dropdown()
			else:
				visible = false
				done.emit()
		KEY_LEFT:
			if _open == "":
				sel = ORDER[posmod(ORDER.find(sel) - 1, ORDER.size())]
				_show_tile(sel)
		KEY_RIGHT, KEY_TAB:
			if _open == "":
				sel = ORDER[posmod(ORDER.find(sel) + 1, ORDER.size())]
				_show_tile(sel)
		KEY_UP, KEY_DOWN:
			if _open != "":
				var rows := _options(_open)
				_dd_hi = posmod(_dd_hi + (-1 if event.physical_keycode == KEY_UP else 1), rows.size())
				_scroll = clampf(_scroll, _dd_hi - 8.0, float(_dd_hi))
				_hover_opt = rows[_dd_hi][1] if rows[_dd_hi][2] == "opt" else NONE
				_hover_changed()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if _open == "" and sel != "base" and sel not in SKINNED:
				_switch(sel)  # the game's own: Enter switches it
			elif _open == "":
				_open_dropdown(sel)
			elif _dd_hi >= 0:
				var row: Array = _options(_open)[_dd_hi]
				_clicked([Rect2(), row[2], row[1]])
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
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != null and h[1] not in ["box", "drawer"] else Control.CURSOR_ARROW
		if was != _hover + _hover_opt:
			_hover_changed()
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT:
				var back: bool = event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT]
				if _open != "":
					_scroll = maxf(0.0, _scroll + (-1.0 if back else 1.0))
				elif _over_row():  # the tile row scrolls sideways under the wheel
					_shift_to = clampf(_shift_to + (-1.0 if back else 1.0) * (TILE_W + TILE_GAP) * 0.6, 0.0, _row_max(size.x))
			MOUSE_BUTTON_LEFT:
				var h = _hit_at(event.position)
				if h != null:
					_clicked(h)
				elif _open != "":
					_close_dropdown()
		accept_event()


## The wheel is this page's while a dropdown is open (it scrolls the list) or over the tile row (it
## scrolls the row); else it's the volume's.
func wheel_used() -> bool:
	return _open != "" or _over_row()


func _open_dropdown(part: String) -> void:
	sel = part
	_show_tile(part)
	_shift = _shift_to  # straight there: the list opens under the tile's button
	_open = part
	_scroll = 0.0
	var rows := _options(part)
	_dd_hi = -1
	for k in rows.size():
		if rows[k][2] == "opt" and rows[k][1] == _current_value(part):
			_dd_hi = k
	if _dd_hi > 6:
		_scroll = _dd_hi - 3


func _close_dropdown() -> void:
	_open = ""
	_hover_opt = NONE
	_hover_changed()


func _hit_at(pos: Vector2):
	for i in range(_hits.size() - 1, -1, -1):  # last drawn = on top
		if _hits[i][0].has_point(pos):
			return _hits[i]
	return null


func _clicked(h: Array) -> void:
	match h[1]:
		"part", "dd", "row":  # a tile, its dropdown button, or its row in the drawer: open (or close) its list
			if h[2] != "base" and h[2] not in SKINNED:  # the game's own: on or off is all there is
				sel = h[2]
				_switch(h[2])
			elif _open == h[2]:
				_close_dropdown()
			else:
				_open_dropdown(h[2])
		"opt":
			var part := _open if _open != "" else sel
			var before := _current_text(part)
			if part == "base":
				base_picked.emit(h[2])
			else:
				part_picked.emit(part, h[2])
			_close_dropdown()
			var after := _current_text(part)
			if after != before:  # a bar comes up from the bottom and says what changed
				_toast = part  # the drawer peeks up with just this part's row, lit
				_toast_from = before
				_toast_at = Time.get_ticks_msec() / 1000.0
		"load":
			_close_dropdown()
			load_requested.emit(h[2] == "dir")
		"test":
			_test_sounds()
		"sw":
			_switch(h[2])
		"rowscroll":
			_shift_to = clampf(_shift_to + float(h[2]) * (TILE_W + TILE_GAP) * 2.0, 0.0, _row_max(size.x))
		"auto":
			lane_auto = not lane_auto
			if _spl != null:
				_spl.autoplay = lane_auto
				_restart_song()
		"pause":
			if _spl == null or _audio.stream == null:
				return
			_paused = not _paused
			if _paused:
				_hold_t = _s_at
				_clock.stop()
			else:
				_clock.start(_audio, _hold_t)
		"src":
			var want: bool = h[2] == "song"
			if want != song_mode:
				song_mode = want
				if song_mode:
					_want_song()
				else:
					_drop_song()
					_song_note = ""
		"back":
			visible = false
			done.emit()


## hovering a choice shows it on the lane (and plays it, for sounds)
func _hover_changed() -> void:
	var picks: Dictionary = Settings.get_v("skin_parts").duplicate()
	var base := base_value
	if _hover_opt != NONE and _open != "":  # a choice hovered in the open dropdown (sel is that part)
		if sel == "base":
			base = _hover_opt
		elif _hover_opt == "":
			picks.erase(sel)
		else:
			picks[sel] = _hover_opt
		if sel == "sounds":
			_hear(_hover_opt if _hover_opt != "" else base_value, "d")
	_view = _compose(base, picks)
	if _spl:
		_spl.set_skin(_view)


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

func _draw() -> void:
	if _view == null:
		return
	var W := size.x
	draw_rect(Rect2(0, 0, W, size.y), Palette.PRINT_INK)
	_hits.clear()
	UI.text(self, "SKINS", Vector2(40, 40), UI.LABEL, Color(Palette.PRINT_PAPER, 0.8), UI.CAPS)
	UI.text(self, "Pick a skin for each part below, or switch it off. Hover a choice to try it on the lane.", Vector2(40, 64), UI.SMALL, Color(Palette.PRINT_GREY, 0.85))
	_back_chip(W)
	_draw_lane(W)
	_draw_source(W)
	TaikoSkin.show_all = true  # a tile shows its part even when it's off (dimmed)
	for i in TILES.size():
		_draw_tile(TILES[i], _tile_rect(i, W))
	TaikoSkin.show_all = false
	_draw_row_arrows(W)
	_draw_base_row(W)
	_draw_drawer(W)
	if _open != "":
		_draw_dropdown(W)


## a plain rectangle as a polygon (the page's shapes are square for now: its own look comes later)
func _box(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## an interactive chip: paper on the ink wall, ink text; hover lights it up
func _chip(r: Rect2, label: String, hot: bool) -> void:
	var pts := _box(r)
	UI.fill(self, pts, Palette.PRINT_STOCK if hot else Color(Palette.PRINT_STOCK, 0.22))
	UI.outline(self, pts, Color(Palette.PRINT_PAPER, 0.55 if hot else 0.3))
	UI.text(self, label, Vector2(r.position.x + 22.0, r.position.y + 25.0), UI.SMALL, Palette.PRINT_INK if hot else Palette.PRINT_PAPER, UI.CAPS)


func _back_chip(W: float) -> void:
	var r := Rect2(W - 150.0, 20.0, 116.0, 38.0)
	_chip(r, "BACK", _hover == "back:")
	_hits.append([r, "back", ""])


## What the lane plays, at the top right: DEMO, or the song selected in the list as a playback strip
## like the list's own (level bars, title, time, pause), which plays the song under the lane.
func _draw_source(W: float) -> void:
	var paper := Palette.PRINT_PAPER
	var y := 20.0
	var sw := 340.0
	var sx := W - 170.0 - sw
	var dx := sx - 100.0
	var d := Rect2(dx, y, 92.0, 38.0)
	var don := not song_mode
	UI.fill(self, _box(d), Palette.PRINT_STOCK if don else Color(Palette.PRINT_STOCK, 0.2 if _hover == "src:demo" else 0.08))
	UI.text(self, "DEMO", d.get_center() + Vector2(0.0, 5.0), UI.LABEL, Palette.PRINT_INK if don else paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_hits.append([d, "src", "demo"])
	# the strip
	var r := Rect2(sx, y, sw, 38.0)
	var hov: bool = _hover == "src:song"
	draw_rect(r, Color(Palette.PRINT_STOCK, 0.12 if hov else 0.07))
	draw_rect(r, Color(paper, 0.9 if song_mode else (0.35 if hov else 0.18)), false, 1.5 if song_mode else 1.0)
	_hits.append([r, "src", "song"])
	var live := song_mode and _spl != null and not _paused and _audio.playing
	var level := 0.0
	if live:
		var db := AudioServer.get_bus_peak_volume_left_db(AudioServer.get_bus_index("Song"), 0)
		level = clampf((db + 40.0) / 40.0, 0.0, 1.0)
	var shape := [1.0, 0.52, 0.78, 0.4, 0.66]
	for k in shape.size():
		var bh := maxf(3.0, 20.0 * (0.22 + 0.78 * level * shape[k]))
		draw_rect(Rect2(sx + 16.0 + k * 8.0, y + 19.0 - bh / 2.0, 4.5, bh), Color(Palette.accent, 0.95 if live else 0.4))
	var tx := sx + 16.0 + shape.size() * 8.0 + 10.0
	var title := song_title if song_title != "" else "No song selected"
	if song_mode and _song_note != "":
		title = _song_note
	UI.text(self, UI.fit(title, sw - (tx - sx) - 110.0, UI.SMALL), Vector2(tx, y + 24.0), UI.SMALL, Color(paper, 0.95 if song_mode else 0.65))
	if song_mode and _spl != null:
		var at := int(_s_at)
		UI.text(self, "%d:%02d" % [at / 60, at % 60], Vector2(r.end.x - 52.0, y + 24.0), UI.SMALL, paper, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		var pb := Rect2(r.end.x - 42.0, y + 8.0, 30.0, 22.0)
		draw_rect(pb, Color(paper, 0.3 if _hover == "pause:" else 0.14))
		if _paused:
			UI.icon(self, "play", pb.get_center(), 11.0, paper)
		else:
			for k in 2:
				draw_rect(Rect2(pb.get_center().x - 5.0 + k * 7.0, pb.position.y + 6.0, 3.4, 10.0), paper)
		_hits.append([pb, "pause", ""])
	else:
		UI.text(self, "PLAY ON LANE", Vector2(r.end.x - 14.0, y + 23.0), UI.LABEL, Color(paper, 0.8 if hov else 0.5), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	UI.text(self, "THE LANE PLAYS", Vector2(dx, y + 52.0), 9, Color(Palette.PRINT_GREY, 0.8), UI.CAPS)
	# AUTOPLAY (the song lane only): on, it plays itself; off, your drum keys play it
	if song_mode:
		var ar := Rect2(dx - 112.0, y, 104.0, 38.0)
		var ah: bool = _hover == "auto:"
		draw_rect(ar, Palette.PRINT_STOCK if lane_auto else Color(Palette.PRINT_STOCK, 0.2 if ah else 0.08))
		UI.text(self, "AUTOPLAY", ar.get_center() + Vector2(0.0, 5.0), UI.LABEL, Palette.PRINT_INK if lane_auto else paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		_hits.append([ar, "auto", ""])
		if not lane_auto:
			UI.text(self, "PLAY IT: %s" % Settings.keys_text(), Vector2(ar.position.x, y + 52.0), 9, Color(Palette.PRINT_GREY, 0.9), UI.CAPS)


func _draw_lane(W: float) -> void:
	var v := _view
	var now_s := (Time.get_ticks_usec() - _t0) / 1e6
	var now_ms := Time.get_ticks_msec()
	var T := fposmod(now_s, CYCLE)
	_demo_hits(T, now_s, now_ms)
	var top := Y - Player.LANE_H / 2.0
	# the bench: paper across the wall, its top edge on the shared slant, its shadow under it
	draw_rect(Rect2(0.0, PAPER_TOP, W, PAPER_FOOT - PAPER_TOP), Palette.PRINT_STOCK)  # a plain sheet under the lane
	if _spl != null:  # the selected song, in its strip
		draw_texture(_svp.get_texture(), Vector2(0.0, Y - VIEW_H / 2.0))
		return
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
			if x > -20 and x < W and not v.barline(self, x, top, Player.LANE_H):
				Look.barline(self, x, Y)
		var rx1: float = Player.JUDGE_X + (base_t + ROLL[0]) * SPEED
		var rx2: float = Player.JUDGE_X + (base_t + ROLL[1]) * SPEED
		if rx2 > Player.JUDGE_X - 40 and rx1 < W:
			if not v.roll(self, maxf(rx1, Player.JUDGE_X), rx2, Y, "roll", 0):
				Look.roll(self, maxf(rx1, Player.JUDGE_X), rx2, Y, "roll")
		for i in PATTERN.size():
			var n: Array = PATTERN[i]
			var x: float = Player.JUDGE_X + (base_t + n[0]) * SPEED
			if x < Player.JUDGE_X - 40 or x > W + 60:
				continue
			if base_t + n[0] <= 0.0:  # hit: it's gone (flying up, with flying notes)
				continue
			if not v.note(self, Vector2(x, Y), n[1], 0):
				Look.note(self, Vector2(x, Y), n[1])
			if Settings.get_v("hands") and x > Player.PANEL_W + Player.NOTE_R:
				_hand_label(_hand_of(i), x)
	if not v.bar_left(self, Y):
		Look.bar_left(self, Y)
	if not v.drum(self, Y, _pads, now_ms):
		Look.drum(self, Y, _pads, now_ms, Settings.get_v("fx_rings"))
	if _judge:
		if Settings.get_v("fx_explosion") and v.kind_of("explosion") != "argon":
			Look.burst(self, Y, _judge, now_ms)
	_draw_fly(W, now_ms)
	if _judge:
		if Settings.get_v("fx_judge") and not v.judge(self, font, Player.JUDGE_X, Y, _judge, now_ms):
			Look.judge(self, Y, _judge, now_ms, font, cjk)


## the demo's notes are played hand over hand, R first in each cycle
func _hand_of(i: int) -> String:
	return "R" if i % 2 == 0 else "L"


## R / L under a note, as on the play screen, in darker inks so they read on the bench's paper
func _hand_label(h: String, x: float) -> void:
	UI.text(self, h, Vector2(x, Y + Player.LANE_H / 2.0 + 30.0), 20, Color("#2f6fae") if h == "L" else Color("#b5602a"), UI.BOLD, HORIZONTAL_ALIGNMENT_CENTER)


## Hit notes fly from the judge mark up and to the right, where the gauge's end is on the play
## screen (as Player._draw_flying); with particles, that end flashes as each lands.
func _draw_fly(W: float, now_ms: int) -> void:
	var start := Vector2(Player.JUDGE_X, Y)
	var end := Vector2(Player.JUDGE_X + minf(620.0, W - Player.JUDGE_X - 90.0), PAPER_TOP + 22.0)  # the bench's top, not the header
	var keep := []
	for f in _fly:
		var p: float = (now_ms - f.at) / Player.FLY_MS
		if p >= 1.0:
			_landed = now_ms
			continue
		keep.append(f)
		if not Settings.get_v("fx_fly"):
			continue
		var pos := start.lerp(end, p) - Vector2(0, 24.0 * 4.0 * p * (1.0 - p))  # a low arc: the bench is short
		var sc: float = lerpf(1.0, 0.6, p)
		if not _view.note(self, pos, f.kind, 0, sc):
			var big: bool = f.kind == "D" or f.kind == "K"
			var r: float = (Player.BIG_R if big else Player.NOTE_R) * sc
			draw_circle(pos, r, Player.C_DON if f.kind.to_lower() == "d" else Player.C_KA, true, -1, true)
			draw_arc(pos, r, 0, TAU, 32, Color(0.05, 0.06, 0.09), 2.5, true)
	_fly = keep
	var since: float = now_ms - _landed
	if since < 180.0 and Settings.get_v("fx_rings"):
		draw_circle(end, 14.0 + since / 18.0, Color(Palette.accent, 1.0 - since / 180.0), true, -1, true)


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
			_pads[_hand_of(PATTERN.find(n)) + color] = now_ms
			_fly.append({"kind": kind, "at": now_ms})
			_judge = {"grade": "good", "slip": false, "at": now_ms, "big": kind == "D" or kind == "K", "kind": kind}
			if _open == "sounds" and _hover_opt == NONE:
				_hear(_sound_value(), "bigd" if kind == "D" else "bigk" if kind == "K" else color)


func _row(r: Rect2, on: bool, hov: bool) -> void:
	# a cut paper strip on the wall: filled only when it is the selection (or hovered, faintly)
	if not on and not hov:
		return
	var pts := _box(r)
	if on:
		UI.fill(self, pts, Palette.PRINT_STOCK)
	else:
		UI.fill(self, pts, Color(Palette.PRINT_STOCK, 0.1))


# ---------- the part tiles ----------

func _tile_rect(i: int, _W: float) -> Rect2:
	return Rect2(40.0 + i * (TILE_W + TILE_GAP) - _shift, TILES_Y, TILE_W, TILE_H)


## how far the row scrolls: its width past the page's
func _row_max(W: float) -> float:
	return maxf(0.0, TILES.size() * (TILE_W + TILE_GAP) - TILE_GAP - (W - 80.0))


## scroll the row just enough to bring `part`'s tile into view
func _show_tile(part: String) -> void:
	var i := TILES.find(part)
	if i < 0:
		return
	var x0 := i * (TILE_W + TILE_GAP)
	var view := size.x - 80.0
	if x0 < _shift_to:
		_shift_to = x0
	elif x0 + TILE_W > _shift_to + view:
		_shift_to = x0 + TILE_W - view
	_shift_to = clampf(_shift_to, 0.0, _row_max(size.x))


func _over_row() -> bool:
	var m := get_local_mouse_position()
	return m.y >= TILES_Y and m.y <= TILES_Y + TILE_H


## the part (or effect) is on: drawn on the play screen, heard for sounds
func _is_on(part: String) -> bool:
	var k: String = SWITCH[part]
	return bool(Settings.get_v(k)) if k != "" else part not in Settings.get_v("parts_off")


func _switch(part: String) -> void:
	var k: String = SWITCH[part]
	if k != "":
		Settings.set_v(k, not bool(Settings.get_v(k)))
		return
	var off: Array = Settings.get_v("parts_off").duplicate()
	if part in off:
		off.erase(part)
	else:
		off.append(part)
	Settings.set_v("parts_off", off)


## the row's ends: an arrow where there is more to scroll to
func _draw_row_arrows(W: float) -> void:
	var cy := TILES_Y + TILE_H / 2.0
	for d in [-1, 1]:
		if (d < 0 and _shift_to <= 0.5) or (d > 0 and _shift_to >= _row_max(W) - 0.5):
			continue
		var r := Rect2(6.0 if d < 0 else W - 40.0, cy - 30.0, 34.0, 60.0)
		var hov: bool = _hover == "rowscroll:%d" % d
		UI.fill(self, _box(r), Palette.PRINT_STOCK if hov else Color(Palette.PRINT_INK, 0.92))
		UI.outline(self, _box(r), Color(Palette.PRINT_PAPER, 0.5), 1.0)
		var c := r.get_center()
		var col: Color = Palette.PRINT_INK if hov else Palette.PRINT_PAPER
		draw_polyline(PackedVector2Array([c + Vector2(3.0 * d * -1, -8.0), c + Vector2(4.0 * d, 0.0), c + Vector2(3.0 * d * -1, 8.0)]), col, 2.0, true)
		_hits.append([r, "rowscroll", str(d)])


## One part: its name, the part drawn on its own (with the skin hovered in its dropdown, if any),
## and the dropdown button with the skin it wears now.
func _draw_tile(part: String, r: Rect2) -> void:
	var paper := Palette.PRINT_PAPER
	var on: bool = sel == part or _open == part
	var hov: bool = _hover == "part:" + part or _hover == "dd:" + part
	var mixed := _is_mixed(part)
	var pts := _box(r)
	UI.fill(self, pts, Color(paper, 0.07 if hov else 0.04))
	UI.outline(self, pts, Color(paper, 0.6 if on else (0.3 if hov else 0.14)), 1.5 if on else 1.0)
	UI.text(self, SHORT[part], r.position + Vector2(16.0, 24.0), UI.LABEL, paper if on else Color(paper, 0.8), UI.CAPS)
	if mixed:  # not the base skin's: a mark beside the name
		draw_circle(r.position + Vector2(24.0 + UI.tw(SHORT[part], UI.LABEL, UI.CAPS), 19.0), 3.0, Palette.accent)
	var area := Rect2(r.position.x + 8.0, r.position.y + 34.0, r.size.x - 16.0, r.size.y - 34.0 - 52.0)
	_tile_preview(part, area)
	var lit := _is_on(part)
	if not lit:  # off: the part dimmed, and the word on it
		UI.fill(self, _box(area), Color(Palette.PRINT_INK, 0.72))
		UI.text(self, "OFF", area.get_center() + Vector2(0.0, 6.0), UI.LABEL, Color(paper, 0.75), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_tile_switch(part, r, lit)
	_hits.append([r, "part", part])
	if part not in SKINNED:  # the game's own: what it is, in place of a skin to pick
		UI.text(self, UI.fit(INFO[part][1], r.size.x - 28.0, UI.LABEL), Vector2(r.position.x + 14.0, r.end.y - 24.0), UI.LABEL, Color(Palette.PRINT_GREY, 0.85))
		_hits.append([_switch_rect(r), "sw", part])
		return
	# the dropdown button
	var b := Rect2(r.position.x + 12.0, r.end.y - 46.0, r.size.x - 24.0, 34.0)
	var bh: bool = _hover == "dd:" + part or _open == part
	var bp := _box(b)
	UI.fill(self, bp, Palette.PRINT_STOCK if bh else Color(Palette.PRINT_STOCK, 0.16))
	var label := _current_text(part)
	if label == "Same as base":
		label = "Same as base (%s)" % _label_of(base_value)
	var tcol := Palette.PRINT_INK if bh else paper
	UI.text(self, UI.fit(label, b.size.x - 44.0, UI.SMALL), Vector2(b.position.x + 12.0, b.position.y + 22.0), UI.SMALL, tcol)
	UI.icon(self, "chevron", Vector2(b.end.x - 18.0, b.position.y + 17.0), 11.0, tcol)
	_hits.append([b, "dd", part])
	_hits.append([_switch_rect(r), "sw", part])


func _switch_rect(r: Rect2) -> Rect2:
	return Rect2(r.end.x - 52.0, r.position.y + 8.0, 42.0, 22.0)


## a tile's on/off: a small switch at its top right, lit when on
func _tile_switch(part: String, r: Rect2, on: bool) -> void:
	var sr := _switch_rect(r)
	var hov: bool = _hover == "sw:" + part
	var paper := Palette.PRINT_PAPER
	UI.fill(self, _box(sr), Palette.PRINT_STOCK if on else Color(paper, 0.12 if hov else 0.05))
	UI.outline(self, _box(sr), Color(paper, 0.9 if hov else (0.0 if on else 0.35)), 1.0)
	var k := Rect2(sr.end.x - 19.0 if on else sr.position.x + 3.0, sr.position.y + 3.0, 16.0, 16.0)
	UI.fill(self, _box(k), Palette.PRINT_INK if on else Color(paper, 0.7))
	if not on:
		UI.text(self, "OFF", Vector2(sr.position.x - 8.0, sr.position.y + 16.0), UI.LABEL, Color(paper, 0.6), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


## the part wears a skin of its own (not the base skin's)
func _is_mixed(part: String) -> bool:
	var v: String = str(Settings.get_v("skin_parts").get(part, ""))
	return part != "base" and v != "" and v != base_value


## the skin a tile shows: its part's dropdown hovered choice tried on, else the current mix
func _tile_skin(part: String) -> TaikoSkin:
	return _view


## Draws `part` alone in `area`. Skins draw at the play screen's own places, so each piece is
## drawn through a transform that brings its spot (judge mark, drum...) into the tile, scaled.
func _tile_preview(part: String, area: Rect2) -> void:
	var v := _tile_skin(part)
	var now_ms := Time.get_ticks_msec()
	var c := area.get_center()
	match part:
		"lane":
			var s := 0.42
			_xf(Vector2(area.position.x, c.y) - Vector2(0.0, Y) * s, s)
			var w := area.size.x / s
			if not v.lane(self, w, Y, false):
				Look.lane(self, w, Y, false)
			if not v.bar_left(self, Y):
				Look.bar_left(self, Y)
			if not v.target(self, Player.JUDGE_X, Y, false):
				Look.target(self, Y)
		"notes":
			var s := 0.5
			var row := c.y - 22.0
			_xf(Vector2(area.position.x, row) - Vector2(0.0, Y) * s, s)
			var top := Y - Player.LANE_H / 2.0
			if not v.barline(self, 10.0 / s, top + 20.0, Player.LANE_H - 40.0):
				Look.barline(self, 10.0 / s, Y)
			var xs := [[34.0, "d"], [74.0, "k"], [124.0, "D"], [area.size.x - 36.0, "K"]]
			for n in xs:
				if not v.note(self, Vector2(n[0] / s, Y), n[1], 0):
					Look.note(self, Vector2(n[0] / s, Y), n[1])
			_xf(Vector2(area.position.x, row + 50.0) - Vector2(0.0, Y) * s, s)
			if not v.roll(self, 34.0 / s, (area.size.x - 30.0) / s, Y, "roll", 0):
				Look.roll(self, 34.0 / s, (area.size.x - 30.0) / s, Y, "roll")
		"drum":
			var s := 0.62
			_xf(c - Vector2(Player.DRUM_X, Y) * s, s)
			if not v.drum(self, Y, _pads, now_ms):
				Look.drum(self, Y, _pads, now_ms, Settings.get_v("fx_rings"))
		"explosion":
			var sc := 0.62
			_xf(c - Vector2(Player.JUDGE_X, Y) * sc, sc)
			if not v.target(self, Player.JUDGE_X, Y, false):
				Look.target(self, Y)
			if _judge:
				v.explosion(self, Player.JUDGE_X, Y, _judge, now_ms)
				if v.kind_of("explosion") != "argon":
					Look.burst(self, Y, _judge, now_ms)
		"judgement":
			var sc := 0.8
			_xf(c + Vector2(0.0, 26.0) - Vector2(Player.JUDGE_X, Y) * sc, sc)
			if _judge and not v.judge(self, font, Player.JUDGE_X, Y, _judge, now_ms):
				Look.judge(self, Y, _judge, now_ms, font, cjk)
		"particles":  # the drum's rings as it's hit, and the flash where flying notes land
			var sc := 0.55
			_xf(Vector2(area.position.x + 50.0, c.y) - Vector2(Player.DRUM_X, Y) * sc, sc)
			Look.drum(self, Y, _pads, now_ms, true)
			_xf(Vector2.ZERO, 1.0)
			var since: float = now_ms - _landed
			var fc := Vector2(area.end.x - 40.0, c.y)
			draw_arc(fc, 10.0, 0, TAU, 24, Color(Palette.PRINT_PAPER, 0.25), 1.5, true)
			if since < 180.0:
				draw_circle(fc, 14.0 + since / 18.0, Color(Palette.accent, 1.0 - since / 180.0), true, -1, true)
		"flying":  # a hit note's arc, over and over
			var p := fposmod(now_ms / Player.FLY_MS, 1.6)
			var a := Vector2(area.position.x + 30.0, area.end.y - 22.0)
			var e := Vector2(area.end.x - 26.0, area.position.y + 18.0)
			draw_arc(a, 18.0, 0, TAU, 28, Color(Palette.PRINT_PAPER, 0.25), 1.5, true)
			if p < 1.0:
				var pos := a.lerp(e, p) - Vector2(0, 40.0 * 4.0 * p * (1.0 - p))
				var sc: float = 0.5 * lerpf(1.0, 0.6, p)
				if not v.note(self, pos, "d", 0, sc):
					draw_circle(pos, Player.NOTE_R * sc, Player.C_DON, true, -1, true)
		"hands":
			var sc := 0.5
			_xf(Vector2(area.position.x, c.y - 14.0) - Vector2(0.0, Y) * sc, sc)
			var xs := [[40.0, "d", "R"], [92.0, "k", "L"], [144.0, "d", "R"], [196.0, "d", "L"]]
			for n in xs:
				if not v.note(self, Vector2(n[0] / sc, Y), n[1], 0):
					Look.note(self, Vector2(n[0] / sc, Y), n[1])
			_xf(Vector2.ZERO, 1.0)
			for n in xs:  # the labels at the tile's size, under the notes
				UI.text(self, n[2], Vector2(area.position.x + n[0], c.y + 26.0), UI.SMALL, Color("#a8d8ff") if n[2] == "L" else Color("#ffd0a8"), UI.BOLD, HORIZONTAL_ALIGNMENT_CENTER)
		"sounds":
			_xf(Vector2.ZERO, 1.0)
			var tr := Rect2(c.x - 70.0, c.y - 30.0, 140.0, 38.0)
			_chip(tr, "TEST", _hover == "test:")
			UI.icon(self, "play", Vector2(tr.end.x - 26.0, tr.position.y + 19.0), 12.0, Palette.PRINT_INK if _hover == "test:" else Palette.PRINT_PAPER)
			_hits.append([tr, "test", ""])
			UI.text(self, "don · ka · big don · big ka", Vector2(c.x, c.y + 32.0), UI.LABEL, Color(Palette.PRINT_GREY, 0.9), UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
	_xf(Vector2.ZERO, 1.0)



## a tile's preview transform: drawn with it, and the pieces that set their own build on it (Look.outer)
func _xf(origin: Vector2, sc: float) -> void:
	Look.outer = Transform2D(0.0, Vector2(sc, sc), 0.0, origin)
	draw_set_transform_matrix(Look.outer)

# ---------- base skin, dropdowns ----------

func _options(part: String) -> Array:
	var rows: Array = []  # [label, value, kind]
	if part != "base":
		rows.append(["Same as base skin (%s)" % _label_of(base_value), "", "opt"])
	for e in TaikoSkin.available():
		rows.append([e[0], e[1], "opt"])
	rows.append(["Load skin file…", "file", "load"])
	rows.append(["Load skin folder…", "dir", "load"])
	return rows


func _draw_base_row(W: float) -> void:
	var paper := Palette.PRINT_PAPER
	UI.text(self, "BASE SKIN", Vector2(40.0, BASE_Y + 22.0), UI.LABEL, Color(Palette.PRINT_GREY, 0.9), UI.CAPS)
	var b := Rect2(140.0, BASE_Y, 300.0, 34.0)
	var bh: bool = _hover == "dd:base" or _open == "base"
	UI.fill(self, _box(b), Palette.PRINT_STOCK if bh else Color(Palette.PRINT_STOCK, 0.16))
	var tcol := Palette.PRINT_INK if bh else paper
	UI.text(self, UI.fit(_label_of(base_value), b.size.x - 44.0, UI.SMALL), Vector2(b.position.x + 12.0, b.position.y + 22.0), UI.SMALL, tcol)
	UI.icon(self, "chevron", Vector2(b.end.x - 18.0, b.position.y + 17.0), 11.0, tcol)
	_hits.append([b, "dd", "base"])
	UI.text(self, "Every part not set to its own skin above comes from this one.", Vector2(462.0, BASE_Y + 22.0), UI.SMALL, Color(Palette.PRINT_GREY, 0.85))
	var lx := W - 40.0
	for spec in [["dir", "LOAD FOLDER"], ["file", "LOAD SKIN FILE"]]:
		var w := UI.tw(spec[1], UI.SMALL, UI.CAPS) + 44.0
		lx -= w
		var r := Rect2(lx, BASE_Y - 2.0, w, 38.0)
		_chip(r, spec[1], _hover == "load:" + spec[0])
		_hits.append([r, "load", spec[0]])
		lx -= 12.0


## the open dropdown: a list under its button (over it when there is no room below), drawn last
func _draw_dropdown(W: float) -> void:
	var b: Rect2
	if _open == "base":
		b = Rect2(140.0, BASE_Y, 300.0, 34.0)
	else:
		var r := _tile_rect(TILES.find(_open), W)
		b = Rect2(r.position.x + 12.0, r.end.y - 46.0, r.size.x - 24.0, 34.0)
	var rows := _options(_open)
	var w := maxf(b.size.x, 340.0)
	# under its button, so the tile stays in sight while choices are tried; it scrolls if it can't
	# all fit, and only opens upward when fewer than 4 rows fit below
	var y := b.end.y + 4.0
	var below := int((size.y - 8.0 - y - 12.0) / ROW_H)
	var fit := mini(rows.size(), mini(9, below))
	if below < 4:
		fit = mini(rows.size(), 9)
		y = b.position.y - 4.0 - (fit * ROW_H + 12.0)
	_scroll = clampf(_scroll, 0.0, maxf(0.0, rows.size() - fit))
	var h := fit * ROW_H + 12.0
	var x := minf(b.position.x, W - 40.0 - w)
	var box := Rect2(x, y, w, h)
	UI.fill(self, UI.moved(_box(box), Vector2(6.0, 6.0)), Color(0, 0, 0, 0.5))
	UI.fill(self, _box(box), Palette.PRINT_INK)
	UI.outline(self, _box(box), Color(Palette.PRINT_PAPER, 0.5))
	_hits.append([box, "box", ""])  # a click on the box's edge doesn't close it
	var cur := _current_value(_open)
	for k in range(int(_scroll), int(_scroll) + fit):
		var row: Array = rows[k]
		var rr := Rect2(x + 6.0, y + 6.0 + (k - int(_scroll)) * ROW_H, w - 12.0, ROW_H - 2.0)
		var is_cur: bool = row[2] == "opt" and row[1] == cur
		var hov: bool = _hover == "%s:%s" % [row[2], row[1]] or k == _dd_hi
		_row(rr, is_cur, hov)
		var tcol := Palette.PRINT_INK if is_cur else (Color(Palette.PRINT_GREY, 0.9) if row[2] == "load" else Color(Palette.PRINT_PAPER, 0.95 if hov else 0.75))
		UI.text(self, UI.fit(row[0], w - 60.0, UI.SMALL), Vector2(rr.position.x + 12.0, rr.position.y + 19.0), UI.SMALL, tcol)
		if is_cur:
			UI.icon(self, "check", Vector2(rr.end.x - 22.0, rr.position.y + 13.0), 12.0, Palette.PRINT_INK)
		_hits.append([rr, row[2], row[1]])
	if int(_scroll) + fit < rows.size():  # more under: a small down arrow on the box's foot (the wheel scrolls)
		var ac := Vector2(box.get_center().x, box.end.y - 4.0)
		draw_polyline(PackedVector2Array([ac + Vector2(-6.0, -3.0), ac, ac + Vector2(6.0, -3.0)]), Color(Palette.PRINT_PAPER, 0.8), 1.5, true)


# ---------- the drawer ----------

## Every part and the skin it wears, in a drawer at the bottom edge: hidden (a tab shows where it
## is), up while the pointer is at the bottom or on it. A click on a row opens that part's dropdown.
func _draw_drawer(W: float) -> void:
	var H := size.y
	var peek := _peek()
	var h := maxf(DRAWER_H * _drawer, PEEK_H * peek)
	var peeking := PEEK_H * peek > DRAWER_H * _drawer  # up only for the pick: its one row
	var top := H - h
	var paper := Palette.PRINT_PAPER
	# the tab, always there, riding on the drawer's top edge
	var tab := Rect2(W / 2.0 - 90.0, top - 26.0, 180.0, 26.0)
	UI.fill(self, _box(Rect2(tab.position, tab.size + Vector2(0.0, 1.0))), Color(Palette.PRINT_STOCK, 0.9 if h > 30.0 else 0.25))
	UI.text(self, "ALL PARTS", tab.get_center() + Vector2(-8.0, 5.0), UI.LABEL, Palette.PRINT_INK if h > 30.0 else paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	var cc := tab.get_center() + Vector2(52.0, 0.0)  # an up arrow: the drawer comes up from here
	var ac: Color = Palette.PRINT_INK if h > 30.0 else paper
	draw_polyline(PackedVector2Array([cc + Vector2(-5.0, 2.5), cc + Vector2(0.0, -2.5), cc + Vector2(5.0, 2.5)]), ac, 1.5, true)
	_hits.append([tab, "drawer", ""])
	if h <= 0.5:
		return
	var r := Rect2(0.0, top, W, DRAWER_H)
	if peeking:
		draw_rect(r, Palette.PRINT_STOCK)
		draw_rect(Rect2(0.0, top, W, 3.0), Color(Palette.PRINT_INK, 0.6))
		_hits.append([r, "drawer", ""])
		var rr := Rect2(40.0, top + 14.0, W - 80.0, ROW_H)
		UI.fill(self, _box(rr), Palette.PRINT_INK)
		UI.icon(self, "check", Vector2(rr.position.x + 18.0, rr.get_center().y), 12.0, Palette.PRINT_STOCK)
		UI.text(self, INFO[_toast][0], Vector2(rr.position.x + 36.0, rr.position.y + 20.0), UI.SMALL, Palette.PRINT_STOCK)
		UI.text(self, "%s  →  %s" % [_toast_from, _current_text(_toast)], Vector2(rr.end.x - 14.0, rr.position.y + 20.0), UI.SMALL, Palette.PRINT_STOCK, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
		_hits.append([rr, "row", _toast])
		return
	draw_rect(r, Palette.PRINT_STOCK)
	draw_rect(Rect2(0.0, top, W, 3.0), Color(Palette.PRINT_INK, 0.6))
	_hits.append([r, "drawer", ""])
	var ink := Palette.PRINT_INK
	var now := Time.get_ticks_msec() / 1000.0
	UI.text(self, "ALL PARTS", Vector2(40.0, top + 30.0), UI.LABEL, Color(ink, 0.7), UI.CAPS)
	var y := top + 46.0
	for id in ORDER:
		var rr := Rect2(40.0, y, W - 80.0, ROW_H - 2.0)
		var lit := false
		var hov: bool = _hover == "row:" + id
		if lit or hov:
			UI.fill(self, _box(rr), Color(ink, 0.9 if lit else 0.08))
		var col := Palette.PRINT_STOCK if lit else ink
		UI.text(self, INFO[id][0], Vector2(rr.position.x + 14.0, y + 19.0), UI.SMALL, col)
		var mixed := _is_mixed(id)
		var txt := _current_text(id) if id == "base" or id in SKINNED else ""
		if id != "base" and not _is_on(id):
			txt = "Off" if txt == "" else txt + "  ·  Off"
		elif txt == "":
			txt = "On"
		UI.text(self, txt, Vector2(rr.end.x - 14.0, y + 19.0), UI.SMALL, col if mixed or lit or id == "base" else Color(ink, 0.55), UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
		_hits.append([rr, "row", id])
		y += ROW_H


## How far the drawer peeks after a pick (0..1, eased both ways): it rises with only the picked
## part's row, so the drawer is seen to be there, then sinks again.
func _peek() -> float:
	var t := Time.get_ticks_msec() / 1000.0 - _toast_at
	if _toast == "" or t > TOAST_S + SLIDE_S:
		return 0.0
	var p := clampf(t / SLIDE_S, 0.0, 1.0) if t < TOAST_S else clampf(1.0 - (t - TOAST_S) / SLIDE_S, 0.0, 1.0)
	return 1.0 - pow(1.0 - p, 3.0)


func _process(delta: float) -> void:
	if not visible:
		return
	_shift_to = clampf(_shift_to, 0.0, _row_max(size.x))
	_shift = lerpf(_shift, _shift_to, 1.0 - exp(-delta * 16.0))
	if _spl != null and _spl.run != null and not _paused:
		if _audio.stream != null:  # the lane follows the song as it is heard
			_clock.update(delta)
			_s_at = maxf(_s_at, _clock.now())
		else:
			_s_at += delta
		if _s_at > _s_end or _spl.results != null:
			_restart_song()
		else:
			_spl.preview_step(_s_at)
	var m := get_local_mouse_position()
	var now := Time.get_ticks_msec() / 1000.0
	var up: bool = m.y > size.y - 28.0 or (_drawer > 0.5 and m.y > size.y - DRAWER_H - 28.0) \
		or (_peek() > 0.5 and m.y > size.y - PEEK_H - 28.0)  # the pointer onto the peeking row: all of it
	if _open != "":
		up = false  # a dropdown open: the drawer stays out of its way
	_drawer_p = move_toward(_drawer_p, 1.0 if up else 0.0, delta / SLIDE_S)
	_drawer = 1.0 - pow(1.0 - _drawer_p, 3.0)  # eased: fast out, settling in
	if Settings.render_due:
		queue_redraw()
