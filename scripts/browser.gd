class_name Browser
extends Control
## Song browser (port of taiko_sim/src/browser.js, as a game screen). The list glides to the
## selection; the stage on the right shows the song and course, its note density over time
## and its numbers; resting on a song plays its preview. All keyboard:
##   D/K or ↑↓ move (hold to scroll), PgUp/PgDn jump, F/J or Enter play, ←→ course,
##   / search, M pause / resume the preview, 1-9 0 toggle star filters, C category,
##   P in practice only, Tab sort, Backspace clear filters, H progress, G diagnose,
##   F1 all keys, F2 calibrate, F4 settings.
## Everything also has a button: the filters are menus, the icons on the title's line are the other
## screens, a hover shows what a button does and its key. The density bar seeks the preview.
## Covers: covers/<song folder>/cover.jpg|.png (see covers/README.md); songs without one get a
## placeholder card in their star colour.
## Mouse: wheel / touchpad scrolls the songs, click a card to select it (again to play), click
## a course chip to switch, click Play.

signal speed_changed(v: float)
signal play(song: Dictionary, course: String, stream: AudioStream)
signal calibrate
signal settings
signal skins
signal progress(song: Dictionary, course: String)
signal diagnose(song: Dictionary, course: String)

const COURSES := ["Easy", "Normal", "Hard", "Oni", "Ura"]
const SORTS := ["stars", "rating", "peak speed", "BPM", "notes", "title"]
const FACTOR_NAMES := ["Speed", "Stamina", "Rhythm", "Colour", "Reading", "Special"]  # Rating.FACTORS, as shown
const ROW_H := 54.0  ## a row of the wheel
const SEL_H := 102.0  ## the selected song's card
const HEAD_H := 42.0  ## a search group's header, in the wheel
const CHIPS_H := 38.0  ## the strip of group chips above the wheel
const ARC := 30.0  ## how far the middle of the wheel sticks out toward the stage
const LIST_X := 22.0
const LIST_W := 560.0
const SEARCH_Y := 46.0  ## the search box, just under the title line (the nav sits on that line)
const FILTER_Y := 90.0  ## the filter buttons, under the search box
const LIST_BASE := 126.0  ## where the wheel starts (the group chips, when searching, sit above it)
const NAV_Y := 11.0  ## the nav's small icon buttons: on the title's line
const NAV_B := 24.0  ## one of them, square
const STAGE_X := 612.0
const PREVIEW_DELAY := 0.15  ## s resting on a song before its preview starts
const PREVIEW_LEN := 22.0
const CACHE := 4  ## decoded songs kept (the one you then play starts at once)

# theme colours, refreshed from the Palette each frame (see _draw)
var C_BG: Color
var C_PLATE: Color
var C_PLATE_ON: Color
var C_RIM: Color
var C_PAPER: Color
var C_MIST: Color
var C_GOLD: Color  ## the theme's accent (gold in Night purple)
const C_DON := Color("#ff5b3a")
const C_KA := Color("#31c4ff")

var songs: Array = []
var shown: Array = []
var heads := {}  ## while searching: index of a group's first song in `shown` -> {kind, value, count, more} (see SongSearch)
var _hc := PackedInt32Array()  ## per song in `shown`: how many group headers are at or above it
var _q_toks := PackedStringArray()  ## the search words, normalised, for highlighting
var _norm_cache := {}
var sel := 0
var scroll := 0.0  ## eases toward sel
var course := "Oni"
var stars := {}  ## level -> true; empty = all
var cat := ""
var cats: Array = []
var practice_only := false
var sort := 0
var practice := {}  ## song dir -> true (folders in taiko_coach/charts)
var changed_at := 0.0  ## s, when the selected song last changed (preview delay, the title's scrolling)
var font: Font
var search: LineEdit
var preview := AudioStreamPlayer.new()
var preview_id := -1
var hold_preview := false  ## a song is loading to play: the preview must not come back meanwhile
var preview_start := 0.0
var paused := false  ## the preview is paused (M or its button): a state of the browser, not of a song
var _paused_id := -1  ## the song whose preview was paused (-1: nothing was playing)
var _paused_pos := -1.0  ## s into that song where it held, for the resume
var speed := 1.0  ## practice speed (Ctrl+wheel / Ctrl+up/down); the preview plays at this too
var speed_at := -10.0  ## s, when speed last changed (the badge flashes)
var cache := {}  ## song id -> AudioStream
var cache_order: Array = []
var loading := {}  ## song id -> true while decoding
var _tasks := {}  ## song id -> WorkerThreadPool task decoding it
var grids := {}  ## "id:course" -> beat grid for the pulse: {offset, starts (chart s), bpms}
var _gtasks := {}  ## "id:course" -> worker task building its grid
const EMPTY_GRID := {"offset": 0.0, "starts": [], "bpms": []}
var covers := {}  ## song dir -> image path (covers/)
var _cover_tex := {}  ## song dir -> [texture, tiny copy drawn large as a soft blur]
var _ctasks := {}  ## song dir -> worker task loading its cover
var _cover_bad := {}  ## song dir -> modified time of a cover that wouldn't load
var _cover_mtime := {}  ## song dir -> modified time of the loaded cover
var _cover_used := {}  ## song dir -> when its cover was last asked for (ms), to drop the oldest
var pending_focus := ""  ## song to show when the browser comes back (clicked notice mid-song)
const COVER := 216.0
const COVER_MAX := 640  ## px, longest side kept in memory
## covers kept loaded at once. Scrolling the whole library used to keep every cover (~1-2 MB
## each): memory climbed by hundreds of MB. Past this, the least recently drawn are dropped and
## load again (on a worker) if they come back on screen.
const COVER_KEEP := 96
## cover decodes allowed to run at once. A fast scroll used to queue one for every row it passed
## (~2400), and every one of them decoded and stayed: past this, _cover() returns null and a
## cover still on screen asks again next frame, so the rows scrolled past are never decoded.
const COVER_INFLIGHT := 4
var thumps := {}
var _bv: Control  ## the backdrop's layer, behind everything
var _wv: Control  ## the song list's layer: clipped at the filters, so rows slide under a clean edge
var _row_hits: Array = []  ## like _hits, for what the list layer draws
var _menu := {}  ## the open menu: {id, rect, items [[label, value, on?]], multi}; {} when none
var _menu_i := 0  ## its keyboard row
var _menu_t := 0.0  ## 0..1, opening
var _help := false  ## the panel of all keys
var _bar_drag := false  ## dragging the list's scroll marker
var _bar_rect := Rect2()
var _hover_since := 0.0  ## s, when the mouse came to what it's on (tooltips wait a moment)
var _bg_dir := ""  ## song whose cover is the backdrop (the one before it fades out: _bg_prev)
var _bg_prev := ""
var _bg_t := 1.0  ## 0..1 crossfade between them
var _tint := Color("#7c6cff")  ## the selected cover's colour (eased), for glows and accents
var _hist := {}  ## "dir|course" -> History.chart_stats() entry, for lamps and the runs card
var _hist_v := -1  ## History.version _hist was built for
var _hist_layout := ""  ## and the key layout
var _last_id := -1  ## the song that was selected last time (see _selected_changed)
var _d := {}  ## what the stage SHOWS of the selected chart's numbers: they ease toward the real ones, so changing course morphs
var _xf := {}  ## id -> {cur, prev, t}: something that changed, fading from its old value to the new (see _xf_touch)
var _lamp_col := Color(1, 1, 1, 0.2)  ## the runs card's lamp colour, eased
var _dl := {}  ## course -> {lv, rt, avail, sky}: what each ladder cell shows, eased
var entered_at := 0.0  ## s, when the song list last appeared: the stage's entrance animation starts then
var _d_sky := PackedFloat32Array()  ## the density, eased the same way
var _ladder_on := {}  ## course -> 0..1, the ladder's highlight sliding between courses
var _hits: Array = []  ## [Rect2, kind ("row" "chip" "play"), value] from the last draw
var _hover := ""  ## "kind:value" under the mouse
var _wheel := 0.0  ## touchpad scroll not yet turned into a step


func _ready() -> void:
	font = ThemeDB.fallback_font
	entered_at = Time.get_ticks_msec() / 1000.0
	visibility_changed.connect(func():
		if visible:
			entered_at = Time.get_ticks_msec() / 1000.0)
	# the parent isn't a Control, so anchors don't size this: match the window by hand (with
	# no size it drew fine but caught no mouse input)
	size = get_viewport_rect().size
	get_viewport().size_changed.connect(func(): size = get_viewport_rect().size)
	preview.bus = "Song"
	add_child(preview)
	visibility_changed.connect(_on_visibility)
	rescan_covers()
	for color in ["d", "k"]:
		var p := AudioStreamPlayer.new()
		p.stream = Sounds.drum(color)
		p.bus = "Drum"
		p.volume_db = -6.0
		p.max_polyphony = 4
		add_child(p)
		thumps[color] = p
	for i in 2:  # behind this node's own drawing, so menus and tooltips stay on top
		var layer := Control.new()
		layer.show_behind_parent = true
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(layer)
		if i == 0:
			_bv = layer
			_bv.draw.connect(_draw_bg_layer)
		else:
			_wv = layer
			_wv.clip_contents = true
			_wv.draw.connect(_draw_list_layer)
	search = LineEdit.new()
	search.placeholder_text = "Search songs, artists, series"
	search.position = Vector2(LIST_X + 32.0, SEARCH_Y)
	search.size = Vector2(LIST_W - ARC - 4.0 - 72.0, 36)
	search.add_theme_font_size_override("font_size", 16)
	search.add_theme_font_override("font", UI.face(UI.REG))
	for st in ["normal", "focus", "read_only"]:  # the box itself is drawn in _draw_header
		search.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	search.add_theme_color_override("font_color", Palette.paper)
	search.add_theme_color_override("font_placeholder_color", Color(Palette.mist, 0.7))
	search.add_theme_color_override("caret_color", Palette.accent)
	search.text_changed.connect(func(_t): _refilter(-2, true))
	search.text_submitted.connect(func(_t): search.release_focus())
	search.gui_input.connect(_search_keys)
	add_child(search)
	var dir := Settings.root.path_join("taiko_coach/charts")
	for d in DirAccess.get_directories_at(dir):
		practice[d] = true


## covers/<song folder>/cover.jpg for every song that has one: {found: dir -> path, mtimes: dir ->
## modified time}. Thousands of folders means thousands of file checks, so while the game runs
## this goes on a worker (main.gd's watch); see apply_cover_scan.
static func scan_covers() -> Dictionary:
	var cdir := ProjectSettings.globalize_path("res://covers")
	var found := {}
	var mtimes := {}
	for d in DirAccess.get_directories_at(cdir):
		for ext in ["jpg", "jpeg", "png", "webp"]:
			var p := cdir.path_join(d).path_join("cover." + ext)
			if FileAccess.file_exists(p):
				found[d] = p
				mtimes[d] = FileAccess.get_modified_time(p)
				break
	return {"found": found, "mtimes": mtimes}


var _scan_mtimes := {}


## the scan's result in: new or replaced covers load again on their next draw. Cheap when
## nothing changed (two native comparisons).
func apply_cover_scan(scan: Dictionary) -> void:
	var found: Dictionary = scan.found
	if found == covers and scan.mtimes == _scan_mtimes:
		return
	_scan_mtimes = scan.mtimes
	for d in found:
		if covers.get(d) != found[d] or (_cover_tex.has(d) and _cover_mtime.get(d) != scan.mtimes[d]):
			_cover_tex.erase(d)
			_cover_used.erase(d)
	for d in covers:
		if not found.has(d):
			_cover_tex.erase(d)
			_cover_used.erase(d)
	covers = found


func rescan_covers() -> void:
	apply_cover_scan(scan_covers())


var _ratings := {}  ## song folder -> course -> Rating.rate() result (data/ratings.json)


## data/ratings.json: our rating of every catalog chart (tools/rate_all.gd); songs added later
## carry their own (Library.entry_for)
func _load_ratings() -> void:
	var path := ProjectSettings.globalize_path("res://data/ratings.json")
	if not FileAccess.file_exists(path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary and int(data.get("_version", 0)) == Rating.VERSION:
		_ratings = data


func _attach_ratings(entries: Array) -> void:
	for s in entries:
		var have: Dictionary = _ratings.get(s.dir, {})
		for name in s.courses:
			if not s.courses[name].has("rt") and have.has(name):
				s.courses[name].rt = have[name]


func setup(catalog: Array) -> void:
	_load_ratings()
	_attach_ratings(catalog)
	songs = catalog
	_update_cats()
	course = str(Settings.get_v("course"))
	if course == "Edit":
		course = "Ura"
	if course not in COURSES:
		course = "Oni"
	_refilter(int(Settings.get_v("last_song")))


func _update_cats() -> void:
	var seen := {}
	for s in songs:
		seen[s.get("cat", "")] = true
	cats = seen.keys()
	cats.sort()


## songs added to the library while the game runs (main.gd builds their entries)
func add_songs(entries: Array) -> void:
	_attach_ratings(entries)
	songs.append_array(entries)
	_update_cats()
	_refilter()


func remove_songs(dirs: Array) -> void:
	songs = songs.filter(func(s): return s.dir not in dirs)
	_update_cats()
	_refilter()


## Select a song, clearing whatever filter would hide it (from the new-songs notification).
func focus_song(dir: String) -> void:
	var s = null
	for x in songs:
		if x.dir == dir:
			s = x
	if s == null:
		return
	stars.clear()
	cat = ""
	practice_only = false
	search.text = ""
	if _course_of(s) == null:
		for c in COURSES:
			if s.courses.has(c):
				course = c
				break
	_refilter(int(s.id))


# ---------- filtering ----------

## the catalog course for the current course name, or null
func _course_of(s: Dictionary):
	return s.courses.get(course)


func _refilter(keep_id := -2, jump := false) -> void:
	if keep_id == -2 and shown.size():
		keep_id = int(shown[sel].id)
	var toks := SongSearch.tokens(search.text)
	var pool := songs.filter(func(s):
		var c = _course_of(s)
		if c == null:
			return false
		if stars.size() and not stars.has(int(c.lv)):
			return false
		if cat != "" and s.get("cat", "") != cat:
			return false
		if practice_only and not practice.has(s.dir):
			return false
		return true)
	var key := func(s):
		var c = _course_of(s)
		match SORTS[sort]:
			"stars": return -c.lv
			"rating": return -(c.rt[0] if c.has("rt") else -1.0)  # unrated last
			"peak speed": return -c.pk
			"BPM": return -c.bpm[1]
			"notes": return -c.n
		return 0
	var before := func(a, b):
		var ka = key.call(a)
		var kb = key.call(b)
		return ka < kb if ka != kb else a.title.naturalnocasecmp_to(b.title) < 0
	heads = {}
	_q_toks = toks
	if toks.is_empty():
		shown = pool
		shown.sort_custom(before)
	else:  # grouped by where the words matched: artist, title, series ... (song_search.gd)
		var res := SongSearch.search(pool, toks, before)
		shown = res.songs
		heads = res.heads
	_hc.resize(shown.size())
	var running := 0
	for i in shown.size():
		if heads.has(i):
			running += 1
		_hc[i] = running
	var found := -1
	for i in shown.size():
		if int(shown[i].id) == keep_id:
			found = i
	# the kept song gone (filtered out, or removed from the library): stay at the same place
	sel = found if found >= 0 else clampi(sel, 0, maxi(0, shown.size() - 1))
	if jump and toks.size():  # typing: the best match is the first one
		sel = 0
	scroll = sel
	_selected_changed()


const SPEED_MIN := 0.5
const SPEED_MAX := 2.0
const SPEED_STEP := 0.05


## Speed for the next play and for the preview: pitch follows tempo, as when a song is sped up.
func set_speed(v: float) -> void:
	var to := clampf(snappedf(v, SPEED_STEP), SPEED_MIN, SPEED_MAX)
	if is_equal_approx(to, speed):
		return
	speed = to
	preview.pitch_scale = speed
	speed_at = Time.get_ticks_msec() / 1000.0
	speed_changed.emit(speed)


func _selected():
	return shown[sel] if sel < shown.size() else null


func _selected_changed() -> void:
	var s = _selected()
	var id := int(s.id) if s else -1
	if id == _last_id:  # the same song (another course, a filter): the stage eases to the new numbers
		return
	_last_id = id
	changed_at = Time.get_ticks_msec() / 1000.0
	if s and id != preview_id:
		_stop_preview()


# ---------- keys ----------

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed:
		return
	if search.has_focus():
		return  # _search_keys handles it
	var code: Key = event.physical_keycode
	if _help:
		if not event.echo:
			_help = false
		get_viewport().set_input_as_handled()
		return
	if not _menu.is_empty():
		_menu_keys(code, event.echo)
		get_viewport().set_input_as_handled()
		return
	if code == KEY_F1 and not event.echo:
		_help = true
		get_viewport().set_input_as_handled()
		return
	if event.ctrl_pressed and code in [KEY_UP, KEY_DOWN]:
		set_speed(speed + (SPEED_STEP if code == KEY_UP else -SPEED_STEP))
		get_viewport().set_input_as_handled()
		return
	var handled := true
	match code:
		KEY_D, KEY_UP: _move(-1)
		KEY_K, KEY_DOWN: _move(1)
		KEY_PAGEUP:
			if heads.size() > 1:
				_move_group(-1)
			else:
				_move(-8)
		KEY_PAGEDOWN:
			if heads.size() > 1:
				_move_group(1)
			else:
				_move(8)
		KEY_LEFT: _course_step(-1)
		KEY_RIGHT: _course_step(1)
		KEY_F, KEY_J, KEY_ENTER, KEY_KP_ENTER:
			if not event.echo:
				_play()
		KEY_SLASH:
			search.grab_focus()
		KEY_TAB:
			sort = (sort + 1) % SORTS.size()
			_refilter()
		KEY_C:
			var i := cats.find(cat)
			cat = cats[i + 1] if i + 1 < cats.size() else ""
			_refilter()
		KEY_P:
			practice_only = not practice_only
			_refilter()
		KEY_M:
			if not event.echo:
				_toggle_pause()
		KEY_BACKSPACE:
			_clear_filters()
		KEY_F2: calibrate.emit()
		KEY_S: if not event.echo: skins.emit()
		KEY_G:
			if not event.echo:
				var cur_g = _selected()
				diagnose.emit(cur_g if cur_g else {}, course)
		KEY_H:
			if not event.echo:
				var cur = _selected()
				progress.emit(cur if cur else {}, course)
		KEY_F4: settings.emit()
		_:
			if code >= KEY_0 and code <= KEY_9 and not event.echo:
				var lv := 10 if code == KEY_0 else code - KEY_0
				if stars.has(lv):
					stars.erase(lv)
				else:
					stars[lv] = true
				_refilter()
			else:
				handled = false
	if handled:
		get_viewport().set_input_as_handled()


# ---------- mouse ----------

func _hit_at(pos: Vector2) -> Variant:
	for h in _hits:
		if h[0].has_point(pos):
			return h
	if pos.y >= _list_top():  # the list is clipped there: a row's hidden part takes no clicks
		for h in _row_hits:
			if h[0].has_point(pos):
				return h
	return null


func _gui_input(event: InputEvent) -> void:
	if not is_processing_input():  # settings panel open
		return
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_bar_drag = false
		return
	if event is InputEventMouseMotion:
		if _bar_drag:
			_bar_to(event.position.y)
			return
		var h = _hit_at(event.position)
		var was := _hover
		_hover = ""
		if h != null:
			_hover = "%s:%s" % [h[1], h[2]]
		if _hover != was:
			_hover_since = Time.get_ticks_msec() / 1000.0
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h else Control.CURSOR_ARROW
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if _help or not _menu.is_empty():
					accept_event()
					return
				if event.ctrl_pressed:
					set_speed(speed + (SPEED_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else -SPEED_STEP))
					accept_event()
					return
				# precise touchpads report fractions; step once per whole notch
				_wheel += (event.factor if event.factor > 0.0 else 1.0) * (-1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0)
				_scroll_steps()
			MOUSE_BUTTON_LEFT:
				search.release_focus()
				if _help:
					_help = false
					accept_event()
					return
				var h = _hit_at(event.position)
				if not _menu.is_empty():  # a click on a row picks it; anywhere else just closes the menu
					if h != null and h[1] == "item":
						_menu_pick(h[2])
					elif h != null and h[1] == "menu" and h[2] == _menu.id:
						_menu = {}
					else:
						_menu = {}
					accept_event()
					return
				if h == null:
					return
				match h[1]:
					"menu":
						_open_menu(h[2], h[3])
					"nav":
						match h[2]:
							"diagnose":
								var cur_d = _selected()
								diagnose.emit(cur_d if cur_d else {}, course)
							"skins": skins.emit()
							"calibrate": calibrate.emit()
							"settings": settings.emit()
							"help": _help = true
					"practice":
						practice_only = not practice_only
						thumps.k.play()
						_refilter()
					"clear":
						_clear_filters()
					"search":
						search.grab_focus()
					"search_clear":
						search.text = ""
						_refilter()
						search.grab_focus()
					"speed":
						set_speed(1.0 if h[2] == 0 else speed + h[2] * SPEED_STEP)
					"seek":
						_seek(event.position.x)
					"bar":
						_bar_drag = true
						_bar_to(event.position.y)
					"row":
						if h[2] == sel:
							_play()
						else:
							sel = h[2]
							thumps.k.play()
							_selected_changed()
					"chip":
						if h[2] != course:
							var keep := int(_selected().id)
							course = h[2]
							thumps.d.play()
							_refilter(keep)
					"play":
						_play()
					"pause":
						_toggle_pause()
					"group":
						sel = h[2]
						thumps.k.play()
						_selected_changed()
					"history":
						var cur_song = _selected()
						if cur_song:
							progress.emit(cur_song, course)
		accept_event()
	elif event is InputEventPanGesture:  # two-finger touchpad scroll
		if event.ctrl_pressed:
			return
		_wheel += event.delta.y
		_scroll_steps()
		accept_event()


func _scroll_steps() -> void:
	while absf(_wheel) >= 1.0:
		var d := 1 if _wheel > 0.0 else -1
		_wheel -= d
		_move(d)


func _search_keys(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	match event.keycode:
		KEY_UP, KEY_DOWN:
			if event.ctrl_pressed:
				set_speed(speed + (SPEED_STEP if event.keycode == KEY_UP else -SPEED_STEP))
			else:
				_move(-1 if event.keycode == KEY_UP else 1)
		KEY_PAGEUP, KEY_PAGEDOWN:
			var dir := -1 if event.keycode == KEY_PAGEUP else 1
			if heads.size() > 1:
				_move_group(dir)
			else:
				_move(dir * 8)
		KEY_ENTER, KEY_KP_ENTER:
			search.release_focus()
			_play()
		KEY_ESCAPE:
			search.text = ""
			_refilter()
			search.release_focus()
		_:
			return
	search.accept_event()


func _move(d: int) -> void:
	if shown.is_empty():
		return
	var to := clampi(sel + d, 0, shown.size() - 1)
	if to != sel:
		sel = to
		thumps.k.play()
		_selected_changed()


func _course_step(d: int) -> void:
	var s = _selected()
	var keep := int(s.id) if s else -1
	course = COURSES[posmod(COURSES.find(course) + d, COURSES.size())]
	thumps.d.play()
	_refilter(keep)


func _play() -> void:
	var s = _selected()
	if s == null:
		return
	thumps.d.play()
	Settings.set_v("course", _course_of(s).name)
	Settings.set_v("last_song", int(s.id))
	hold_preview = true
	_stop_preview()
	play.emit(s, _course_of(s).name, cache.get(int(s.id)))


# ---------- preview ----------

func _process(delta: float) -> void:
	if not visible:
		return
	scroll = lerpf(scroll, sel, minf(1.0, delta * 14.0))
	var s = _selected()
	var cur: String = s.dir if s else ""
	if cur != _bg_dir:  # the backdrop crossfades to the new song's cover
		_bg_prev = _bg_dir
		_bg_dir = cur
		_bg_t = 0.0
	_bg_t = minf(1.0, _bg_t + delta / 0.45)
	var target := _tint
	if s:
		var cv = _cover(s.dir)
		target = cv[2] if cv else level_color(_course_of(s).lv).darkened(0.1)
	_tint = _tint.lerp(target, 1.0 - exp(-delta * 7.0))
	_ease_stage(delta, s)
	for id in _xf:
		_xf[id].t = minf(1.0, _xf[id].t + delta / 0.38)
	_refresh_hist()
	var now := Time.get_ticks_msec() / 1000.0
	if s and not paused and not hold_preview and now - changed_at > PREVIEW_DELAY and preview_id != int(s.id):
		_start_preview(s)
	if preview.playing and not _looping and preview.get_playback_position() > preview_start + PREVIEW_LEN:
		# once: restarting this fade every frame kept it from ever finishing, so the preview
		# sat near-silent after its first 22 s and never came back
		_fade_to(-40.0, 0.6, func(): preview.play(preview_start); _fade_to(0.0, 0.5))
		_looping = true
	if Settings.render_due:
		var vp := get_viewport_rect().size
		_bv.size = vp
		_wv.position = Vector2(0, _list_top())
		_wv.size = Vector2(vp.x, vp.y - _list_top() - 14.0)
		_bv.queue_redraw()
		_wv.queue_redraw()
		queue_redraw()
	_trim_covers()  # also while no cover finishes loading, so a fast scroll cannot hold the cap open


## Where a song's preview starts: its DEMOSTART kept inside the audio. Four songs have a negative one
## (Hololive Ondo is -0.287), and asked to play from before 0 the vorbis decoder fails on every mix
## ("Error during vorbis synthesis -135") and loses count of the position.
static func _preview_pos(s: Dictionary, stream: AudioStream) -> float:
	var top := maxf(0.0, stream.get_length() - 2.0) if stream else 0.0
	var pv = s.get("pv")
	return clampf(float(pv) if pv != null else 0.0, 0.0, top)


## at: -1 starts at the song's own preview point; a position continues from there (resuming a
## paused preview whose stream is still in the cache).
func _start_preview(s: Dictionary, at := -1.0) -> void:
	var id := int(s.id)
	preview_id = id
	if cache.has(id):
		var stream: AudioStream = cache[id]
		preview.stream = stream
		preview.stream_paused = false
		preview_start = _preview_pos(s, stream) if at < 0.0 else clampf(at, 0.0, maxf(0.0, stream.get_length() - 2.0))
		preview.volume_db = -40.0
		preview.play(preview_start)
		_fade_to(0.0, 0.25)
		return
	if loading.has(id):
		return
	if str(s.get("audio", "")) in ["", "<null>"]:
		_fade_to(-40.0, 0.3, func(): preview.stop())  # a song without an audio file: no preview
		return
	loading[id] = true
	var path := Settings.library.path_join(s.audio)
	# decode off the main thread: no stall while browsing. Every task must be waited on once
	# (see _loaded), or Godot frees it twice at exit ("double free or corruption" on quit).
	_tasks[id] = WorkerThreadPool.add_task(func():
		var stream := load_audio(path)
		_loaded.call_deferred(id, stream))


func _loaded(id: int, stream: AudioStream) -> void:
	if _tasks.has(id):
		WorkerThreadPool.wait_for_task_completion(_tasks[id])  # done already; this releases it
		_tasks.erase(id)
	loading.erase(id)
	if stream == null:
		return
	cache[id] = stream
	cache_order.erase(id)
	cache_order.append(id)
	while cache_order.size() > CACHE:
		cache.erase(cache_order.pop_front())
	var s = _selected()
	if s and int(s.id) == id and preview_id == id and not preview.playing and not paused:
		preview_id = -1  # start it now
		_start_preview(s)


var _tween: Tween


var _looping := false  ## the end-of-preview fade is running


func _fade_to(db: float, secs: float, then := Callable()) -> void:
	_looping = false  # any other fade replaces (kills) the loop one
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(preview, "volume_db", db, secs)
	if then.is_valid():
		_tween.tween_callback(then)


func _exit_tree() -> void:
	for t in _tasks.values() + _gtasks.values() + _ctasks.values():  # quitting mid-decode: let it finish so it can be released
		WorkerThreadPool.wait_for_task_completion(t)
	_tasks.clear()
	_gtasks.clear()
	_ctasks.clear()


## hidden (a run starts, another page opens): the preview stops at once, not after a fade
func _on_visibility() -> void:
	if visible:
		hold_preview = false
		return
	if _tween:
		_tween.kill()
	_looping = false
	preview_id = -1
	preview.stream_paused = false
	preview.stop()
	preview.volume_db = 0.0


func _stop_preview() -> void:
	preview_id = -1
	if preview.playing:
		_fade_to(-40.0, 0.08, func(): preview.stop())


## M, or the button by the song bar: pause the preview where it is, or carry on.
func _toggle_pause() -> void:
	if paused:
		_resume_preview()
	else:
		_pause_preview()
	thumps.k.play()


## Pause: fade out quickly, then hold the stream at the position it reached (stream_paused, not
## stop), so the same song can carry on from exactly there.
func _pause_preview() -> void:
	paused = true
	if not preview.playing or preview.stream_paused:
		_paused_id = -1  # nothing was playing: resuming starts the selected song from its point
		_paused_pos = -1.0
		return
	_paused_id = preview_id
	_paused_pos = preview.get_playback_position()
	_fade_to(-40.0, 0.15, func(): preview.stream_paused = true; _paused_pos = preview.get_playback_position())


## Carry on: the song that was paused from where it held, another song from its preview point.
## While paused, a song change starts nothing; this is what starts the selected song again.
func _resume_preview() -> void:
	paused = false
	var s = _selected()
	if s == null:
		return
	var id := int(s.id)
	var held: bool = id == _paused_id and _paused_pos >= 0.0
	var at: float = _paused_pos if held else -1.0
	_paused_id = -1
	_paused_pos = -1.0
	if held and preview_id == id and preview.stream != null:  # still held on its stream: let it run
		preview.stream_paused = false
		_fade_to(0.0, 0.2)
		return
	_start_preview(s, at)


## ogg / mp3 from disk (also used by main to play)
static func load_audio(path: String) -> AudioStream:
	match path.get_extension().to_lower():
		"ogg":
			return AudioStreamOggVorbis.load_from_file(path)
		"mp3":
			var mp3 := AudioStreamMP3.new()
			mp3.data = FileAccess.get_file_as_bytes(path)
			return mp3
	return null


# ---------- drawing ----------

const LEVEL_STOPS := [Color("#4aa3ff"), Color("#3ed1a0"), Color("#ffcf3d"), Color("#ff8a3a"), Color("#ff3a4f"), Color("#ff4fd8")]
const DENSITY_STOPS := [[0.0, Color("#3b5bdb")], [4.0, Color("#31c4ff")], [8.0, Color("#ffcf3d")], [11.0, Color("#ff5b3a")], [14.0, Color("#ff4fd8")]]
const DENSITY_STEP := 0.25  ## notes/s between entries of the colour table
static var _density_lut := PackedColorArray()
const SKY_CHARS := "0123456789abcdefghijklmnopqrstuvwxyz"


## star level -> colour: blue (easy) through green, gold, orange, red to pink (10)
static func level_color(lv: float) -> Color:
	var p := clampf((lv - 1.0) / 9.0, 0.0, 1.0) * (LEVEL_STOPS.size() - 1)
	return LEVEL_STOPS[int(p)].lerp(LEVEL_STOPS[mini(int(p) + 1, LEVEL_STOPS.size() - 1)], p - int(p))


## notes per second -> colour, absolute so songs compare: blue slow, gold ~8/s, red/pink 12+/s
## (read from a table: the stage asks for a few hundred of these every frame)
static func density_color(nps: float) -> Color:
	if _density_lut.is_empty():
		for i in int(16.0 / DENSITY_STEP) + 1:
			var v := i * DENSITY_STEP
			var col: Color = DENSITY_STOPS[-1][1]
			for j in DENSITY_STOPS.size() - 1:
				if v <= DENSITY_STOPS[j + 1][0]:
					col = DENSITY_STOPS[j][1].lerp(DENSITY_STOPS[j + 1][1], (v - DENSITY_STOPS[j][0]) / (DENSITY_STOPS[j + 1][0] - DENSITY_STOPS[j][0]))
					break
			_density_lut.append(col)
	return _density_lut[clampi(roundi(nps / DENSITY_STEP), 0, _density_lut.size() - 1)]


const MARQUEE_PAUSE := 1.4  ## s the start of a long line stays put before it moves
const MARQUEE_SPEED := 70.0  ## px/s
const MARQUEE_GAP := 70.0  ## px between the end of the line and its next pass
const PAN_PAUSE := 1.5  ## s a title that doesn't fit rests at each end before it pans
const PAN_SPEED := 45.0  ## px/s, its slow ping-pong
const PAN_FADE := 24.0  ## px of soft fade at both clip edges
var _glyph_x := {}  ## "size|text" -> x of each character's left edge (+ the total at the end)


## One line that fits is drawn as is; one that doesn't runs by like a billboard: it waits at its
## start, slides left (so the rest comes into view, read left to right), and comes round again,
## fading at both ends instead of being cut. The clock restarts when the selection changes.
func _marquee(text: String, pos: Vector2, size: int, col: Color, width: float, f := UI.REG) -> void:
	if text == "":
		return
	var fnt := UI.face(f)
	var total := UI.tw(text, size, f)
	if total <= width:
		UI.text(self, text, pos, size, col, f)
		return
	var key := "%d|%d|%s" % [f, size, text]
	if not _glyph_x.has(key):
		if _glyph_x.size() > 64:
			_glyph_x.clear()
		var xs := PackedFloat32Array([0.0])
		var run := 0.0
		for ch in text:
			run += fnt.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			xs.append(run)
		_glyph_x[key] = xs
	var xs: PackedFloat32Array = _glyph_x[key]
	var span := xs[-1] + MARQUEE_GAP  # one pass: the line and the gap after it
	var since := Time.get_ticks_msec() / 1000.0 - changed_at
	var cycle := MARQUEE_PAUSE + span / MARQUEE_SPEED
	var phase := fposmod(since, cycle)
	var shift := maxf(0.0, phase - MARQUEE_PAUSE) * MARQUEE_SPEED
	var fade := 28.0
	for pass_i in 2:  # the line, and the next copy coming in behind it
		var ox := pass_i * span - shift
		var first := -1  # the characters fully clear of the fades are drawn as one string
		var last := -1
		for i in text.length():
			var gx := ox + xs[i]
			var gw := xs[i + 1] - xs[i]
			if gx + gw < 0.0 or gx > width:
				continue
			if gx >= fade and gx + gw <= width - fade:
				if first < 0:
					first = i
				last = i
				continue
			var k := minf(clampf(gx / fade, 0.0, 1.0), clampf((width - gx - gw) / fade, 0.0, 1.0))
			if k > 0.0:  # the few characters in a fade, one by one with their own alpha
				draw_string(fnt, pos + Vector2(gx, 0), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col, col.a * k))
		if first >= 0:
			draw_string(fnt, pos + Vector2(ox + xs[first], 0), text.substr(first, last - first + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## One copy of a line that doesn't fit: it rests at its start, pans slowly to its end, rests,
## and pans back (ping-pong), fading out at both clip edges. The clock restarts when the
## selection changes, as the marquee's does.
func _pan_text(text: String, pos: Vector2, size: int, col: Color, width: float, f := UI.REG) -> void:
	if text == "":
		return
	var total := UI.tw(text, size, f)
	if total <= width:
		UI.text(self, text, pos, size, col, f)
		return
	var key := "%d|%d|%s" % [f, size, text]
	var fnt := UI.face(f)
	if not _glyph_x.has(key):
		if _glyph_x.size() > 64:
			_glyph_x.clear()
		var xs0 := PackedFloat32Array([0.0])
		var run := 0.0
		for ch in text:
			run += fnt.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			xs0.append(run)
		_glyph_x[key] = xs0
	var xs: PackedFloat32Array = _glyph_x[key]
	var travel := total - width
	var leg := travel / PAN_SPEED
	var ph := fposmod(Time.get_ticks_msec() / 1000.0 - changed_at, PAN_PAUSE * 2.0 + leg * 2.0)
	var off := travel
	if ph < PAN_PAUSE:
		off = 0.0
	elif ph < PAN_PAUSE + leg:
		off = (ph - PAN_PAUSE) * PAN_SPEED
	elif ph < PAN_PAUSE * 2.0 + leg:
		off = travel
	else:
		off = travel - (ph - PAN_PAUSE * 2.0 - leg) * PAN_SPEED
	var first := -1
	var last := -1
	for i in text.length():
		var gx := xs[i] - off
		var gw := xs[i + 1] - xs[i]
		if gx + gw < 0.0 or gx > width:
			continue
		if gx >= PAN_FADE and gx + gw <= width - PAN_FADE:
			if first < 0:
				first = i
			last = i
			continue
		var k := minf(clampf(gx / PAN_FADE, 0.0, 1.0), clampf((width - gx - gw) / PAN_FADE, 0.0, 1.0))
		if k > 0.0:
			draw_string(fnt, pos + Vector2(gx, 0), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col, col.a * k))
	if first >= 0:
		draw_string(fnt, pos + Vector2(xs[first] - off, 0), text.substr(first, last - first + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _beat() -> float:
	## 0..1 pulse on the preview's beat (1 right on the beat), 0 when silent
	var s = _selected()
	if paused or not preview.playing or s == null or preview_id != int(s.id):
		return 0.0
	var g := _grid(s)
	if g.starts.is_empty():
		return 0.0
	# what is heard now: the mixer's position, less the output buffer (as SongClock does)
	var heard := preview.get_playback_position() + (AudioServer.get_time_since_last_mix() - SongClock.latency()) * speed
	var t: float = heard + g.offset  # chart time
	var i: int = clampi(g.starts.bsearch(t + 1e-6) - 1, 0, g.starts.size() - 1)  # measure holding t
	var ph := fposmod((t - g.starts[i]) * g.bpms[i] / 60.0, 1.0)
	return pow(1.0 - ph, 3.0)


## Where the beats fall: the chart's OFFSET and each measure's start and BPM, so the pulse
## follows BPM changes and lands on the chart's beat, not the audio file's zero. Parsed on a
## worker (30-130 ms); empty until it's done.
func _grid(s: Dictionary) -> Dictionary:
	var key := "%d:%s" % [int(s.id), course]
	if grids.has(key):
		return grids[key]
	if not _gtasks.has(key):
		var path := Settings.library.path_join(s.tja)
		var cs = _course_of(s)
		var want: String = cs.name if cs else ""
		_gtasks[key] = WorkerThreadPool.add_task(func():
			_grid_built.call_deferred(key, _build_grid(path, want)))
	return EMPTY_GRID


static func _build_grid(path: String, want: String) -> Dictionary:
	var g := {"offset": 0.0, "starts": [], "bpms": []}
	var chart := Tja.parse(Tja.read_file(path))
	var c = null
	for k in chart.courses:
		if c == null or k.name == want:
			c = k
	if c == null:
		return g
	g.offset = chart.offset
	var ms: Array = c.measures.duplicate()
	ms.sort_custom(func(a, b): return a.t < b.t)  # branches overlap in time
	for m in ms:
		if g.starts.size() and absf(m.t - g.starts[-1]) < 1e-6:
			continue
		g.starts.append(m.t)
		g.bpms.append(m.bpm)
	return g


func _grid_built(key: String, g: Dictionary) -> void:
	WorkerThreadPool.wait_for_task_completion(_gtasks[key])  # done already; this releases it
	_gtasks.erase(key)
	grids[key] = g


func _list_top() -> float:
	return LIST_BASE + (CHIPS_H if heads.size() > 1 else 0.0)


func _draw_bg_layer() -> void:
	_sync_colours()
	var vp := get_viewport_rect().size
	_draw_backdrop(vp.x, vp.y, _beat())


func _draw_list_layer() -> void:
	_sync_colours()
	var vp := get_viewport_rect().size
	_row_hits.clear()
	_wv.draw_set_transform(Vector2(0, -_wv.position.y))  # the list's code works in screen coordinates
	_draw_wheel(vp.x, vp.y, _beat())
	_wv.draw_set_transform(Vector2.ZERO)


func _sync_colours() -> void:
	C_BG = Palette.bg
	C_PLATE = Palette.plate
	C_PLATE_ON = Palette.plate_on
	C_RIM = Palette.rim
	C_PAPER = Palette.paper
	C_MIST = Palette.mist
	C_GOLD = Palette.accent


func _draw() -> void:
	_sync_colours()
	var W := get_viewport_rect().size.x
	var H := get_viewport_rect().size.y
	_hits.clear()
	var beat := _beat()
	_draw_header(W)
	_draw_group_chips()
	var s = _selected()
	if s:
		_draw_stage(s, W, H, beat)
	else:
		UI.text(self, "No songs match. Backspace clears the filters.", Vector2(LIST_X + ARC, H / 2.0), 18, C_MIST)
	_draw_nav()
	_draw_menu()
	_draw_tooltip(W, H)
	if _help:
		_draw_help(W, H)


# ---------- backdrop ----------

## One song's cover, blurred, over the whole screen (a song without a cover gets a wash of its colour).
func _backdrop_layer(dir: String, a: float, W: float, H: float) -> void:
	if a <= 0.0 or dir == "":
		return
	var cv = _cover_tex.get(dir)
	if cv:
		_cover_used[dir] = Time.get_ticks_msec()  # it was drawn: the trim must not drop it mid-fade
		_bv.draw_texture_rect(cv[1], Rect2(0, 0, W, H), false, Color(1, 1, 1, 0.56 * a))
	else:
		UI.fade_v(_bv, Rect2(0, 0, W, H), Color(_tint, 0.34 * a), Color(_tint, 0.05 * a))


## The cover of the selected song fills the screen, blurred, and crossfades to the next one's;
## darker where the list is, at the top and at the bottom, so text always reads.
func _draw_backdrop(W: float, H: float, beat: float) -> void:
	_bv.draw_rect(Rect2(0, 0, W, H), C_BG)
	_backdrop_layer(_bg_prev, 1.0 - _bg_t, W, H)
	_backdrop_layer(_bg_dir, _bg_t, W, H)
	_bv.draw_rect(Rect2(0, 0, W, H), Color(C_BG, 0.34))
	UI.fade_h(_bv, Rect2(0, 0, W * 0.68, H), Color(C_BG, 0.84), Color(C_BG, 0.0))
	UI.fade_v(_bv, Rect2(0, 0, W, 120), Color(C_BG, 0.7), Color(C_BG, 0.0))
	UI.fade_v(_bv, Rect2(0, H - 160, W, 160), Color(C_BG, 0.0), Color(C_BG, 0.85))
	UI.glow(_bv, Vector2(STAGE_X + 110.0, 190.0), 420.0, Color(_tint, 0.20 + 0.06 * beat))


# ---------- header ----------

func _draw_header(W: float) -> void:
	draw_rect(Rect2(LIST_X, 22, 18, 2), C_GOLD)
	UI.text(self, "TAIKO PRACTICE", Vector2(LIST_X + 26, 28), 11, Color(C_PAPER, 0.8), UI.CAPS)
	var right := LIST_X + LIST_W - ARC - 4.0
	# the search box
	var box := Rect2(LIST_X, SEARCH_Y, right - LIST_X, 36)
	var focus := search.has_focus()
	UI.plate(self, box, Color(1, 1, 1, 0.1 if focus else 0.06), Color(C_GOLD, 0.9) if focus else Color(1, 1, 1, 0.16), 8.0)
	UI.icon(self, "search", box.position + Vector2(17, 18), 15.0, C_GOLD if focus else C_MIST)
	_hits.append([Rect2(box.position, Vector2(32, 36)), "search", 0])
	if search.text != "":
		var hot: bool = _hover == "search_clear:0"
		if hot:
			draw_rect(Rect2(box.end.x - 34, box.position.y + 4.0, 28, 28), Color(1, 1, 1, 0.1))
		UI.icon(self, "close", Vector2(box.end.x - 20, box.position.y + 18.0), 12.0, C_PAPER if hot else C_MIST)
		_hits.append([Rect2(box.end.x - 36, box.position.y, 36, 36), "search_clear", 0])
	elif not focus:
		UI.keycap(self, "/", "", box.end.x - 32, box.position.y + 23.0, Color(C_PAPER, 0.6), Color(0, 0, 0, 0))
	# the filters: each one a button with a menu
	var x := LIST_X
	var y := FILTER_Y
	var cc = _selected()
	var c = _course_of(cc) if cc else null
	x = _filter_btn(x, y, "course", "course", course.to_upper(), level_color(c.lv) if c else C_MIST, false)
	var star_text := "ALL"
	if stars.size():
		var lv := stars.keys()
		lv.sort()
		star_text = ",".join(lv.map(func(n): return str(n)))
	x = _filter_btn(x, y, "stars", "star", UI.fit(star_text, 58.0, 10, UI.CAPS), C_GOLD if stars.size() else C_MIST, stars.size() > 0)
	x = _filter_btn(x, y, "cat", "tag", UI.fit(cat.to_upper() if cat != "" else "CATEGORY", 96.0, 10, UI.CAPS), C_GOLD if cat != "" else C_MIST, cat != "")
	x = _filter_btn(x, y, "sort", "sort", SORTS[sort].to_upper(), C_MIST, false)
	# in practice: an on/off
	var pr := Rect2(x, y, 26, 24)
	_hits.append([pr, "practice", 0])
	UI.plate(self, pr, Color(C_GOLD, 0.25) if practice_only else Color(1, 1, 1, 0.1 if _hover == "practice:0" else 0.04), Color(C_GOLD, 0.9) if practice_only else Color(1, 1, 1, 0.14), 5.0)
	UI.icon(self, "flag", pr.get_center(), 12.0, C_GOLD if practice_only else C_MIST)
	x += 32.0
	if stars.size() or cat != "" or practice_only or search.text != "":
		var cl := Rect2(x, y, 26, 24)
		_hits.append([cl, "clear", 0])
		if _hover == "clear:0":
			draw_rect(cl, Color(1, 1, 1, 0.1))
		UI.icon(self, "close", cl.get_center(), 10.0, C_PAPER)
	UI.text(self, "%s %s" % [UI.grouped(shown.size()), "SONG" if shown.size() == 1 else "SONGS"], Vector2(right, y + 17.0), 10, Color(C_PAPER, 0.75), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(Vector2(LIST_X, LIST_BASE - 6.0), Vector2(right, LIST_BASE - 6.0), Color(1, 1, 1, 0.1), 1.0)


## a filter button: icon, its value, a chevron. Returns the x after it.
func _filter_btn(x: float, y: float, id: String, icon_name: String, label: String, col: Color, active: bool) -> float:
	var w := 24.0 + UI.tw(label, 10, UI.CAPS) + 22.0
	var r := Rect2(x, y, w, 24)
	var open_now: bool = _menu.get("id", "") == id
	var hot: bool = open_now or _hover == "menu:" + id
	UI.plate(self, r, Color(C_GOLD, 0.2) if active else Color(1, 1, 1, 0.1 if hot else 0.04), Color(C_GOLD, 0.9) if active or open_now else Color(1, 1, 1, 0.26 if hot else 0.14), 5.0)
	UI.icon(self, icon_name, Vector2(x + 13, y + 12), 11.0, col)
	UI.text(self, label, Vector2(x + 24, y + 16), 10, C_PAPER if hot or active else Color(C_PAPER, 0.85), UI.CAPS)
	UI.icon(self, "chevron", Vector2(r.end.x - 11, y + 13), 8.0, C_PAPER if hot else C_MIST)
	_hits.append([r, "menu", id, r])
	return x + w + 6.0


# ---------- menus ----------

func _open_menu(id: String, anchor: Rect2) -> void:
	var items: Array = []
	var multi := false
	match id:
		"course":
			var s = _selected()
			for name in COURSES:
				var cc = s.courses.get(name) if s else null
				items.append(["%s%s" % [name, "   ★%d" % int(cc.lv) if cc else ""], name, name == course])
		"sort":
			for i in SORTS.size():
				items.append(["By " + SORTS[i], i, i == sort])
		"cat":
			items.append(["All categories", "", cat == ""])
			for k in cats:
				items.append([k, k, k == cat])
		"stars":
			multi = true
			for lv in range(1, 11):
				items.append(["★ %d" % lv, lv, stars.has(lv)])
	var w := 180.0
	var h := items.size() * 28.0 + 8.0
	if multi:
		w = 236.0
		h = 2 * 40.0 + 8.0 + 30.0
	_menu = {"id": id, "rect": Rect2(anchor.position.x, anchor.end.y + 4.0, w, h), "items": items, "multi": multi}
	_menu_i = 0
	for i in items.size():
		if items[i][2]:
			_menu_i = i
			break
	_menu_t = 0.0
	thumps.k.play()


func _menu_pick(i: int) -> void:
	var item: Array = _menu.items[i]
	match _menu.id:
		"course":
			course = item[1]
			var cur = _selected()
			_refilter(int(cur.id) if cur else -2)
		"sort":
			sort = item[1]
			_refilter()
		"cat":
			cat = item[1]
			_refilter()
		"stars":
			if stars.has(item[1]):
				stars.erase(item[1])
			else:
				stars[item[1]] = true
			item[2] = stars.has(item[1])
			_refilter()
			thumps.k.play()
			return  # stays open: pick several
	thumps.d.play()
	_menu = {}


func _menu_keys(code: Key, echo: bool) -> void:
	var n: int = _menu.items.size()
	var cols: int = 5 if _menu.multi else 1
	match code:
		KEY_UP, KEY_D:
			_menu_i = posmod(_menu_i - cols, n)
		KEY_DOWN, KEY_K:
			_menu_i = posmod(_menu_i + cols, n)
		KEY_LEFT:
			if _menu.multi:
				_menu_i = posmod(_menu_i - 1, n)
		KEY_RIGHT:
			if _menu.multi:
				_menu_i = posmod(_menu_i + 1, n)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_F, KEY_J:
			if not echo:
				_menu_pick(_menu_i)
		KEY_ESCAPE, KEY_TAB:
			_menu = {}


func _draw_menu() -> void:
	if _menu.is_empty():
		return
	_menu_t = minf(1.0, _menu_t + get_process_delta_time() / 0.1)
	var k := 1.0 - pow(1.0 - _menu_t, 3.0)
	var r: Rect2 = _menu.rect
	r.position.y -= (1.0 - k) * 6.0
	UI.shadow(self, r, 16.0, 0.8 * k)
	UI.plate(self, r, Color(C_BG.darkened(0.35), 0.98 * k), Color(1, 1, 1, 0.24 * k), 8.0)
	var items: Array = _menu.items
	if _menu.multi:  # stars: two rows of five, in their own colours
		var cw := (r.size.x - 8.0) / 5.0
		for i in items.size():
			var cell := Rect2(r.position.x + 4.0 + (i % 5) * cw, r.position.y + 4.0 + (i / 5) * 40.0, cw - 2.0, 38.0)
			var on: bool = items[i][2]
			var lc := level_color(items[i][1])
			var hot: bool = _hover == "item:%d" % i or _menu_i == i
			draw_rect(cell, Color(lc, 0.3 * k) if on else Color(1, 1, 1, (0.1 if hot else 0.0) * k))
			if on or hot:
				draw_rect(cell, Color(lc if on else Color.WHITE, (0.9 if on else 0.3) * k), false, 1.0)
			UI.icon(self, "star", cell.position + Vector2(13, 19), 10.0, Color(lc, k))
			UI.text(self, str(items[i][1]), cell.position + Vector2(cell.size.x - 6.0, 26.0), 17, Color(C_PAPER, k), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
			_hits.insert(0, [cell, "item", i])
		UI.text(self, "PICK ANY NUMBER OF LEVELS", Vector2(r.position.x + 10.0, r.end.y - 11.0), 8, Color(C_MIST, k), UI.CAPS)
		return
	for i in items.size():
		var row := Rect2(r.position.x + 4.0, r.position.y + 4.0 + i * 28.0, r.size.x - 8.0, 28.0)
		var hot: bool = _hover == "item:%d" % i or _menu_i == i
		if hot:
			draw_rect(row, Color(1, 1, 1, 0.1 * k))
		var on: bool = items[i][2]
		if on:
			UI.icon(self, "check", row.position + Vector2(14, 14), 11.0, Color(C_GOLD, k))
		UI.text(self, UI.fit(str(items[i][0]), r.size.x - 44.0, 14), row.position + Vector2(28, 19), 14, Color(C_PAPER, k))
		_hits.insert(0, [row, "item", i])


# ---------- the nav on the title's line ----------

## the other screens: [id, icon]. Small icon-only buttons, right-aligned in the left column on the
## line of "TAIKO PRACTICE"; hovering one names it and shows its key (see TIPS).
const NAV := [["diagnose", "diagnose"], ["skins", "skin"], ["calibrate", "calibrate"], ["settings", "settings"], ["help", "help"]]
const TIPS := {
	"nav:diagnose": ["Diagnose — what's really going wrong when you practise", "G"],
	"nav:skins": ["Skins — change how notes and the lane look", "S"], "nav:calibrate": ["Calibrate — tap along to set your timing offset", "F2"],
	"nav:settings": ["Settings — volume, timing, theme and display", "F4"], "nav:help": ["All the keys", "F1"],
	"menu:course": ["Difficulty", "← →"], "menu:stars": ["Only songs with these star levels", "1–0"], "menu:cat": ["Only songs in one category", "C"],
	"menu:sort": ["Order of the list", "Tab"], "practice:0": ["Only songs in your practice list", "P"], "clear:0": ["Clear search and filters", "Backspace"],
	"speed:-1": ["Slower", "Ctrl + ↓"], "speed:1": ["Faster", "Ctrl + ↑"], "speed:0": ["Back to normal speed", ""], "play:0": ["Play this song", "F  J"],
	"bar:0": ["Drag to run through the list", "PgUp PgDn"], "search:0": ["Search", "/"], "history:0": ["Your progress on this chart", "H"],
	"pause:0": ["Pause or resume the preview", "M"],
}


## the other screens: one row of small icon-only buttons on the title's line, right-aligned in the
## left column, so the search box and the list can start higher
func _draw_nav() -> void:
	var gap := 6.0
	var right := LIST_X + LIST_W - ARC - 4.0
	for i in NAV.size():
		var n: Array = NAV[i]
		var x := right - (NAV.size() - i) * NAV_B - (NAV.size() - 1 - i) * gap
		var r := Rect2(x, NAV_Y, NAV_B, NAV_B)
		var hot: bool = _hover == "nav:" + n[0]
		UI.plate(self, r, Color(C_GOLD, 0.18) if hot else Color(C_BG.darkened(0.2), 0.5), Color(C_GOLD, 0.8) if hot else Color(1, 1, 1, 0.13), 6.0)
		UI.icon(self, n[1], r.get_center(), 13.0, C_GOLD if hot else Color(C_PAPER, 0.85))
		_hits.append([r, "nav", n[0]])


## after a short rest on a button: what it does, and its key
func _draw_tooltip(W: float, H: float) -> void:
	if _help or _hover == "" or _bar_drag or not _menu.is_empty() or Time.get_ticks_msec() / 1000.0 - _hover_since < 0.35:
		return
	var tip: Array = TIPS.get(_hover, [])
	if _hover.begins_with("seek"):  # the density bar: its numbers, and that a click jumps the preview
		var ss = _selected()
		var sc = _course_of(ss) if ss else null
		if sc:
			tip = ["Average %.1f/s  ·  peak %d/s  ·  longest 1/4 %d  ·  click to jump" % [sc.avg, roundi(sc.pk), roundi(sc.st)], ""]
	if tip.is_empty():
		return
	var m := get_local_mouse_position()
	var tw := UI.tw(tip[0], 13)
	var kw: float = (UI.tw(tip[1], 11, UI.CAPS) + 22.0) if tip[1] != "" else 0.0
	var w: float = tw + kw + 22.0
	var pos := Vector2(clampf(m.x + 12.0, 8.0, W - w - 8.0), m.y + 22.0)
	if pos.y + 30.0 > H:
		pos.y = m.y - 40.0
	var r := Rect2(pos, Vector2(w, 28))
	UI.shadow(self, r, 8.0, 0.6)
	UI.plate(self, r, Color(C_BG.darkened(0.4), 0.98), Color(1, 1, 1, 0.24), 5.0)
	UI.text(self, tip[0], pos + Vector2(10, 19), 13, C_PAPER)
	if tip[1] != "":
		UI.keycap(self, tip[1], "", pos.x + 18.0 + tw, pos.y + 20.0, C_PAPER, Color(0, 0, 0, 0))


const HELP := [["In the list", [["↑ ↓", "Move (or D K)"], ["PgUp PgDn", "Jump, or next group"], ["F J", "Play (or Enter)"], ["M", "pause / play the preview"], ["← →", "Difficulty"], ["Ctrl + wheel", "Practice speed"]]],
	["Finding songs", [["/", "Search"], ["1–9, 0", "Star filters"], ["C", "Next category"], ["P", "Songs in practice"], ["Tab", "Next sort"], ["Backspace", "Clear filters"]]],
	["Other screens", [["H", "Progress"], ["G", "Diagnose"], ["S", "Skins"], ["F2", "Calibrate"], ["F4", "Settings"], ["F3", "Performance overlay"], ["F11", "Fullscreen"]]]]


func _draw_help(W: float, H: float) -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.55))
	var r := Rect2((W - 860.0) / 2.0, (H - 360.0) / 2.0, 860.0, 360.0)
	UI.shadow(self, r, 20.0, 0.8)
	UI.plate(self, r, Color(C_BG.darkened(0.35), 0.98), Color(1, 1, 1, 0.2), 14.0)
	UI.text(self, "All the keys", r.position + Vector2(30, 44), 26, C_PAPER, UI.BOLD)
	UI.text(self, "Everything also has a button. Hover one to see its key.", r.position + Vector2(210, 42), 13, C_MIST)
	var cw := (r.size.x - 40.0) / 3.0
	for g in HELP.size():
		var x := r.position.x + 30.0 + g * cw
		var y := r.position.y + 84.0
		UI.text(self, HELP[g][0].to_upper(), Vector2(x, y), 11, C_GOLD, UI.CAPS)
		y += 14.0
		for row in HELP[g][1]:
			y += 31.0
			UI.keycap(self, row[0], row[1], x, y, C_PAPER, C_MIST)
	UI.text(self, "ANY KEY OR CLICK TO CLOSE", Vector2(r.end.x - 26.0, r.position.y + 42.0), 9, C_MIST, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


func _clear_filters() -> void:
	stars.clear()
	cat = ""
	practice_only = false
	search.text = ""
	_refilter()


## the song list follows the scroll marker
func _bar_to(y: float) -> void:
	if shown.size() < 2:
		return
	var to := roundi(clampf((y - _bar_rect.position.y) / _bar_rect.size.y, 0.0, 1.0) * (shown.size() - 1))
	if to != sel:
		sel = to
		_selected_changed()


## a click on the density bar: the preview jumps there
func _seek(x: float) -> void:
	var s = _selected()
	if s == null or not preview.playing or preview_id != int(s.id):
		return
	var c = _course_of(s)
	var w := get_viewport_rect().size.x - STAGE_X - 44.0
	var pos := clampf((x - STAGE_X) / w, 0.0, 1.0) * float(c.len)
	var top: float = maxf(0.0, preview.stream.get_length() - 2.0)
	preview_start = minf(pos, top)
	_looping = false
	preview.play(preview_start)


# ---------- the wheel ----------

const LAMP_COL := [Color(0, 0, 0, 0), Color("#8d8fa8"), Color("#ff6b6b"), Color("#5be38a"), Color("#ffd34d"), Color("#fff1b8")]


## the cover of a song as [texture, blur, tint], or null if it has none or hasn't loaded yet (the player and the run page show it too)
func cover_for(dir: String) -> Variant:
	return _cover(dir)  # starts loading it if it isn't yet


## Ease what the stage shows toward the selected chart's numbers. Another song snaps (its entrance
## animation plays); another course of the same song glides, so two courses can be compared by eye.
func _ease_stage(delta: float, s) -> void:
	if s == null:
		return
	var c = _course_of(s)
	if c == null:
		return
	var snap := _d.is_empty()  # the first time only: every later change (song or course) glides
	var k := 1.0 if snap else 1.0 - exp(-delta * 10.0)
	var hs: Dictionary = _hist.get("%s|%s" % [s.dir, course], {})
	var lamp := int(hs.get("lamp", 0))
	var target := {"n": float(c.n), "b0": float(c.bpm[0]), "b1": float(c.bpm[1]), "avg": float(c.avg), "pk": float(c.pk), "st": float(c.st),
		"len": float(c.len), "lv": float(c.lv), "best": float(hs.get("best", 0)), "acc": float(hs.get("acc", 0.0)),
		"prac": 1.0 if practice.has(s.dir) else 0.0}
	var rt: Array = c.rt if c.has("rt") else [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for i in 7:
		target["rt%d" % i] = float(rt[i])
	for key in target:
		_d[key] = target[key] if snap or not _d.has(key) else lerpf(_d[key], target[key], k)
	_lamp_col = LAMP_COL[lamp] if snap else _lamp_col.lerp(LAMP_COL[lamp] if lamp > 0 else Color(1, 1, 1, 0.2), k)
	var sky: String = c.get("sky", "")
	var resized := _d_sky.size() != sky.length()
	if resized:
		_d_sky.resize(sky.length())
	for i in sky.length():
		var v := SKY_CHARS.find(sky[i]) / 2.0
		_d_sky[i] = v if snap or resized else lerpf(_d_sky[i], v, k)
	for name in COURSES:
		var on := 1.0 if name == course else 0.0
		_ladder_on[name] = on if snap or not _ladder_on.has(name) else lerpf(_ladder_on[name], on, k)
		# the ladder's cells: level, rating and density glide; a course the song lacks fades away
		var cc = s.courses.get(name)
		var dl: Dictionary = _dl.get_or_add(name, {"lv": 1.0, "rt": 0.0, "avail": 0.0, "sky": PackedFloat32Array()})
		dl.avail = (1.0 if cc else 0.0) if snap else lerpf(dl.avail, 1.0 if cc else 0.0, k)
		if cc:
			var fresh: bool = snap or dl.avail < 0.08  # coming back from nothing: no counting up from a stale number
			var t_rt: float = float(cc.rt[0]) if cc.has("rt") else 0.0
			dl.lv = float(cc.lv) if fresh else lerpf(dl.lv, float(cc.lv), k)
			dl.rt = t_rt if fresh else lerpf(dl.rt, t_rt, k)
			var sk: String = cc.get("sky", "")
			var nb := mini(24, sk.length())
			if dl.sky.size() != nb:
				dl.sky.resize(nb)
				fresh = true
			for b in nb:
				var v := maxf(SKY_CHARS.find(sk[b * sk.length() / nb]), SKY_CHARS.find(sk[mini(sk.length() - 1, b * sk.length() / nb + 1)])) / 2.0
				dl.sky[b] = v if fresh else lerpf(dl.sky[b], v, k)


## select a song if the current list has it, leaving the filters alone
func select_if_shown(dir: String) -> void:
	for i in shown.size():
		if shown[i].dir == dir:
			if i != sel:
				sel = i
				scroll = sel
				_selected_changed()
			return


## lamps and the runs card: a run was saved, or the key layout changed (each layout has its own scores)
func _refresh_hist() -> void:
	var l := Settings.layout()
	if History.version != _hist_v or l != _hist_layout:
		_hist = History.chart_stats(l)
		_hist_v = History.version
		_hist_layout = l


## the cover of the selected song, or null
func current_cover() -> Variant:
	var s = _selected()
	return _cover_tex.get(s.dir) if s else null


func _lamp_of(s: Dictionary) -> int:
	return int(_hist.get("%s|%s" % [s.dir, course], {}).get("lamp", 0))


func _group_starts() -> Array:
	var st: Array = heads.keys()
	st.sort()
	return st


## A row of chips above the wheel, one per search group with its song count, the group you are in
## lit; click one (or PgUp / PgDn) to jump there. The row slides to keep your group in view.
func _draw_group_chips() -> void:
	if heads.size() < 2:
		return
	var st := _group_starts()
	var cur := 0
	for i in st.size():
		if st[i] <= sel:
			cur = i
	var kinds := []  # per chip: [kind label, name, count text, width]
	for i in st.size():
		var h: Dictionary = heads[st[i]]
		var kind: String = "OTHER " + ("ARTISTS" if h.kind == "artist" else "SERIES") if h.more else {"title": "TITLE", "artist": "ARTIST", "series": "SERIES", "cat": "CATEGORY", "across": "COMBINED", "fuzzy": "CLOSE"}[h.kind]
		var name := UI.fit(str(h.value), 120.0, 11, UI.BOLD)
		var cnt := str(h.count)
		var w := UI.tw(kind, 9, UI.CAPS) + (UI.tw(name, 11, UI.BOLD) + 8.0 if name != "" else 0.0) + UI.tw(cnt, 10, UI.CAPS) + 40.0
		kinds.append([kind, name, cnt, w])
	var left := LIST_X + 4.0
	var right := LIST_X + LIST_W - ARC - 8.0
	var y := LIST_BASE
	var first := 0  # slide until the lit chip fits
	while first < cur:
		var used := 0.0
		for i in range(first, cur + 1):
			used += kinds[i][3] + 6.0
		if used <= right - left - 56.0:
			break
		first += 1
	var x := left
	if first > 0:
		UI.text(self, "◂ %d" % first, Vector2(left, y + 16.0), 10, C_MIST, UI.CAPS)
		x += 40.0
	for i in range(first, st.size()):
		var k: Array = kinds[i]
		if x + k[3] > right - (40.0 if i < st.size() - 1 else 0.0) and i > cur:
			UI.text(self, "+%d ▸" % (st.size() - i), Vector2(right, y + 16.0), 10, C_MIST, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
			break
		var rect := Rect2(x, y, k[3], 24.0)
		var on := i == cur
		var hov := _hover == "group:%d" % st[i]
		UI.plate(self, rect, Color(C_GOLD, 0.2) if on else Color(1, 1, 1, 0.09 if hov else 0.04), Color(C_GOLD, 0.9) if on else Color(1, 1, 1, 0.22 if hov else 0.1), 6.0)
		var tx := x + 11.0
		UI.text(self, k[0], Vector2(tx, y + 16.0), 9, Color(C_GOLD, 0.95) if on else Color(C_MIST, 0.85), UI.CAPS)
		tx += UI.tw(k[0], 9, UI.CAPS) + 8.0
		if k[1] != "":
			UI.text(self, k[1], Vector2(tx, y + 16.0), 11, C_PAPER if on else Color(C_PAPER, 0.8), UI.BOLD)
		UI.text(self, k[2], Vector2(rect.end.x - 11.0, y + 16.0), 10, C_GOLD if on else Color(C_MIST, 0.8), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		_hits.append([rect, "group", st[i]])
		x += k[3] + 6.0


## to the next or previous group of a search (the start of the current one first, going back)
func _move_group(d: int) -> void:
	var st := _group_starts()
	if st.is_empty():
		return
	var cur := 0
	for i in st.size():
		if st[i] <= sel:
			cur = i
	var to := clampi(cur + d, 0, st.size() - 1)
	if d < 0 and sel > st[cur]:
		to = cur
	if st[to] != sel:
		sel = st[to]
		thumps.k.play()
		_selected_changed()


## header rows above the groups of a search, counted up to a (fractional) scroll position
func _heads_at(pos: float) -> float:
	if _hc.is_empty():
		return 0.0
	var i0 := clampi(int(floor(pos)), 0, _hc.size() - 1)
	var i1 := clampi(i0 + 1, 0, _hc.size() - 1)
	return lerpf(float(_hc[i0]), float(_hc[i1]), clampf(pos - i0, 0.0, 1.0))


const HEAD_NAMES := {"title": "TITLE", "artist": "ARTIST", "series": "SERIES", "cat": "CATEGORY", "across": "MATCHES ACROSS FIELDS", "fuzzy": "CLOSE MATCHES"}


## A search group's header: what the words matched in (tracked capitals), the name that matched
## ("Azu♪"), and how many songs are under it.
func _draw_head(h: Dictionary, x: float, cy: float, a: float) -> void:
	var right := LIST_X + LIST_W - ARC - 8.0
	var name: String = HEAD_NAMES[h.kind]
	if h.more:
		name = "OTHER " + ("ARTISTS" if h.kind == "artist" else "SERIES")
	UI.text(_wv, name, Vector2(x + 4.0, cy + 5.0), 10, Color(C_GOLD, a), UI.CAPS)
	var tx := x + 4.0 + UI.tw(name, 10, UI.CAPS) + 12.0
	var value := str(h.value)
	if value != "":
		UI.text(_wv, UI.fit(value, right - tx - 50.0, 15, UI.BOLD), Vector2(tx, cy + 6.0), 15, Color(C_PAPER, a), UI.BOLD)
	UI.text(_wv, str(h.count), Vector2(right, cy + 5.0), 11, Color(C_MIST, a), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	_wv.draw_line(Vector2(x + 4.0, cy + 15.0), Vector2(right, cy + 15.0), Color(1, 1, 1, 0.12 * a), 1.0)


## normalised form of a string, remembered (rows ask every frame)
func _norm_of(s: String) -> String:
	var n = _norm_cache.get(s)
	if n == null:
		if _norm_cache.size() > 2500:
			_norm_cache.clear()
		n = SongSearch.norm(s)
		_norm_cache[s] = n
	return n


## text with the part that matched the search drawn in the accent colour
func _text_hl(s: String, pos: Vector2, size: int, col: Color, f := UI.REG) -> void:
	if _q_toks.is_empty():
		UI.text(_wv, s, pos, size, col, f)
		return
	var ns := _norm_of(s)
	var at := -1
	var ln := 0
	if ns.length() == s.length():
		for t in _q_toks:
			var i := ns.find(t)
			if i >= 0 and (at < 0 or i < at):
				at = i
				ln = t.length()
	if at < 0:
		UI.text(_wv, s, pos, size, col, f)
		return
	var pre := s.left(at)
	var mid := s.substr(at, ln)
	var x := pos.x
	UI.text(_wv, pre, Vector2(x, pos.y), size, col, f)
	x += UI.tw(pre, size, f)
	UI.text(_wv, mid, Vector2(x, pos.y), size, Color(C_GOLD, col.a), f)
	x += UI.tw(mid, size, f)
	UI.text(_wv, s.substr(at + ln), Vector2(x, pos.y), size, col, f)


func _draw_wheel(W: float, H: float, beat: float) -> void:
	var top := _list_top()
	var bottom := H - 14.0
	var mid := (top + bottom) / 2.0 + 2.0
	var first := maxi(0, int(floor(scroll)) - 8)
	var last := mini(shown.size() - 1, int(ceil(scroll)) + 8)
	var hf := _heads_at(scroll)
	for i in range(first, last + 1):
		var d := float(i) - scroll
		var y := mid + d * ROW_H + clampf(d, -1.0, 1.0) * (SEL_H - ROW_H) / 2.0
		if not _hc.is_empty():  # room for the group headers above this row
			y += (_hc[i] - hf) * HEAD_H
		var k := 1.0 - clampf(absf(d), 0.0, 1.0)  # how much this row is "the" selection
		k = k * k * (3.0 - 2.0 * k)
		var h := lerpf(ROW_H - 6.0, SEL_H, k)
		if y + h / 2.0 < top - 6.0 or y - h / 2.0 > bottom + 6.0:
			continue
		var edge := clampf((bottom - y) / 50.0 + 0.3, 0.0, 1.0)
		var a := pow(clampf(1.0 - absf(d) / 6.8, 0.0, 1.0), 1.1) * edge
		if a <= 0.01:
			continue
		var x := LIST_X + ARC * cos(clampf(d, -6.0, 6.0) * 0.21)  # the wheel: the middle sticks out toward the stage
		_draw_row(shown[i], i, x, y, h, k, a, beat)
		if heads.has(i):
			_draw_head(heads[i], x - 14.0, y - h / 2.0 - HEAD_H / 2.0 - 1.0, a)
	# the position marker at the left edge: drag it to run through the whole list
	if shown.size() > 1:
		var th := bottom - top
		var thumb := maxf(26.0, th * 9.0 / shown.size())
		_bar_rect = Rect2(2.0, top, 16.0, th)
		_row_hits.append([_bar_rect, "bar", 0])
		var hot: bool = _bar_drag or _hover == "bar:0"
		_wv.draw_line(Vector2(10, top), Vector2(10, bottom), Color(1, 1, 1, 0.14 if hot else 0.08), 4.0 if hot else 2.0)
		var ty := top + (th - thumb) * clampf(scroll / float(shown.size() - 1), 0.0, 1.0)
		_wv.draw_line(Vector2(10, ty), Vector2(10, ty + thumb), Color(C_GOLD, 1.0 if hot else 0.8), 4.0 if hot else 2.0)


## square crop of a cover (posters are tall, so the top part, where the faces are)
func _cover_square(tex: Texture2D) -> Rect2:
	var tw0 := float(tex.get_width())
	var th0 := float(tex.get_height())
	var side := minf(tw0, th0)
	return Rect2((tw0 - side) / 2.0, (th0 - side) * 0.2, side, side)


func _thumb(s: Dictionary, r: Rect2, a: float, lc: Color) -> void:
	var cv = _cover(s.dir)
	if cv:
		_wv.draw_texture_rect_region(cv[0], r, _cover_square(cv[0]), Color(1, 1, 1, a))
	else:
		UI.fade_v(_wv, r, Color(lc, 0.45 * a), Color(lc, 0.10 * a))
		UI.text(_wv, str(s.title).left(1).to_upper(), r.get_center() + Vector2(0, r.size.y * 0.18), int(r.size.y * 0.5), Color(C_PAPER, 0.8 * a), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	_wv.draw_rect(r, Color(1, 1, 1, 0.16 * a), false, 1.0)


func _draw_row(s: Dictionary, i: int, x: float, y: float, h: float, k: float, a: float, beat: float) -> void:
	var c = _course_of(s)
	var hover := _hover == "row:%d" % i
	var rw := LIST_W - ARC - 4.0
	var rect := Rect2(x - 14.0, y - h / 2.0, rw + 14.0, h)
	_row_hits.append([rect, "row", i])
	var lc := level_color(c.lv)
	var lamp := _lamp_of(s)
	var pa := a * (1.0 - k)  # the plain row fades out as the card fades in
	if pa > 0.02:
		if hover:
			UI.fade_h(_wv, rect, Color(1, 1, 1, 0.09 * a), Color(1, 1, 1, 0.0))
		var th := h - 14.0
		_thumb(s, Rect2(x, y - th / 2.0, th, th), pa, lc)
		if lamp > 0:
			_wv.draw_rect(Rect2(x - 8.0, y - th / 2.0, 3.0, th), Color(LAMP_COL[lamp], pa))
		var tx := x + th + 14.0
		var tw := rw - th - 14.0 - 74.0
		_text_hl(UI.fit(s.title, tw, 17), Vector2(tx, y - 2.0), 17, Color(C_PAPER, (1.0 if hover else 0.88) * pa))
		_text_hl(UI.fit(s.get("sub", ""), tw, 12), Vector2(tx, y + 16.0), 12, Color(C_MIST, 0.9 * pa))
		UI.text(_wv, str(int(c.lv)), Vector2(x + rw - 4.0, y + 4.0), 24, Color(lc, pa), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		if c.has("rt"):
			UI.text(_wv, "◆ %.1f" % c.rt[0], Vector2(x + rw - 4.0, y + 20.0), 10, Color(C_MIST, 0.85 * pa), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		if practice.has(s.dir):
			_wv.draw_circle(Vector2(x + rw - 4.0, y - h / 2.0 + 8.0), 2.5, Color(C_GOLD, pa), true, -1, true)
	if k > 0.02:
		_draw_card(s, c, rect, y, k * a, beat, lc, lamp)


## the selected song: a glass card over the backdrop with its cover along it, and the facts
func _draw_card(s: Dictionary, c: Dictionary, rect: Rect2, y: float, ka: float, beat: float, lc: Color, lamp: int) -> void:
	UI.shadow(_wv, rect, 14.0, 0.7 * ka)
	var dark := C_BG.darkened(0.25)
	var pts := UI.plate(_wv, rect, Color(dark, 0.80 * ka), Color(1, 1, 1, 0.18 * ka), 12.0, Color(dark, 0.50 * ka))
	var cv = _cover(s.dir)
	if cv:  # the cover along the card, faint behind the text and strong at the right
		var vh: float = rect.size.y / rect.size.x * cv[0].get_width() / float(cv[0].get_height())
		var v0 := clampf(0.32 - vh / 2.0, 0.0, maxf(0.0, 1.0 - vh))
		var uvs := PackedVector2Array()
		var cols := PackedColorArray()
		for p in pts:
			var u := (p.x - rect.position.x) / rect.size.x
			uvs.append(Vector2(u, v0 + (p.y - rect.position.y) / rect.size.y * vh))
			cols.append(Color(1, 1, 1, lerpf(0.0, 0.8, smoothstep(0.35, 1.0, u)) * 0.7 * ka))
		_wv.draw_polygon(pts, cols, uvs, cv[0])
	UI.glow(_wv, Vector2(rect.position.x + 24.0, y), 110.0, Color(_tint, 0.30 * ka))
	_wv.draw_rect(Rect2(rect.position.x, rect.position.y + 4.0, 3.0 + beat * 2.0, rect.size.y - 8.0), Color(_tint.lightened(0.15), ka))
	var th := rect.size.y - 26.0
	_thumb(s, Rect2(rect.position.x + 16.0, y - th / 2.0, th, th), ka, lc)
	var tx := rect.position.x + 16.0 + th + 18.0
	var right := rect.end.x - 22.0
	var tw := right - tx - 64.0
	var title := UI.fit(s.title, tw, 22, UI.BOLD)
	UI.text(_wv, title, Vector2(tx + 1.0, y - 9.0), 22, Color(0, 0, 0, 0.45 * ka), UI.BOLD)
	_text_hl(title, Vector2(tx, y - 10.0), 22, Color(C_PAPER, ka), UI.BOLD)
	_text_hl(UI.fit(s.get("sub", ""), tw, 13), Vector2(tx, y + 9.0), 13, Color(C_PAPER, 0.72 * ka))
	var bpm: String = str(roundi(c.bpm[0])) if c.bpm[0] == c.bpm[1] else "%d–%d" % [roundi(c.bpm[0]), roundi(c.bpm[1])]
	UI.text(_wv, "%d NOTES  ·  %s BPM  ·  %d:%02d" % [c.n, bpm, int(c.len) / 60, int(c.len) % 60], Vector2(tx, y + 30.0), 10, Color(C_MIST, 0.95 * ka), UI.CAPS)
	UI.text(_wv, str(int(c.lv)), Vector2(right, y + 6.0), 40, Color(lc.lightened(0.1), ka), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	if lamp > 0:
		var lw := UI.tw(History.LAMP_NAMES[lamp], 10, UI.CAPS)
		UI.text(_wv, History.LAMP_NAMES[lamp], Vector2(right, y + 28.0), 10, Color(LAMP_COL[lamp], ka), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		_wv.draw_circle(Vector2(right - lw - 8.0, y + 24.5), 3.0, Color(LAMP_COL[lamp], ka), true, -1, true)


# ---------- the stage ----------

## 0..1, eased: how far block `i` of the stage has come in since the song list appeared (they arrive
## one after another). Changing song or course doesn't replay it: that eases and crossfades instead.
func _blk(i: int) -> float:
	var el := Time.get_ticks_msec() / 1000.0 - entered_at - i * 0.045
	return 1.0 - pow(1.0 - clampf(el / 0.32, 0.0, 1.0), 3.0)


static func _ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 3.0)


## Something on the stage that changes with the song (a title, a lamp's name, the cover): remembers the
## value before and how far the change has got, so the old one can fade out as the new one fades in.
func _xf_touch(id: String, value: Variant) -> Dictionary:
	var st: Dictionary = _xf.get(id, {})
	if st.is_empty():
		st = {"cur": value, "prev": value, "t": 1.0}
		_xf[id] = st
	elif st.cur != value:
		st.prev = st.cur
		st.cur = value
		st.t = 0.0
	return st


## text that crossfades (with a small slide) when its string changes
func _xf_text(id: String, value: String, pos: Vector2, size: int, col: Color, f := UI.REG, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var st := _xf_touch(id, value)
	var k := _ease_out(st.t)
	if k >= 1.0:
		UI.text(self, value, pos, size, col, f, align)
		return
	UI.text(self, str(st.prev), pos + Vector2(0, -5.0 * k), size, Color(col, col.a * (1.0 - k)), f, align)
	UI.text(self, value, pos + Vector2(0, 5.0 * (1.0 - k)), size, Color(col, col.a * k), f, align)


## a song's cover art (or its placeholder) in `card`; info = [dir, first letter, level colour]
func _cover_art(info: Array, card: Rect2, a: float) -> void:
	var cv = _cover_tex.get(info[0])
	if cv:
		_cover_used[info[0]] = Time.get_ticks_msec()  # drawn while it fades out: keep it loaded
		draw_texture_rect_region(cv[0], card, _cover_square(cv[0]), Color(1, 1, 1, a))
	else:
		UI.fade_v(self, card, Color(info[2], 0.6 * a), Color(C_BG, a))
		UI.text(self, info[1], card.get_center() + Vector2(0, 30), 96, Color(C_PAPER, 0.8 * a), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)


const STAGE_PAD := 10.0  ## the playback panel's top edge
const PANEL_H := 42.0  ## and its height
const LADDER_H := 58.0  ## a course ladder cell
const DENSITY_H := 40.0  ## the density bar
const RUNS_H := 36.0  ## the runs strip
const PLAY_H := 44.0  ## the PLAY button
const RADAR_LABELS := ["SPD", "STM", "RHY", "CLR", "RDG", "SPL"]  # FACTOR_NAMES, short


## the preview: bars that bounce on the chart's beat while it plays, the song's title, its time,
## and a pause / resume button (M does the same)
func _draw_preview_panel(s: Dictionary, x0: float, w: float, beat: float) -> void:
	var e := _blk(0)
	var r := Rect2(x0 + (1.0 - e) * 12.0, STAGE_PAD, w, PANEL_H)
	var live: bool = preview.playing and not preview.stream_paused and not paused and preview_id == int(s.id)
	UI.plate(self, r, Color(C_BG.darkened(0.2), 0.55 * e), Color(1, 1, 1, 0.12 * e), 10.0)
	var shape := [1.0, 0.52, 0.78, 0.4, 0.66]
	for i in shape.size():
		var k: float = 0.22 if not live else 0.22 + 0.78 * beat * shape[i]
		var bh := maxf(3.0, 25.0 * k)
		draw_rect(Rect2(r.position.x + 18.0 + i * 8.0, r.get_center().y - bh / 2.0, 4.5, bh), Color(C_GOLD, (0.95 if live else 0.35) * e))
	var tx := r.position.x + 18.0 + shape.size() * 8.0 + 10.0
	_pan_text(s.title, Vector2(tx, r.position.y + 26.0), 14, Color(C_PAPER, (0.95 if live else 0.62) * e), r.end.x - tx - 150.0)
	var at := _preview_time(s)
	UI.text(self, "%d:%02d" % [int(at) / 60, int(at) % 60], Vector2(r.end.x - 88.0, r.position.y + 26.0), 15,
		Color(C_PAPER, (0.95 if live else 0.55) * e), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	var pr := Rect2(r.end.x - 54.0, r.position.y + 7.0, 36.0, 28.0)
	var hot: bool = _hover == "pause:0"
	_hits.append([pr, "pause", 0])
	UI.plate(self, pr, Color(C_GOLD, (0.24 if hot else 0.1) * e), Color(C_GOLD, (0.9 if hot else 0.3) * e), 6.0)
	if paused:
		UI.icon(self, "play", pr.get_center(), 13.0, Color(C_PAPER, e))
	else:
		for i in 2:
			draw_rect(Rect2(pr.get_center() + Vector2(-5.0 + i * 6.0, -5.0), Vector2(3.4, 10.0)), Color(C_PAPER, e))


## where the preview is in the song: the position it holds while it plays or is paused, its own
## preview point while it isn't
func _preview_time(s: Dictionary) -> float:
	if preview_id == int(s.id) and preview.stream != null:
		return clampf(preview.get_playback_position(), 0.0, maxf(0.0, preview.stream.get_length() - 2.0))
	var pv = s.get("pv")
	return maxf(0.0, float(pv) if pv != null else 0.0)


func _draw_stage(s: Dictionary, W: float, H: float, beat: float) -> void:
	var c = _course_of(s)
	_ease_stage(0.0, s)  # makes sure _d is there
	var x0 := STAGE_X
	var w := W - x0 - 44.0
	var lc := level_color(c.lv)
	var lcd := level_color(_d.lv)  # the level's colour as it is easing
	var cv = _cover(s.dir)
	var key := "%s|%s" % [s.dir, course]
	var hs: Dictionary = _hist.get(key, {})
	# the blocks fill the column down to the list's bottom margin, with even gaps: the play row
	# is anchored there and the song's blocks spread above it
	var play_y := H - 14.0 - PLAY_H
	var b_gap := maxf(8.0, (play_y - (STAGE_PAD + PANEL_H) - (COVER + LADDER_H + DENSITY_H + RUNS_H)) / 5.0)
	var cover_y := STAGE_PAD + PANEL_H + b_gap
	var ly := cover_y + COVER + b_gap
	var by := ly + LADDER_H + b_gap
	var hr_y := by + DENSITY_H + b_gap
	# the preview, in its panel above the song
	_draw_preview_panel(s, x0, w, beat)
	# cover: the next song's art fades in over the one before
	var e := _blk(1)
	var card := Rect2(x0 + (1.0 - e) * 20.0, cover_y, COVER, COVER)
	UI.glow(self, card.get_center(), 280.0, Color(_tint, 0.26 * e))
	UI.shadow(self, card, 16.0, 0.7 * e)
	var info := [s.dir, str(s.title).left(1).to_upper(), lc]
	var cst := _xf_touch("cover", info)
	var ck := _ease_out(cst.t)
	if ck < 1.0:
		_cover_art(cst.prev, card, e)
		_cover_art(info, card, e * ck)
	else:
		_cover_art(info, card, e)
	draw_rect(card, Color(1, 1, 1, 0.2 * e), false, 1.0)
	UI.brackets(self, card, Color(_tint.lightened(0.2), 0.85 * e), 14.0, 8.0, 2.0)
	# title block: the old title fades out as the new one comes in
	e = _blk(2)
	var tx := x0 + COVER + 30.0
	var tw := x0 + w - tx
	var cat_text := UI.fit(str(s.get("cat", "")).to_upper(), tw - 120.0, 10, UI.CAPS)
	_xf_text("cat", cat_text, Vector2(tx, cover_y + 20.0), 10, Color(C_MIST, e), UI.CAPS)
	var prac: float = _d.prac
	if prac > 0.02:
		var gx := tx + UI.tw(cat_text, 10, UI.CAPS) + 12.0
		var tag := Rect2(gx, cover_y + 8.0, 86, 17)
		UI.plate(self, tag, Color(C_GOLD, 0.12 * e * prac), Color(C_GOLD, 0.8 * e * prac), 5.0)
		UI.text(self, "IN PRACTICE", Vector2(gx + 43, cover_y + 20.0), 9, Color(C_GOLD, e * prac), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	var tt := _xf_touch("title", str(s.title))
	var tk := _ease_out(tt.t)
	if tk < 1.0:
		UI.text(self, UI.fit(str(tt.prev), tw, 30, UI.BOLD), Vector2(tx, cover_y + 56.0 - 6.0 * tk), 30, Color(C_PAPER, e * (1.0 - tk)), UI.BOLD)
	_marquee(s.title, Vector2(tx, cover_y + 56.0 + 6.0 * (1.0 - tk)), 30, Color(C_PAPER, e * tk), tw, UI.BOLD)
	var st2 := _xf_touch("sub", str(s.get("sub", "")))
	var sk2 := _ease_out(st2.t)
	if sk2 < 1.0:
		UI.text(self, UI.fit(str(st2.prev), tw, 15), Vector2(tx, cover_y + 82.0 - 4.0 * sk2), 15, Color(C_MIST, e * (1.0 - sk2)))
	_marquee(s.get("sub", ""), Vector2(tx, cover_y + 82.0 + 4.0 * (1.0 - sk2)), 15, Color(C_MIST, e * sk2), tw, UI.REG)
	# the rating on one line — level and course, then ours
	e = _blk(3)
	var ry := cover_y + 120.0
	var lv_text := str(roundi(_d.lv))
	UI.text(self, "★", Vector2(tx, ry), 14, Color(lcd, e))
	UI.text(self, lv_text, Vector2(tx + 18.0, ry + 2.0), 26, Color(C_PAPER, e), UI.NUM)
	var xr := tx + 18.0 + UI.tw(lv_text, 26, UI.NUM) + 8.0
	UI.text(self, course.to_upper(), Vector2(xr, ry), 11, Color(C_MIST, e), UI.CAPS)
	if c.has("rt"):
		xr += UI.tw(course.to_upper(), 11, UI.CAPS) + 20.0
		draw_line(Vector2(xr - 10.0, ry - 21.0), Vector2(xr - 10.0, ry + 3.0), Color(1, 1, 1, 0.12 * e), 1.0)
		UI.text(self, "◆", Vector2(xr, ry - 1.0), 14, Color(_tint.lightened(0.25), e))
		UI.text(self, "%.1f" % _d.rt0, Vector2(xr + 18.0, ry + 2.0), 26, Color(C_PAPER, e), UI.NUM)
	# length · BPM · notes, on the line under it
	var bpm_text: String = str(roundi(_d.b0)) if roundi(_d.b0) == roundi(_d.b1) else "%d–%d" % [roundi(_d.b0), roundi(_d.b1)]
	var len_s := roundi(_d.len)
	UI.text(self, "%d:%02d  ·  %s BPM  ·  %d NOTES" % [len_s / 60, len_s % 60, bpm_text, roundi(_d.n)], Vector2(tx, cover_y + 148.0), 12, Color(C_MIST, e), UI.CAPS)
	# the difficulty radar: always drawn, in the block's right column under those two lines. Its
	# values are the eased ones the rating shows, so it turns as the course changes, and it grows
	# in with the block.
	var radar_c := Vector2(x0 + w - 103.0, cover_y + 200.0)
	UI.radar(self, radar_c, 38.0 * e, [_d.rt1, _d.rt2, _d.rt3, _d.rt4, _d.rt5, _d.rt6], RADAR_LABELS, _tint.lightened(0.1), C_PAPER, C_MIST, e)
	# the difficulty ladder: every course of the song side by side, lighter than it was. Its numbers
	# glide with the song; the lit cell slides between courses.
	e = _blk(4)
	var gap := 8.0
	var cw := (w - gap * (COURSES.size() - 1)) / COURSES.size()
	for j in COURSES.size():
		var name: String = COURSES[j]
		var cc = s.courses.get(name)
		var dl: Dictionary = _dl.get(name, {"lv": 1.0, "rt": 0.0, "avail": 0.0, "sky": PackedFloat32Array()})
		var av: float = dl.avail  # 0..1: how much this song has this course
		var rect := Rect2(x0 + j * (cw + gap), ly + (1.0 - e) * 8.0, cw, LADDER_H)
		var kon: float = _ladder_on.get(name, 0.0)  # 0..1: how lit this course's cell is
		var hov: bool = cc != null and _hover == "chip:" + name
		var ccol: Color = C_MIST.lerp(level_color(dl.lv), av)
		if cc:
			_hits.append([rect, "chip", name])
		UI.plate(self, rect, Color(ccol, lerpf(0.03 if not hov else 0.09, 0.17, kon) * av * e), Color(ccol, lerpf(0.1 if hov else 0.06, 0.7, kon) * e), 7.0)
		if kon > 0.02:
			draw_rect(Rect2(rect.position.x, rect.position.y, (rect.size.x - 6.0) * kon, 2.0), Color(ccol.lightened(0.2), kon * e))
		UI.text(self, name.to_upper(), Vector2(rect.position.x + 12, rect.position.y + 18), 10, Color(C_MIST.lerp(C_PAPER, kon), lerpf(0.45, 1.0, av) * e), UI.CAPS)
		if av < 0.98:
			UI.text(self, "—", Vector2(rect.position.x + 12, rect.position.y + 46), 22, Color(C_MIST, 0.3 * (1.0 - av) * e), UI.NUM)
		if av < 0.02:
			continue
		var ia := av * e
		UI.text(self, "★", Vector2(rect.position.x + 12, rect.position.y + 45), 10, Color(ccol, lerpf(0.8, 1.0, kon) * ia))
		UI.text(self, str(roundi(dl.lv)), Vector2(rect.position.x + 26, rect.position.y + 48), 22, Color(C_PAPER, lerpf(0.75, 1.0, kon) * ia), UI.NUM)
		if dl.rt > 0.05:
			UI.text(self, "◆ %.1f" % dl.rt, Vector2(rect.end.x - 10, rect.position.y + 20), 9, Color(C_MIST, 0.9 * ia), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	# the song's density over time (coloured by notes a second, morphing with the course), with the
	# preview's playhead; a click on it starts the preview from there
	e = _blk(5)
	var bh := DENSITY_H
	var prog := -1.0
	if preview_id == int(s.id) and preview.stream != null and c.len > 0:
		prog = clampf(preview.get_playback_position() / float(c.len), 0.0, 1.0)
	draw_rect(Rect2(x0, by, w, bh), Color(0, 0, 0, 0.35 * e))
	var nsky := _d_sky.size()
	if nsky > 1:
		var cells := int(w / 3.0)
		var cwid := w / cells
		for b in cells:
			var u := (float(b) + 0.5) / cells * (nsky - 1)
			var i0 := int(u)
			var i1 := mini(i0 + 1, nsky - 1)
			var nps := lerpf(_d_sky[i0], _d_sky[i1], u - i0)
			var played := prog >= 0.0 and (float(b) + 0.5) / cells <= prog
			var al := (0.95 if played else 0.4 if prog >= 0.0 else 0.88) * e
			draw_rect(Rect2(x0 + b * cwid, by, cwid + 0.6, bh), Color(density_color(nps), al))
	draw_rect(Rect2(x0, by, w, 2.0), Color(1, 1, 1, 0.14 * e))
	draw_rect(Rect2(x0, by, w, bh), Color(1, 1, 1, 0.16 * e), false, 1.0)
	if prog >= 0.0:
		var px := x0 + prog * w
		draw_line(Vector2(px, by - 5), Vector2(px, by + bh + 5), Color(C_PAPER, 0.95), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(px - 4, by - 9), Vector2(px + 4, by - 9), Vector2(px, by - 3)]), Color(C_PAPER, 0.95))
	_hits.append([Rect2(x0, by, w, bh), "seek", 0])
	if _hover == "seek:0":  # where a click would land
		var hx: float = clampf(get_local_mouse_position().x, x0, x0 + w)
		draw_line(Vector2(hx, by), Vector2(hx, by + bh), Color(C_PAPER, 0.55), 1.0)
		var hs_t := int((hx - x0) / w * float(c.len))
		UI.text(self, "%d:%02d" % [hs_t / 60, hs_t % 60], Vector2(hx, by - 4.0), 11, C_PAPER, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	# your runs on this chart, on one line; a click (or H) opens Progress
	e = _blk(6)
	var hr := Rect2(x0, hr_y + (1.0 - e) * 8.0, w, RUNS_H)
	var hov_h := _hover == "history:0"
	_hits.append([hr, "history", 0])
	UI.plate(self, hr, Color(1, 1, 1, (0.06 if hov_h else 0.03) * e), Color(1, 1, 1, (0.18 if hov_h else 0.08) * e), 8.0)
	draw_rect(Rect2(hr.position.x, hr.position.y + 4.0, 3.0, hr.size.y - 8.0), Color(_lamp_col.r, _lamp_col.g, _lamp_col.b, _lamp_col.a * e))
	var best := UI.grouped(roundi(_d.best)) if _d.best >= 0.5 else "–"
	var good := "%.1f%%" % _d.acc if _d.acc >= 0.05 else "–"
	var runs_line := "Not played yet  ·  play it once" if hs.is_empty() else "Best %s  ·  GOOD %s  ·  %d run%s  ·  last %s" % [best, good, hs.runs, "" if hs.runs == 1 else "s", UI.stamp(hs.last)]
	_xf_text("runs", runs_line, Vector2(hr.position.x + 20.0, hr.position.y + 23.0), 13, Color(C_PAPER, 0.92 * e))
	# at its right: the last runs' GOOD % as a small sparkline, then the H chip and a chevron
	var chip_w := maxf(22.0, UI.tw("H", 11, UI.CAPS) + 14.0)
	var chip_x := hr.end.x - 34.0 - chip_w
	var recent: Array = hs.get("recent", [])
	if not hs.is_empty() and not recent.is_empty():
		var vals: Array = recent.slice(maxi(0, recent.size() - 10))
		var sw := minf(120.0, chip_x - 28.0 - (hr.position.x + 20.0))
		if sw >= 40.0:
			UI.spark(self, Rect2(chip_x - 14.0 - sw, hr.position.y + 9.0, sw, 18.0), vals, Color(_tint.lightened(0.15), 0.9 * e), 40.0, 100.0)
	UI.keycap(self, "H", "", chip_x, hr.position.y + 23.0, Color(C_PAPER, (0.95 if hov_h else 0.75) * e), Color(0, 0, 0, 0))
	UI.text(self, "›", Vector2(hr.end.x - 14.0, hr.position.y + 25.0), 18, Color(C_PAPER, (0.95 if hov_h else 0.55) * e), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	# play, and the practice speed on the same line
	e = _blk(7)
	var py := play_y + (1.0 - e) * 8.0
	var hover := _hover.begins_with("play")
	var btn := Rect2(x0, py, 250.0, PLAY_H)
	_hits.append([btn, "play", 0])
	UI.glow(self, btn.get_center(), 190.0, Color(C_DON, 0.16 * beat * e))
	UI.plate(self, btn, Color(C_DON.lightened(0.14 if hover else 0.0), e), Color(1, 1, 1, (0.28 + beat * 0.5) * e), 12.0, Color(C_DON.darkened(0.3), e))
	UI.icon(self, "play", btn.position + Vector2(26, 22), 15.0, Color(1, 1, 1, e))
	UI.text(self, "PLAY", Vector2(btn.position.x + 44, btn.position.y + 28), 17, Color(1, 1, 1, e), UI.CAPS)
	var kx2 := UI.keycap(self, "F", "", btn.end.x - 80, btn.position.y + 29, Color(1, 1, 1, e), Color(1, 1, 1, 0))
	UI.keycap(self, "J", "", kx2 - 12, btn.position.y + 29, Color(1, 1, 1, e), Color(1, 1, 1, 0))
	# practice speed: − value +, and a click on the value puts it back to normal
	var fresh := clampf(1.0 - (Time.get_ticks_msec() / 1000.0 - speed_at) / 1.2, 0.0, 1.0)
	var off := not is_equal_approx(speed, 1.0)
	var plus := Rect2(x0 + w - 30.0, py + 8.0, 30.0, 26.0)
	var minus := Rect2(plus.position.x - 38.0, py + 8.0, 30.0, 26.0)
	var vr := Rect2(minus.position.x - 84.0, py + 8.0, 76.0, 26.0)
	for spec in [[-1, minus.position.x, "minus"], [1, plus.position.x, "plus"]]:
		var sr := Rect2(spec[1], py + 8.0, 30.0, 26.0)
		var shot: bool = _hover == "speed:%d" % spec[0]
		UI.plate(self, sr, Color(C_GOLD, 0.25 * e) if shot else Color(1, 1, 1, 0.06 * e), Color(C_GOLD, 0.8 * e) if shot else Color(1, 1, 1, 0.18 * e), 5.0)
		UI.icon(self, spec[2], sr.get_center(), 11.0, Color(C_PAPER, e))
		_hits.append([sr, "speed", spec[0]])
	_hits.append([vr, "speed", 0])
	UI.text(self, "%s×" % ("%.2f" % speed).trim_suffix("0"), vr.get_center() + Vector2(0, 8), 20, Color(C_GOLD if off or fresh > 0.0 else C_PAPER, e), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)


## [texture, blur] for a song's cover; null while it loads (on a worker, so scrolling past a
## new cover never stalls a frame) and for a song without one
func _cover(dir: String) -> Variant:
	if not covers.has(dir):
		return null
	if _cover_tex.has(dir):
		_cover_used[dir] = Time.get_ticks_msec()
		return _cover_tex[dir]
	var path: String = covers[dir]
	var mtime := FileAccess.get_modified_time(path)
	if _cover_bad.get(dir, -1) == mtime or _ctasks.has(dir):
		return null  # failed to load before and the file hasn't changed / already loading
	if _ctasks.size() >= COVER_INFLIGHT:
		return null  # the cap: a cover still on screen asks again next frame
	_ctasks[dir] = WorkerThreadPool.add_task(func():
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			if maxi(img.get_width(), img.get_height()) > COVER_MAX:  # the card shows it at ~200-600 px
				var k := float(COVER_MAX) / maxi(img.get_width(), img.get_height())
				img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
		_cover_loaded.call_deferred(dir, path, mtime, img))
	return null


func _cover_loaded(dir: String, path: String, mtime: int, img: Image) -> void:
	WorkerThreadPool.wait_for_task_completion(_ctasks[dir])  # done already; this releases it
	_ctasks.erase(dir)
	if covers.get(dir) != path or FileAccess.get_modified_time(path) != mtime:
		return  # replaced while loading: the next draw asks again
	if img == null or img.is_empty():  # unreadable (e.g. a CMYK jpeg): skip it until the file changes
		_cover_bad[dir] = mtime
		return
	var tiny := img.duplicate()
	tiny.resize(8, 8, Image.INTERPOLATE_BILINEAR)
	var tint := _tint_of(tiny)
	tiny.resize(48, 48, Image.INTERPOLATE_CUBIC)  # drawn huge with linear filtering = a smooth blur
	_cover_tex[dir] = [ImageTexture.create_from_image(img), ImageTexture.create_from_image(tiny), tint, _palette_of(img, tint)]
	_cover_mtime[dir] = mtime
	_cover_used[dir] = Time.get_ticks_msec()
	_trim_covers()


## Drop the least recently drawn covers past COVER_KEEP. A dropped cover still on screen
## (one drawn this frame or the last quarter second: the wheel draws it every frame) is never
## dropped, so the cap only bounds what scrolled away. Called from _cover_loaded and, so that
## the list keeps being trimmed while no cover finishes loading, from _process.
func _trim_covers() -> void:
	if _cover_tex.size() <= COVER_KEEP:
		return
	var dirs := _cover_tex.keys()
	dirs.sort_custom(func(a, b): return _cover_used.get(a, 0) < _cover_used.get(b, 0))
	var now := Time.get_ticks_msec()
	for d in dirs.slice(0, dirs.size() - COVER_KEEP):
		if now - int(_cover_used.get(d, 0)) < 250:
			break  # sorted oldest first: everything after this is on screen too
		_cover_tex.erase(d)
		_cover_mtime.erase(d)
		_cover_used.erase(d)


## The colours a cover is made of, for the page swipe's dots: [[colour, share], ...], biggest share first,
## up to 6 hues, each made bright and saturated enough to glow. Greys count for nothing, so a colourless
## cover gives just its tint.
static func _palette_of(img: Image, tint: Color) -> Array:
	var small := img.duplicate()
	small.resize(24, 24, Image.INTERPOLATE_BILINEAR)
	var w := PackedFloat32Array()
	var hue := PackedFloat32Array()
	w.resize(12)
	hue.resize(12)
	for y in 24:
		for x in 24:
			var px: Color = small.get_pixel(x, y)
			if px.s < 0.3 or px.v < 0.3:
				continue
			var k := mini(int(px.h * 12.0), 11)
			var wgt: float = px.s * px.v
			w[k] += wgt
			hue[k] += px.h * wgt
	var total := 0.0
	for k in 12:
		total += w[k]
	var out: Array = []
	if total > 0.0:
		for k in 12:
			if w[k] >= total * 0.04:
				out.append([Color.from_hsv(hue[k] / w[k], 0.62, 0.95), w[k] / total])
		out.sort_custom(func(a, c): return a[1] > c[1])
		out = out.slice(0, 6)
	if out.is_empty():
		out.append([tint, 1.0])
	return out


## The colour of a cover (given as an 8x8 copy): its vivid parts count most, then it is made bright
## enough to glow on a dark screen.
static func _tint_of(tiny: Image) -> Color:
	var r := 0.0
	var g := 0.0
	var b := 0.0
	var total := 0.0
	for y in tiny.get_height():
		for x in tiny.get_width():
			var px := tiny.get_pixel(x, y)
			var wgt := 0.08 + px.s * px.v * px.v
			r += px.r * wgt
			g += px.g * wgt
			b += px.b * wgt
			total += wgt
	var avg := Color(r / total, g / total, b / total)
	return Color.from_hsv(avg.h, clampf(avg.s * 1.25, 0.30, 0.85), clampf(avg.v * 1.1, 0.62, 1.0))
