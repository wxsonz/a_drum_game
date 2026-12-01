class_name Browser
extends Control
## Song browser, in the street-print look (mockup E; the kit is the last section of ui.gd). The songs run down the dark
## wall at the left; the selected one is a paper poster turned a little on the wall at the right, with its cover, its
## level on a slab, its title, courses and facts, and on a dark band along its foot the density, PLAY, the radar and
## your runs. The list glides to the selection; resting on a song plays its preview. All keyboard:
##   D/K or ↑↓ move (hold to scroll), PgUp/PgDn jump, F/J or Enter play, ←→ course,
##   / search, M pause / resume the preview, 1-9 0 toggle star filters, C category,
##   P in practice only, Tab sort, Backspace clear filters, H progress, G diagnose, S skins,
##   E the chart maker, F1 all keys, F2 calibrate, F4 settings, Ctrl+↑↓ practice speed.
## Everything also has a button: the filters are menus, the row of icons under the list is the other screens, the
## paper slip pasted beside it is the chart maker; a hover shows what a button does and its key.
## The density bar seeks the preview.
## Covers: covers/<song folder>/cover.jpg|.png (see covers/README.md); songs without one get a plain plate.
## Mouse: wheel / touchpad scrolls the songs, click a row to select it (again to play), click a course to switch,
## click Play, click your runs for Progress, right-click a row for its own menu (see SONG_MENU).
##
## Drawing is retained: the screen is a few layers (the wall, the chrome, the list, the dock, the poster's face and its
## live part, the overlay of menus, tips and the key panel), and a layer's _draw runs only when its own state changed
## (see _layer_keys), not every frame. The poster's slow drift is the node's transform: no drawing at all.

signal speed_changed(v: float)
signal play(song: Dictionary, course: String, stream: AudioStream)
signal practice_page(song: Dictionary, course: String)  ## PRACTICE: the practice page, on this chart
signal calibrate
signal settings
signal skins
signal progress(song: Dictionary, course: String)
signal diagnose(song: Dictionary, course: String)
## The chart maker was asked for: a song (from its right-click menu) or null (the slip, or E).
## The maker itself is not written yet; main.gd only says so.
signal open_maker(song)

const COURSES := ["Easy", "Normal", "Hard", "Oni", "Ura"]
## A .tkc chart's kind (CHART_FORMAT.md section 2), at the colour its level band takes:
## Easy is the blue of a level 1..2 chart, Ura the pink of the highest ones.
const KIND_COLOUR := {"easy": Color("#4aa3ff"), "normal": Color("#3ed1a0"), "hard": Color("#ffcf3d"),
	"oni": Color("#ff3a4f"), "ura": Color("#ff4fd8")}
const KIND_GREY := Color("#8d8fa8")  ## a chart whose header could not be read: no kind to colour it
const TKC_H := 22.0  ## the row of a song's own charts, under its course columns
const SORTS := ["stars", "rating", "peak speed", "BPM", "notes", "title"]
const FACTOR_NAMES := ["Speed", "Stamina", "Rhythm", "Colour", "Reading", "Special"]  # Rating.FACTORS, as shown
const RADAR_LABELS := ["SPD", "STM", "RHY", "CLR", "RDG", "SPL"]  # FACTOR_NAMES, short

# The design is 1280 x 720; a window of another shape (the project stretches with "expand") gets the same design
# centred across and the list column, dock and nav stretched down: positions below are design px.
const DESIGN_W := 1280.0
const ROW_H := 38.0  ## a row of the wheel
const SEL_H := 72.0  ## the room the selected row takes
const HEAD_H := 36.0  ## a search group's header, in the wheel
const CHIPS_H := 34.0  ## the strip of group chips above the wheel
const LIST_TOP := 160.0  ## where the wheel starts (the group chips, when searching, sit above it)
const LIST_X := 62.0  ## a row's left edge
const LIST_R := 424.0  ## and its right edge
const SEL_SHIFT := 16.0  ## how far the selected row is pushed right
const SEL_AT := 0.375  ## where the selected row sits in the list, from its top to its bottom
const WV_X := 8.0  ## the list layer's clip, from here
const WV_W := 444.0  ## this wide
const BRAND_Y := 36.0
const SEARCH_BOX := Rect2(50.0, 52.0, 360.0, 32.0)
const FILTER_Y := 100.0
const COUNT_Y := 150.0
const DOCK_X := 34.0  ## the playback panel
const DOCK_W := 392.0
const DOCK_H := 32.0
const DOCK_GAP := 80.0  ## from the window's foot to the panel's top
const NAV_FOOT := 18.0  ## from the window's foot to the nav's baseline
const POSTER_SIZE := Vector2(730.0, 664.0)
const POSTER_CX := 862.0  ## the poster's centre: x, and y from the window's middle
const POSTER_DY := 6.0
const POSTER_TURN := -0.0349066  ## -2 degrees
const STAMP_POS := Vector2(691.0, 56.0)
const STAMP_TURN := -0.0959931  ## -5.5 degrees
const DRIFT_TURN := 0.0055  ## the poster wanders this far (0.3 degrees) round its turn and ...
const DRIFT_PX := 1.6  ## ... this many px, over cycles of a minute and more: seen only by someone who stares
const COVER_W := 290.0  ## the cover in the poster's corner
const COVER_H := 270.0
const SLAB_X0 := 420.0  ## the level's slab
const SLAB_X1 := 660.0
const BAND_H := 118.0
const MX := 34.0  ## the paper's side margin
const COURSE_P := 80.0  ## a course's column
const FACT_P := 74.0
const STATS_H := 60.0
const DENS_W := 200.0  ## (PRACTICE sits after it)
const DENS_H := 32.0
const STEP_DOWN := [52, 50, 48, 46]  ## the title's sizes, from the largest, until it sits in two lines

const PREVIEW_DELAY := 0.15  ## s resting on a song before its preview starts
const PREVIEW_LEN := 22.0
const CACHE := 4  ## decoded songs kept (the one you then play starts at once)

var songs: Array = []
var shown: Array = []
var heads := {}  ## while searching: index of a group's first song in `shown` -> {kind, value, count, more} (see SongSearch)
var _hc := PackedInt32Array()  ## per song in `shown`: how many group headers are at or above it
var _q_toks := PackedStringArray()  ## the search words, normalised, for highlighting
var _norm_cache := {}
var sel := 0
var scroll := 0.0  ## eases toward sel
var course := "Oni"
var slot := ""  ## the .tkc chart the poster shows on the selected song (its key); "" = the course column
var _tkc_v := 0  ## goes up when the songs' own charts arrive (see set_tkc): the layers draw again
var stars := {}  ## level -> true; empty = all
var cat := ""
var cats: Array = []
var practice_only := false
var sort := 0
var practice := {}  ## song dir -> true (folders in taiko_coach/charts)
var changed_at := 0.0  ## s, when the selected song last changed (preview delay, the lines' panning)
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
var autoplay := false  ## AUTO by PLAY: the next play from the list is an autoplay run (this session only)
var _speed_edit: LineEdit  ## typing a speed (a click on the value)
var _speed_rect := Rect2()  ## the value, in the poster's px, from the last draw
var speed_at := -10.0  ## s, when speed last changed (the value flashes)
var cache := {}  ## song id -> AudioStream
var cache_order: Array = []
var loading := {}  ## song id -> true while decoding
var _tasks := {}  ## song id -> WorkerThreadPool task decoding it
var grids := {}  ## "id:course" -> beat grid for the pulse: {offset, starts (chart s), bpms}
var _gtasks := {}  ## "id:course" -> worker task building its grid
const EMPTY_GRID := {"offset": 0.0, "starts": [], "bpms": []}
var covers := {}  ## song dir -> image path (covers/)
var _cover_tex := {}  ## song dir -> [texture, tiny copy, tint, palette]
var _ctasks := {}  ## song dir -> worker task loading its cover
var _cover_bad := {}  ## song dir -> modified time of a cover that wouldn't load
var _cover_mtime := {}  ## song dir -> modified time of the loaded cover
var _cover_used := {}  ## song dir -> when its cover was last asked for (ms), to drop the oldest
var _cover_v := 0  ## goes up whenever a cover arrives or goes: the layers that show covers draw again
var pending_focus := ""  ## song to show when the browser comes back (clicked notice mid-song)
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

# the layers, back to front (the browser's own _draw is the overlay, in front of them all)
var _bv: Control  ## the wall
var _ch: Control  ## the brand, search box, filters, group chips and the nav
var _wv: Control  ## the song list: clipped at both ends, so rows slide under a clean edge
var _dk: Control  ## the playback panel
var _poster: Node2D  ## the paper: turned, and drifting, as one node
var _pf: Node2D  ## its face: everything that holds still
var _pd: Node2D  ## its live part: the title block (lines pan), the density and its playhead

var ink := Palette.PRINT_INK  ## the wall, text on paper
var paper := Palette.PRINT_PAPER  ## text on the wall
var grey := Palette.PRINT_GREY  ## secondary text on the wall
var plate := Palette.PRINT_PLATE  ## a panel on the wall
var stock := Palette.PRINT_STOCK  ## the poster's paper

var _vp := Vector2.ZERO  ## the window, in design px
var _ox := 0.0  ## where the design starts across (a wider window than 16:9)
var _dh := 720.0  ## the design's height (a taller window than 16:9)
var _acc := 0.0  ## time since the last drawn frame
var _relayout := false  ## the window changed size
var _want_at := 0.0  ## s, when the list's covers were last asked for
var _rtick := 0  ## drawn frames so far
var _busy_until := 0.0  ## s: something eases or fades until then, so the poster draws every frame
var _shown_v := 0  ## goes up whenever `shown` is rebuilt
var _keys := {}  ## layer -> the state its _draw last drew (see _layer_keys)
var _row_hits: Array = []  ## [Rect2, kind, value] of the list layer, in design px
var _hits_ch: Array = []  ## of the chrome, in design px
var _hits_dk: Array = []  ## of the dock, in design px
var _hits_pf: Array = []  ## of the poster's face, in the poster's own px (turned with it)
var _hits_pd: Array = []  ## and of its live part
var _hits_ov: Array = []  ## of the open menu, in design px
var _menu := {}  ## the open menu: {id, rect, items [[label, value, on?]], multi}; {} when none
var _menu_i := 0  ## its keyboard row
var _menu_t := 0.0  ## 0..1, opening
var _help := false  ## the panel of all keys
var _bar_drag := false  ## dragging the list's scroll marker
var _bar_rect := Rect2()
var _hover_since := 0.0  ## s, when the mouse came to what it's on (tooltips wait a moment)
var _mouse := Vector2.ZERO  ## where the mouse last was, in browser px (asking the window for it every frame costs 0.3 ms)
var _tint := Color("#7c6cff")  ## the selected cover's colour (eased), for the radar and the bars
var _hist := {}  ## "dir|course" -> History.chart_stats() entry, for lamps and the runs card
var _hist_v := -1  ## History.version _hist was built for
var _hist_layout := ""  ## and the key layout
var _last_id := -1  ## the song that was selected last time (see _selected_changed)
var _d := {}  ## what the poster SHOWS of the selected chart's numbers: they ease toward the real ones, so changing course morphs
var _xf := {}  ## id -> {cur, prev, t}: something that changed, fading from its old value to the new (see _xf_touch)
var _dl := {}  ## course -> {lv, rt, avail, sky}: what each course's column shows, eased
var entered_at := 0.0  ## s, when the song list last appeared: the entrance starts then
var _d_sky := PackedFloat32Array()  ## the density, eased the same way
var _ladder_on := {}  ## course -> 0..1, the highlight sliding between courses
var _hover := ""  ## "kind:value" under the mouse
var _wheel := 0.0  ## touchpad scroll not yet turned into a step
var _poster_xf := Transform2D.IDENTITY  ## the poster as last placed: mouse -> its own px
var _pan_specs := {}  ## layer -> [[total width, shown width], ...] of the lines that pan in it, as last drawn
var _title_geo := {}  ## title -> how the poster sets it (see _title_geometry)


func _ready() -> void:
	font = ThemeDB.fallback_font
	entered_at = Time.get_ticks_msec() / 1000.0
	visibility_changed.connect(func():
		if visible:
			entered_at = Time.get_ticks_msec() / 1000.0
			_bump(1.0))
	# the parent isn't a Control, so anchors don't size this: match the window by hand (with
	# no size it drew fine but caught no mouse input)
	size = get_viewport_rect().size
	get_viewport().size_changed.connect(func():
		size = get_viewport_rect().size
		_relayout = true)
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
	for i in 4:  # behind this node's own drawing, so menus and tooltips stay on top
		var layer := Control.new()
		layer.show_behind_parent = true
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(layer)
		match i:
			0:
				_bv = layer
				_bv.draw.connect(_draw_bg_layer)
			1:
				_ch = layer
				_ch.draw.connect(_draw_chrome)
			2:
				_wv = layer
				_wv.clip_contents = true
				_wv.draw.connect(_draw_list_layer)
			3:
				_dk = layer
				_dk.draw.connect(_draw_dock)
	_poster = Node2D.new()
	_poster.show_behind_parent = true
	add_child(_poster)
	_pf = Node2D.new()
	_pf.draw.connect(_draw_poster_face)
	_poster.add_child(_pf)
	_pd = Node2D.new()
	_pd.draw.connect(_draw_poster_live)
	_poster.add_child(_pd)
	search = LineEdit.new()
	search.placeholder_text = "Search songs, artists, series"
	search.add_theme_font_size_override("font_size", UI.SMALL)
	search.add_theme_font_override("font", UI.face(UI.REG))
	for st in ["normal", "focus", "read_only"]:  # the box itself is drawn in _draw_chrome
		search.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	search.add_theme_color_override("font_color", paper)
	search.add_theme_color_override("font_placeholder_color", Color(paper, 0.6))
	search.add_theme_color_override("caret_color", paper)
	search.text_changed.connect(func(_t): _refilter(-2, true))
	search.text_submitted.connect(func(_t): search.release_focus())
	search.gui_input.connect(_search_keys)
	add_child(search)
	_layout()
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
	_cover_v += 1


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
	var c = s.courses.get(course)
	if c != null or not s.courses.is_empty():
		return c
	var own: Array = s.get("tkc", [])
	return own[0] if own.size() else null  # a .tkc-only song: its first chart is what the list shows of it


## the .tkc chart `slot` names, when this song has it (else null)
func _extra_of(s: Dictionary):
	if slot == "" or s == null:
		return null
	for c in s.get("tkc", []):
		if str(c.key) == slot:
			return c
	return null


## the difficulty the poster shows and PLAY would start: the chosen .tkc chart of this song,
## else the course column
func _active(s: Dictionary):
	var e = _extra_of(s)
	return e if e != null else _course_of(s)


## what the poster shows, as a key for the layers and the runs: a course name, or a chart's key
func _active_key(s) -> String:
	var e = _extra_of(s)
	if e != null:
		return str(e.key)
	var c = _course_of(s)
	if c != null and c.get("tkc", false):
		return str(c.key)  # a .tkc-only song: its first chart is what the list and the poster show
	return course


## a difficulty's key in the list the ← → keys step through: a course's name, or a chart's key
static func _step_key(v) -> String:
	return str(v) if v is String else str(v.key)


## the runs and lamps of what the poster shows: .tkc charts have their own record
func _hist_key(s: Dictionary) -> String:
	return "%s|%s" % [s.dir, _active_key(s)]


## the lettering on the poster's rubber source stamp (mockup V1)
func _stamp_word(c: Dictionary) -> String:
	if not c.get("tkc", false):
		return "TJA"
	var src: String = str(c.get("source", "")).strip_edges().to_lower()
	if src.begins_with("made"):
		return "MADE HERE"
	elif src.begins_with("tja"):
		return "TJA"
	elif src.begins_with("osu"):
		return "OSU!"
	return ""


## The library's own charts arrived (main.gd reads every folder on a worker): attach them to
## their songs, so a song's .tkc files are listed as difficulties after its TJA courses.
func set_tkc(by_dir: Dictionary) -> void:
	for s in songs:
		if by_dir.has(s.dir):
			s["tkc"] = by_dir[s.dir]
	_tkc_v += 1
	_refilter()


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
	_shown_v += 1
	_bump(0.25)
	_selected_changed()


const SPEED_MIN := 0.5
const SPEED_MAX := 2.0
const SPEED_STEP := 0.05


## Speed for the next play and for the preview: tempo and pitch together, or tempo only (keep_pitch).
func set_speed(v: float) -> void:
	var to := clampf(snappedf(v, SPEED_STEP), SPEED_MIN, SPEED_MAX)
	if is_equal_approx(to, speed):
		return
	speed = to
	preview.pitch_scale = speed
	Settings.apply_pitch(speed)
	speed_at = Time.get_ticks_msec() / 1000.0
	_bump(1.4)
	speed_changed.emit(speed)


## the song the list is on, or {} (the skin page shows it on its lane)
func selected_song() -> Dictionary:
	var s = _selected()
	return s if s != null else {}


func _selected():
	return shown[sel] if sel < shown.size() else null


func _selected_changed() -> void:
	var s = _selected()
	var id := int(s.id) if s else -1
	if id == _last_id:  # the same song (another course, a filter): the stage eases to the new numbers
		return
	_last_id = id
	changed_at = Time.get_ticks_msec() / 1000.0
	_bump(0.25)
	if s and id != preview_id:
		_stop_preview()

# ---------- keys ----------

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed:
		return
	if search.has_focus() or (_speed_edit and _speed_edit.has_focus()):
		return  # _search_keys / the speed box handles it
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
		KEY_A:
			_toggle_auto()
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
		KEY_E:
			if not event.echo:
				open_maker.emit(null)  # the chart maker: no song, it starts empty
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

## The layer a kind of hit lives in: a hover redraws that layer only.
const HOVER_LAYER := {"row": "wv", "bar": "wv", "pause": "dk", "chip": "pf", "play": "pf", "speed": "pf", "auto": "pf", "practice_pg": "pf", "history": "pf",
	"seek": "pd", "item": "ov", "menu": "ch", "nav": "ch", "maker": "ch", "practice": "ch", "clear": "ch", "search": "ch", "search_clear": "ch", "group": "ch"}


func _hover_in(layer: String) -> String:
	return _hover if HOVER_LAYER.get(_hover.get_slice(":", 0), "") == layer else ""


func _first_hit(hits: Array, p: Vector2) -> Variant:
	for h in hits:
		if h[0].has_point(p):
			return h
	return null


## What is at `pos` (browser px): the open menu first, then the chrome and dock, the poster, the list.
func _hit_at(pos: Vector2) -> Variant:
	var dp := pos - Vector2(_ox, 0.0)
	var h = null
	if not _menu.is_empty():
		h = _first_hit(_hits_ov, dp)
	if h == null:
		h = _first_hit(_hits_ch, dp)
	if h == null:
		h = _first_hit(_hits_dk, dp)
	if h == null:
		if _poster.visible:  # an empty list hides the poster: its hit rects are stale
			var pp := _poster_xf.affine_inverse() * pos
			h = _first_hit(_hits_pd, pp)
			if h == null:
				h = _first_hit(_hits_pf, pp)
	if h == null and dp.y >= _list_top() and dp.y <= _list_bottom():  # the list is clipped: a row's hidden part takes no clicks
		h = _first_hit(_row_hits, dp)
	return h


func _gui_input(event: InputEvent) -> void:
	if not is_processing_input():  # settings panel open
		return
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_bar_drag = false
		return
	if event is InputEventMouse:
		_mouse = event.position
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
				var hw = _hit_at(event.position)
				if hw != null and hw[1] == "speed":  # over the speed: the wheel sets it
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
					else:
						_menu = {}
					accept_event()
					return
				if h == null:
					return
				match h[1]:
					"menu":
						_open_menu(h[2], h[3])
					"maker":
						thumps.k.play()
						open_maker.emit(null)  # opened from the list: no song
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
					"auto":
						_toggle_auto()
					"practice_pg":
						var ps = _selected()
						if ps:
							practice_page.emit(ps, course)
					"speed":
						if h[2] == 0:
							_edit_speed()
						elif h[2] == 3 or h[2] == 4:  # the pitch buttons: moves with the speed (3), or kept (4)
							Settings.set_v("keep_pitch", h[2] == 4)
							thumps.k.play()
							_bump(1.4)
						elif h[2] != 2:
							set_speed(speed + h[2] * SPEED_STEP)
					"seek":
						_seek((_poster_xf.affine_inverse() * event.position).x)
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
						var now_key := _active_key(_selected())
						if str(h[2]) != now_key:
							var cur = _selected()
							var keep := int(cur.id) if cur else -2
							if h[2] is String and h[2] in COURSES:
								slot = ""
								course = h[2]
							else:
								slot = str(h[2])  # a .tkc chart of this song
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
			MOUSE_BUTTON_RIGHT:
				search.release_focus()
				if _help:
					_help = false
					accept_event()
					return
				if not _menu.is_empty():  # a right click is a click outside the menu, like a left one
					_menu = {}
					accept_event()
					return
				var hr = _hit_at(event.position)
				if hr != null and hr[1] == "speed":  # right click on the speed: back to normal
					set_speed(1.0)
					accept_event()
					return
				if hr == null or hr[1] != "row" or int(hr[2]) >= shown.size():
					return  # (not a row: a filter may just have changed the list under the last draw)
				if hr[2] != sel:  # the row under the mouse: its menu is about that song, so it becomes the selection
					sel = hr[2]
					thumps.k.play()
					_selected_changed()
				_open_song_menu(hr[2], event.position)
				accept_event()
	elif event is InputEventPanGesture:  # two-finger touchpad scroll
		if event.ctrl_pressed:
			return
		_wheel += event.delta.y
		_scroll_steps()
		accept_event()


func _toggle_auto() -> void:
	autoplay = not autoplay
	thumps.k.play()
	_bump(1.4)


## Whether the wheel, with the pointer where it is now, is the song list's (its songs, a menu, help) or
## the speed's. Anywhere else main gives the wheel to the volume knobs.
func wheel_used() -> bool:
	if not is_processing_input() or _help or not _menu.is_empty():
		return true
	var pos := get_local_mouse_position()
	var h = _hit_at(pos)
	if h != null and h[1] == "speed":
		return true
	var dp := pos - Vector2(_ox, 0.0)
	return dp.x <= LIST_R + 30.0 and dp.y >= _list_top() - CHIPS_H and dp.y <= _list_bottom()


## A box over the speed value: type a speed (1.25, 1.25x or 125%), Enter sets it, Esc or a click
## elsewhere leaves it.
func _edit_speed() -> void:
	if _speed_edit == null:
		_speed_edit = LineEdit.new()
		_speed_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
		_speed_edit.add_theme_font_size_override("font_size", 20)
		_speed_edit.add_theme_font_override("font", UI.face(UI.NUM))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(ink, 0.9)
		sb.border_color = paper
		sb.set_border_width_all(1)
		_speed_edit.add_theme_stylebox_override("normal", sb)
		_speed_edit.add_theme_stylebox_override("focus", sb)
		_speed_edit.add_theme_color_override("font_color", paper)
		_speed_edit.add_theme_color_override("caret_color", paper)
		_speed_edit.text_submitted.connect(func(t: String):
			var v: String = t.strip_edges().trim_suffix("x").trim_suffix("×")
			if v.ends_with("%"):
				v = str(v.trim_suffix("%").to_float() / 100.0)
			if v.is_valid_float():
				var f := v.to_float()
				set_speed(f / 100.0 if f > 3.0 else f)  # 125 means 125%: no speed is above 2x
			_speed_edit.hide())
		_speed_edit.focus_exited.connect(func(): _speed_edit.hide())
		_speed_edit.gui_input.connect(func(e):
			if e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE:
				_speed_edit.hide()
				_speed_edit.accept_event())
		add_child(_speed_edit)
	var r := _speed_rect
	var tl: Vector2 = _poster_xf * r.position
	_speed_edit.position = tl - Vector2(6.0, 0.0)
	_speed_edit.size = Vector2(r.size.x + 12.0, r.size.y)
	_speed_edit.text = ("%.2f" % speed).trim_suffix("0")
	_speed_edit.show()
	_speed_edit.grab_focus()
	_speed_edit.select_all()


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
	# this song's difficulties, in the order the poster shows them: its TJA courses, then its
	# own .tkc charts. A song with no TJA course (a .tkc-only folder) steps through its charts.
	var steps: Array = []
	if s == null or not s.courses.is_empty():
		steps = COURSES.duplicate()
	if s:
		steps.append_array(s.get("tkc", []))
	if steps.is_empty():  # a bookkeeping accident, not a song: still step the courses
		steps = COURSES.duplicate()
	var at := 0
	var now_key := _active_key(s)
	for i in steps.size():
		if _step_key(steps[i]) == now_key:
			at = i
	var take = steps[posmod(at + d, steps.size())]
	if take is String:
		slot = ""
		course = take
	else:
		slot = str(take.key)
	thumps.d.play()
	_refilter(int(s.id) if s else -1)


func _play() -> void:
	var s = _selected()
	if s == null:
		return
	var c = _active(s)
	if c == null:
		return
	thumps.d.play()
	if not c.get("ok", true):
		return  # a chart that failed its check is listed with its reason and cannot be played
	if not c.get("tkc", false):
		Settings.set_v("course", c.name)  # a course column: remembered for the next session
	Settings.set_v("last_song", int(s.id))
	hold_preview = true
	_stop_preview()
	var e: Dictionary = s
	if c.get("tkc", false):  # the player opens THIS chart (its path in `tkc_path`), not the song's TJA
		e = s.duplicate()
		e["tkc_path"] = str(s.dir).path_join(str(c.file))
		e["tkc_course"] = str(c.name)
	play.emit(e, str(c.name), cache.get(int(s.id)))


# ---------- layout, easing and the layers' state ----------

func _list_top() -> float:
	return LIST_TOP + (CHIPS_H if heads.size() > 1 else 0.0)


func _list_bottom() -> float:
	return _dh - DOCK_GAP - 6.0


## the window's size in design px, and where the layers sit in it
func _layout() -> void:
	_vp = get_viewport_rect().size
	_ox = maxf(0.0, (_vp.x - DESIGN_W) / 2.0)
	_dh = maxf(720.0, _vp.y)
	_bv.size = _vp
	_ch.position = Vector2(_ox, 0.0)
	_dk.position = Vector2(_ox, 0.0)
	search.position = Vector2(_ox + SEARCH_BOX.position.x + 34.0, SEARCH_BOX.position.y)
	search.size = Vector2(SEARCH_BOX.size.x - 34.0 - 44.0, SEARCH_BOX.size.y)
	_place_list()
	_bump(0.1)


## the list's clip: between the group chips (or the count) and the dock
func _place_list() -> void:
	var top := _list_top()
	_wv.position = Vector2(_ox + WV_X, top)
	_wv.size = Vector2(WV_W, _list_bottom() - top)


## Keep the poster drawing every frame until `secs` from now: numbers glide, lines fade, colours settle.
func _bump(secs := 0.7) -> void:
	_busy_until = maxf(_busy_until, Time.get_ticks_msec() / 1000.0 + secs)


func _process(delta: float) -> void:
	if not visible:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var s = _selected()
	if s and not paused and not hold_preview and now - changed_at > PREVIEW_DELAY and preview_id != int(s.id):
		_start_preview(s)
	if preview.playing and not _looping and preview.get_playback_position() > preview_start + PREVIEW_LEN:
		# once: restarting this fade every frame kept it from ever finishing, so the preview
		# sat near-silent after its first 22 s and never came back
		_fade_to(-40.0, 0.6, func(): preview.play(preview_start); _fade_to(0.0, 0.5))
		_looping = true
	_acc += delta
	if not Settings.render_due:  # the loop runs faster than the screen: all the rest once a drawn frame
		return
	var dt := _acc
	_acc = 0.0
	_rtick += 1
	if _relayout:
		_relayout = false
		_layout()
	if _wv.position.y != _list_top():
		_place_list()
	scroll = lerpf(scroll, float(sel), minf(1.0, dt * 14.0))
	if absf(scroll - sel) < 0.002:
		scroll = float(sel)
	var target := _tint
	if s:
		var cv = _cover_tex.get(s.dir)
		target = cv[2] if cv else level_color(_active(s).lv).darkened(0.1)
	_tint = _tint.lerp(target, 1.0 - exp(-dt * 7.0))
	if s and (now < _busy_until or _d.is_empty()):
		if _ease_stage(dt, s):
			_bump(0.12)
	for id in _xf:
		if _xf[id].t < 1.0:
			_xf[id].t = minf(1.0, _xf[id].t + dt / 0.38)
			_bump(0.12)
	if not _menu.is_empty() and _menu_t < 1.0:
		_menu_t = minf(1.0, _menu_t + dt / 0.1)
	if now - _want_at > 0.06:  # a few times a second is plenty: covers load on workers, and 250 ms keeps them from the trim
		_want_at = now
		_refresh_hist()
		_want_covers()
	if now - _trim_at > 0.25:  # also while no cover finishes loading, so a fast scroll cannot hold the cap open
		_trim_at = now
		_trim_covers()
	_place(now)
	_layer_keys(now)


var _trim_at := 0.0
var _was_entering := true


## the covers the list shows, asked for (they load on workers) and kept in memory while they are on screen: the
## layers draw rarely now, so what keeps a cover from the trim is this, once a frame
func _want_covers() -> void:
	var span := _rows_span()
	for i in range(span.x, span.y + 1):
		_cover(shown[i].dir)


## the rows the list shows now: from the first to the last index (none: y < x), as far as the list has room above
## and below the selected row's place
func _rows_span() -> Vector2i:
	var top := _list_top()
	var bottom := _list_bottom()
	var mid := top + (bottom - top) * SEL_AT
	var above := int(ceil((mid - top) / ROW_H)) + 2
	var below := int(ceil((bottom - mid) / ROW_H)) + 2
	return Vector2i(maxi(0, int(floor(scroll)) - above), mini(shown.size() - 1, int(ceil(scroll)) + below))


## the entrance, and the poster's drift: its node's turn and place, a pixel or two over a minute or more
func _place(now: float) -> void:
	var e := _ease_out((now - entered_at) / 0.45)
	var turn := POSTER_TURN + DRIFT_TURN * sin(now * TAU / 83.0)
	var shift := Vector2(DRIFT_PX * sin(now * TAU / 97.0), DRIFT_PX * 0.75 * sin(now * TAU / 61.0 + 1.3))
	var centre := Vector2(_ox + POSTER_CX, _dh / 2.0 + POSTER_DY) + shift + Vector2(26.0 * (1.0 - e), 0.0)
	_poster.rotation = turn
	_poster.position = centre - (POSTER_SIZE / 2.0).rotated(turn)
	_poster.modulate.a = e
	_poster.visible = not shown.is_empty()
	if not _poster.visible and HOVER_LAYER.get(_hover.get_slice(":", 0), "") in ["pf", "pd"]:  # the poster went away under the mouse
		_hover = ""
		mouse_default_cursor_shape = Control.CURSOR_ARROW
	_poster_xf = _poster.transform
	var entering := now - entered_at < 0.6
	if entering or _was_entering:
		_ch.modulate.a = e
		_wv.modulate.a = e
		_dk.modulate.a = e
		search.modulate.a = e
	_was_entering = entering


func _live() -> bool:
	var s = _selected()
	return s != null and preview.playing and not preview.stream_paused and not paused and preview_id == int(s.id)


## where in the chart the preview is, 0..1, or -1 when it isn't this song's preview
func _progress(s: Dictionary) -> float:
	var c = _active(s)
	if c != null and preview_id == int(s.id) and preview.stream != null and c.len > 0:
		return clampf(preview.get_playback_position() / float(c.len), 0.0, 1.0)
	return -1.0


## Each layer draws again only when what it shows changed: a key of that state, once a frame. While the poster
## eases or fades (see _bump) its two parts draw every frame; a line that pans moves its layer a step at a time.
func _layer_keys(now: float) -> void:
	var busy := now < _busy_until
	var tick := _rtick if busy else 0
	var s = _selected()
	var sid := int(s.id) if s else -1
	var live := _live()
	var beat := snappedf(_beat(), 0.04) if live else 0.0
	var c = _course_of(s) if s else null
	var lv := int(c.lv) if c else 0
	var prog := snappedf(_progress(s), 0.002) if s else -1.0
	var mouse := _mouse
	_refresh_layer("ch", hash([_vp, course, stars.hash(), cat, sort, practice_only, search.text, search.has_focus(), shown.size(),
		sel if heads.size() > 1 else -1, _shown_v if heads.size() > 1 else -1, _hover_in("ch"), _menu.get("id", ""), lv]), _ch)
	_refresh_layer("wv", hash([_vp, scroll, sel, _shown_v, _cover_v, _hist_v, _hist_layout, course, _hover_in("wv"), _bar_drag, search.text, _tkc_v]), _wv)
	_refresh_layer("dk", hash([_vp, sid, paused, live, beat, _pan_sig("dk"), int(_preview_time(s)) if s else 0, _hover_in("dk"),
		_tint.to_rgba32()]), _dk)
	_refresh_layer("pf", hash([_vp, sid, course, slot, _tkc_v, speed, Settings.get_v("keep_pitch"), autoplay, _hist_v, _hist_layout, _cover_v, _tint.to_rgba32(), _hover_in("pf"), tick]), _pf)
	var seek := _hover_in("pd")
	_refresh_layer("pd", hash([_vp, sid, course, slot, _tkc_v, _cover_v, prog, live, beat, _pan_sig("pd"), seek, mouse.x if seek != "" else 0.0, tick]), _pd)
	var tip := _tip_on()
	_refresh_layer("ov", hash([_vp, _help, _menu.get("id", ""), _menu.get("items", []), _menu_i, _menu_t, _hover, tip, mouse if tip else Vector2.ZERO, _bar_drag]), self)


func _refresh_layer(id: String, key: int, node: CanvasItem) -> void:
	if _keys.get(id) != key:
		_keys[id] = key
		node.queue_redraw()


## a line that pans: its offset now (see _pan_text), for the layer's key
func _pan_sig(layer: String) -> int:
	var specs: Array = _pan_specs.get(layer, [])
	var h := 0
	for sp in specs:
		h = hash([h, snappedf(_pan_off(sp[0], sp[1]), 0.25)])
	return h


## after a short rest on a button: show what it does
func _tip_on() -> bool:
	if _help or _bar_drag or not _menu.is_empty() or not (TIPS.has(_hover) or _hover.begins_with("seek")):
		return false
	return Time.get_ticks_msec() / 1000.0 - _hover_since >= 0.35


# ---------- preview ----------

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
	var path := Settings.song_path(s.audio)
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


const PAN_PAUSE := 1.5  ## s a line that doesn't fit rests at each end before it pans
const PAN_SPEED := 45.0  ## px/s, its slow ping-pong
const PAN_FADE := 24.0  ## px of soft fade at a clip edge a line is leaving or hiding behind
var _glyph_x := {}  ## "size|text" -> x of each character's left edge (+ the total at the end)


## how far a line `total` wide that shows `width` of itself has panned now: it rests at its start, pans to its end,
## rests, and pans back. The clock restarts when the selection changes.
func _pan_off(total: float, width: float) -> float:
	var travel := total - width
	if travel <= 0.0:
		return 0.0
	var leg := travel / PAN_SPEED
	var ph := fposmod(Time.get_ticks_msec() / 1000.0 - changed_at, PAN_PAUSE * 2.0 + leg * 2.0)
	if ph < PAN_PAUSE:
		return 0.0
	if ph < PAN_PAUSE + leg:
		return (ph - PAN_PAUSE) * PAN_SPEED
	if ph < PAN_PAUSE * 2.0 + leg:
		return travel
	return travel - (ph - PAN_PAUSE * 2.0 - leg) * PAN_SPEED


## One line, baseline at pos. One that fits is drawn as is. One that doesn't pans slowly (see _pan_off), fading at the
## edge it is leaving or hiding behind: at rest its start is crisp and only its end fades, and the fade of the edge it
## moves away from grows from nothing as it moves. `layer` is the layer drawing it: its key follows the pan.
func _pan_text(ci: CanvasItem, layer: String, text: String, pos: Vector2, size: int, col: Color, width: float, f := UI.REG) -> void:
	if text == "" or col.a <= 0.0:
		return
	if UI.tw(text, size, f) <= width:
		UI.text(ci, text, pos, size, col, f)
		return
	var key := "%d|%d|%s" % [f, size, text]
	var fnt := UI.face(f)
	if not _glyph_x.has(key):
		if _glyph_x.size() > 64:
			_glyph_x.clear()
		var xs0 := PackedFloat32Array([0.0])
		for i in text.length():  # prefix widths, so the edges match the shaped line (kerning, hinting) as ui.gd _cut_pieces does
			xs0.append(fnt.get_string_size(text.left(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
		_glyph_x[key] = xs0
	var xs: PackedFloat32Array = _glyph_x[key]
	var total := xs[-1]
	if total <= width:
		UI.text(ci, text, pos, size, col, f)
		return
	if not _pan_specs.has(layer):
		_pan_specs[layer] = []
	_pan_specs[layer].append([total, width])
	var off := _pan_off(total, width)
	var fl := minf(PAN_FADE, off)  # the fades: none at the start while it rests, none at the end once it got there
	var fr := minf(PAN_FADE, total - width - off)
	var first := -1
	var last := -1
	for i in text.length():
		var gx := xs[i] - off
		var gw := xs[i + 1] - xs[i]
		if gx + gw < 0.0 or gx > width:
			continue
		if gx >= fl and gx + gw <= width - fr:
			if first < 0:
				first = i
			last = i
			continue
		var k := 1.0
		if fl > 0.0:
			k = minf(k, clampf(gx / fl, 0.0, 1.0))
		if fr > 0.0:
			k = minf(k, clampf((width - gx - gw) / fr, 0.0, 1.0))
		if k > 0.0:  # the few characters in a fade, one by one with their own alpha
			ci.draw_string(fnt, pos + Vector2(gx, 0), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col, col.a * k))
	if first >= 0:
		ci.draw_string(fnt, pos + Vector2(xs[first] - off, 0), text.substr(first, last - first + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _beat() -> float:
	## 0..1 pulse on the preview's beat (1 right on the beat), 0 when silent
	var s = _selected()
	if paused or not preview.playing or s == null or preview_id != int(s.id):
		return 0.0
	if _extra_of(s) != null or str(s.get("tja", "")) == "":
		return 0.0  # a .tkc chart: its timing lives in the chart's own header map, not in a TJA file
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
		var path := Settings.song_path(s.tja)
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


func _draw_bg_layer() -> void:
	_bv.draw_rect(Rect2(Vector2.ZERO, _vp), ink)


## A key cap: a small slanted outline with the key in it; returns the x after it.
func _key_cap(ci: CanvasItem, label: String, x: float, y: float, col: Color) -> float:
	var w := maxf(20.0, UI.tw(label, UI.LABEL, UI.CAPS) + 12.0)
	UI.outline(ci, UI.slab_pts(x, y - 15.0, x + w, y + 3.0, 4.0), Color(col, 0.45), 1.0)
	UI.text(ci, label, Vector2(x + w / 2.0 + 2.0, y - 2.0), UI.LABEL, Color(col, 0.85), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	return x + w + 8.0


# ---------- the chrome: brand, search, filters, group chips, nav ----------

func _draw_chrome() -> void:
	_hits_ch.clear()
	var s = _selected()
	var c = _course_of(s) if s else null
	UI.fill(_ch, UI.slab_pts(40.0, BRAND_Y - 8.0, 60.0, BRAND_Y - 4.0, 6.0), paper)
	UI.text(_ch, "TAIKO PRACTICE", Vector2(70.0, BRAND_Y), UI.LABEL, Color(paper, 0.85), UI.CAPS)
	_draw_search_box()
	_draw_filters(level_color(c.lv) if c else grey)
	UI.text(_ch, "%s %s" % [UI.grouped(shown.size()), "SONG" if shown.size() == 1 else "SONGS"], Vector2(40.0, COUNT_Y), UI.LABEL, grey, UI.CAPS)
	if shown.is_empty() and not songs.is_empty():  # no songs at all: main shows "No songs yet"
		UI.text(_ch, "No songs match.", Vector2(LIST_X, LIST_TOP + 60.0), 18, paper)
		UI.text(_ch, "Backspace clears the filters.", Vector2(LIST_X, LIST_TOP + 86.0), UI.SMALL, grey)
	_draw_group_chips()
	_draw_maker()
	_draw_nav()


## the search box: a slanted plate, the search icon, the / key; the text itself is the LineEdit's
func _draw_search_box() -> void:
	var b := SEARCH_BOX
	var focus := search.has_focus()
	var pts := PackedVector2Array([b.position, Vector2(b.end.x, b.position.y), Vector2(b.end.x - 10.0, b.end.y), Vector2(b.position.x - 10.0, b.end.y)])
	UI.fill(_ch, pts, Color(paper, 0.16 if focus else 0.08))
	if focus:
		UI.outline(_ch, pts, Color(paper, 0.7), 1.0)
	UI.icon(_ch, "search", b.position + Vector2(12.0, 16.0), 15.0, Color(paper, 0.95 if focus else 0.8))
	_hits_ch.append([Rect2(b.position.x - 10.0, b.position.y, 44.0, b.size.y), "search", 0])
	if search.text != "":
		var hot: bool = _hover == "search_clear:0"
		UI.icon(_ch, "close", Vector2(b.end.x - 22.0, b.position.y + 16.0), 12.0, Color(paper, 1.0 if hot else 0.7))
		_hits_ch.append([Rect2(b.end.x - 44.0, b.position.y, 40.0, b.size.y), "search_clear", 0])
	elif not focus:
		_key_cap(_ch, "/", b.end.x - 34.0, b.position.y + 22.0, paper)


## the filters: each one a button with a menu; engaged ones turn to paper. `lc` is the selected song's course colour.
func _draw_filters(lc: Color) -> void:
	var x := 40.0
	var y := FILTER_Y
	x = _filter_btn(x, y, "course", "course", course.to_upper(), lc, false, true)
	var star_text := "ALL"
	if stars.size():
		var lv := stars.keys()
		lv.sort()
		star_text = ",".join(lv.map(func(n): return str(n)))
	x = _filter_btn(x, y, "stars", "star", UI.fit(star_text, 58.0, UI.LABEL, UI.CAPS), paper, stars.size() > 0)
	x = _filter_btn(x, y, "cat", "tag", UI.fit(cat.to_upper() if cat != "" else "CATEGORY", 96.0, UI.LABEL, UI.CAPS), paper, cat != "")
	x = _filter_btn(x, y, "sort", "sort", SORTS[sort].to_upper(), paper, false)
	# in practice: an on/off
	var hot: bool = _hover == "practice:0"
	var pts := UI.slab_pts(x, y, x + 28.0, y + 24.0, 6.0)
	UI.fill(_ch, pts, Color(paper, 0.92) if practice_only else Color(paper, 0.16 if hot else 0.08))
	UI.icon(_ch, "flag", Vector2(x + 17.0, y + 12.0), 12.0, ink if practice_only else Color(paper, 0.85))
	_hits_ch.append([Rect2(x, y, 28.0, 24.0), "practice", 0])
	x += 36.0
	if stars.size() or cat != "" or practice_only or search.text != "":
		var cl := Rect2(x, y, 26.0, 24.0)
		_hits_ch.append([cl, "clear", 0])
		if _hover == "clear:0":
			UI.fill(_ch, UI.slab_pts(cl.position.x, cl.position.y, cl.end.x, cl.end.y, 6.0), Color(paper, 0.16))
		UI.icon(_ch, "close", cl.get_center(), 10.0, paper)


## a filter button: icon, its value, a chevron. The course button is tinted `col`, an engaged one is paper with ink on
## it. Returns the x after it.
func _filter_btn(x: float, y: float, id: String, icon_name: String, label: String, col: Color, active: bool, tinted := false) -> float:
	var w := 26.0 + UI.tw(label, UI.LABEL, UI.CAPS) + 22.0
	var hot: bool = _menu.get("id", "") == id or _hover == "menu:" + id
	var fg := paper
	var pts := UI.slab_pts(x, y, x + w, y + 24.0, 6.0)
	if active:
		UI.fill(_ch, pts, Color(paper, 0.92))
		fg = ink
	elif tinted:
		UI.fill(_ch, pts, Color(col, 0.45 if hot else 0.28))
	else:
		UI.fill(_ch, pts, Color(paper, 0.16 if hot else 0.08))
	UI.icon(_ch, icon_name, Vector2(x + 17.0, y + 12.0), 12.0, fg if not tinted else col)
	UI.text(_ch, label, Vector2(x + 28.0, y + 17.0), UI.LABEL, fg, UI.CAPS)
	UI.icon(_ch, "chevron", Vector2(x + w - 5.0, y + 13.0), 8.0, Color(fg, 0.7))
	_hits_ch.append([Rect2(x, y, w, 24.0), "menu", id, Rect2(x, y, w, 24.0)])
	return x + w + 8.0


## A row of chips above the wheel, one per search group with its song count, the group you are in lit; click one
## (or PgUp / PgDn) to jump there. The row slides to keep your group in view.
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
		var name := UI.fit(str(h.value), 120.0, UI.LABEL, UI.BOLD)
		var cnt := str(h.count)
		var w := UI.tw(kind, UI.LABEL, UI.CAPS) + (UI.tw(name, UI.LABEL, UI.BOLD) + 8.0 if name != "" else 0.0) + UI.tw(cnt, UI.LABEL, UI.CAPS) + 40.0
		kinds.append([kind, name, cnt, w])
	var left := 44.0
	var right := LIST_R
	var y := LIST_TOP
	var first := 0  # slide until the lit chip fits
	while first < cur:
		var used := 0.0
		for i in range(first, cur + 1):
			used += kinds[i][3] + 8.0
		if used <= right - left - 56.0:
			break
		first += 1
	var x := left
	if first > 0:
		_tri(_ch, Vector2(left + 4.0, y + 12.0), -1.0, grey)
		UI.text(_ch, str(first), Vector2(left + 14.0, y + 17.0), UI.LABEL, grey, UI.CAPS)
		x += 44.0
	for i in range(first, st.size()):
		var k: Array = kinds[i]
		if x + k[3] > right - (44.0 if i < st.size() - 1 else 0.0) and i > cur:
			UI.text(_ch, "+%d" % (st.size() - i), Vector2(right - 14.0, y + 17.0), UI.LABEL, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
			_tri(_ch, Vector2(right - 4.0, y + 12.0), 1.0, grey)
			break
		var rect := Rect2(x, y, k[3], 24.0)
		var on := i == cur
		var hov := _hover == "group:%d" % st[i]
		UI.fill(_ch, UI.slab_pts(rect.position.x, rect.position.y, rect.end.x, rect.end.y, 6.0), Color(paper, 0.92) if on else Color(paper, 0.16 if hov else 0.08))
		var tx := x + 12.0
		UI.text(_ch, k[0], Vector2(tx, y + 17.0), UI.LABEL, Color(ink, 0.7) if on else Color(grey, 0.9), UI.CAPS)
		tx += UI.tw(k[0], UI.LABEL, UI.CAPS) + 8.0
		if k[1] != "":
			UI.text(_ch, k[1], Vector2(tx, y + 17.0), UI.LABEL, ink if on else Color(paper, 0.85), UI.BOLD)
		UI.text(_ch, k[2], Vector2(rect.end.x - 12.0, y + 17.0), UI.LABEL, ink if on else Color(grey, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		_hits_ch.append([rect, "group", st[i]])
		x += k[3] + 8.0


## the other screens, one row of icons and names under the list, right-aligned with it; hovering one shows its key
const NAV := [["diagnose", "diagnose", "Diagnose"], ["skins", "skin", "Skins"], ["calibrate", "calibrate", "Calibrate"], ["settings", "settings", "Settings"], ["help", "help", ""]]
## The chart maker's slip: the one paper thing on this wall besides the poster. It is pasted in the strip of
## wall between the dock and the poster, its foot level with the nav row's, and it is stamped.
const MAKER_SIZE := Vector2(70.0, 96.0)
const MAKER_RIGHT := 500.0  ## its right edge, px: the strip between the dock (ends at 426) and the poster (from 505)
const MAKER_FOOT := 8.0  ## its foot, px up from the window's
const MAKER_TURN := 0.022  ## radians: pasted a little askew, against the poster's -2 degrees
const MAKER_LABEL := ["CHART", "MAKER"]  ## the stamp's two lines, in this order
const TIPS := {
	"maker:0": ["Chart maker — make a chart of your own", "E"],
	"nav:diagnose": ["Diagnose — what's really going wrong when you practise", "G"],
	"nav:skins": ["Skins — change how notes and the lane look", "S"], "nav:calibrate": ["Calibrate — tap along to set your timing offset", "F2"],
	"nav:settings": ["Settings — volume, timing, theme and display", "F4"], "nav:help": ["All the keys", "F1"],
	"menu:course": ["Difficulty", "← →"], "menu:stars": ["Only songs with these star levels", "1–0"], "menu:cat": ["Only songs in one category", "C"],
	"menu:sort": ["Order of the list", "Tab"], "practice:0": ["Only songs in your practice list", "P"], "clear:0": ["Clear search and filters", "Backspace"],
	"speed:-1": ["Slower", "Ctrl + ↓"], "speed:1": ["Faster", "Ctrl + ↑"], "speed:0": ["Click to type a speed · wheel to change · right click: 1×", ""],
	"speed:2": ["Wheel to change the speed · right click: 1×", "Ctrl + ↑ ↓"],
	"practice_pg:0": ["Practice: pick the part of this chart to play", ""],
	"auto:0": ["Autoplay: the next play hits every note itself, and keeps no score", "A"],
	"speed:3": ["Pitch moves with the speed (sped up songs sound higher)", ""],
	"speed:4": ["Pitch stays: only the tempo changes", ""], "play:0": ["Play this song", "F  J"],
	"bar:0": ["Drag to run through the list", "PgUp PgDn"], "search:0": ["Search", "/"], "history:0": ["Your progress on this chart", "H"],
	"pause:0": ["Pause or resume the preview", "M"],
}


## The chart maker: a stamped paper slip pasted on the wall beside the nav, so that way in stands out from
## the icons. It hangs there always; a hover turns it to fresh paper, outlined. E, or a click: both open it
## with no song (the row's menu opens it with one, see SONG_MENU).
func _draw_maker() -> void:
	var hot: bool = _hover == "maker:0"
	var size := MAKER_SIZE
	var centre := Vector2(MAKER_RIGHT - size.x / 2.0, _dh - MAKER_FOOT - size.y / 2.0)
	UI.poster(_ch, centre, size, MAKER_TURN, paper if hot else stock)
	if hot:  # on this wall a hover is more light, not more ink
		UI.outline(_ch, UI.slab_pts(0.0, 0.0, size.x, size.y, 0.0), Color(paper, 0.95), 2.0)
	# the stamp: a hairline frame, a rule inside it, and the two words between the rule's sides
	var rule := 1.0 if hot else 0.6
	UI.outline(_ch, UI.slab_pts(2.0, 2.0, size.x - 2.0, 60.0, 0.0), Color(ink, rule * 0.45), 1.0)
	UI.outline(_ch, UI.slab_pts(5.5, 5.5, size.x - 5.5, 56.5, 0.0), Color(ink, rule), 1.0)
	for i in MAKER_LABEL.size():
		var line: String = UI.fit(MAKER_LABEL[i], size.x - 14.0, 14, UI.CAPS)
		UI.text(_ch, line, Vector2(size.x / 2.0, 30.0 + i * 18.0), 14, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	# its key on an ink band at its foot, as the poster carries PLAY's
	var rim := 5.0  # paper left round the ink, as the poster leaves it round its band
	UI.halftone_in(_ch, UI.slab_pts(rim, 56.0, size.x - rim, 66.0, 0.0), 7.0, 3.0, Vector3(-5.6, 0.0, 0.1), Color(ink, 0.97))
	UI.fill(_ch, UI.slab_pts(rim, 66.0, size.x - rim, size.y - rim, 0.0), Color(ink, 0.97))
	_key_cap(_ch, "E", size.x / 2.0 - 10.0, 86.0, paper)
	UI.poster_end(_ch)
	_hits_ch.append([Rect2(MAKER_RIGHT - size.x, centre.y - size.y / 2.0 - 4.0, size.x + 4.0, size.y + 8.0), "maker", 0])


func _draw_nav() -> void:
	var y := _dh - NAV_FOOT
	var x := LIST_R
	for i in range(NAV.size() - 1, -1, -1):
		var n: Array = NAV[i]
		var w := 18.0 if n[2] == "" else 24.0 + UI.tw(n[2], UI.LABEL)
		x -= w
		var hot: bool = _hover == "nav:" + n[0]
		var al := 1.0 if hot else 0.85
		UI.icon(_ch, n[1], Vector2(x + 7.0, y - 4.0), 14.0, Color(paper, al))
		if n[2] != "":
			UI.text(_ch, n[2], Vector2(x + 22.0, y), UI.LABEL, Color(paper, al))
		if hot:
			UI.fill(_ch, UI.slab_pts(x, y + 7.0, x + w, y + 9.0, 3.0), Color(paper, 0.8))
		_hits_ch.append([Rect2(x - 6.0, y - 20.0, w + 12.0, 32.0), "nav", n[0]])
		x -= 18.0


# ---------- menus, the tip, the key panel: the overlay, the browser's own _draw ----------

func _draw() -> void:
	_hits_ov.clear()
	if not _menu.is_empty():
		draw_set_transform(Vector2(_ox, 0.0))
		_draw_menu()
		draw_set_transform(Vector2.ZERO)
	_draw_tooltip()
	if _help:
		_draw_help()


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
	var w := 190.0
	var h := items.size() * 28.0 + 12.0
	if multi:
		w = 244.0
		h = 2 * 40.0 + 12.0 + 30.0
	_menu = {"id": id, "rect": Rect2(anchor.position.x, anchor.end.y + 4.0, w, h), "items": items, "multi": multi}
	_menu_i = 0
	for i in items.size():
		if items[i][2]:
			_menu_i = i
			break
	_menu_t = 0.0
	thumps.k.play()


## A right click on a song opens this menu, at the pointer. One row per action, in order, as
## [label, id]: `_draw_menu` draws the rows and `_menu_pick` runs the one picked, so another action is
## one row here and one arm in `_menu_pick`'s "song" case -- the drawing, the keys and the click outside
## are the filter menus' own.
const SONG_MENU := [["Make a chart for this song", "maker"]]


## The song's own menu at the pointer (browser px). The song it is about rides along in _menu, so a pick
## knows which one it was opened for.
func _open_song_menu(i: int, at: Vector2) -> void:
	var items: Array = []
	for a in SONG_MENU:
		items.append([a[0], a[1], false])
	var w := 190.0
	for it in items:  # wide enough for the longest row: `_draw_menu` cuts one to r.size.x - 52
		w = maxf(w, UI.tw(str(it[0]), UI.SMALL) + 60.0)
	var h := items.size() * 28.0 + 12.0
	var p := Vector2(at.x - _ox, at.y)
	var dw := _vp.x - 2.0 * _ox  # the design's width in this window
	p.x = clampf(p.x, 8.0, maxf(8.0, dw - w - 8.0))  # it opens at the pointer, and stays on the design
	p.y = clampf(p.y, 8.0, maxf(8.0, _dh - h - 8.0))
	_menu = {"id": "song", "rect": Rect2(p, Vector2(w, h)), "items": items, "multi": false, "song": shown[i]}
	_menu_i = 0
	_menu_t = 0.0
	thumps.k.play()


func _menu_pick(i: int) -> void:
	var item: Array = _menu.items[i]
	match _menu.id:
		"song":
			var song: Dictionary = _menu.get("song", {})
			if item[1] == "maker":  # the chart maker, about this song (the maker itself is not written yet)
				open_maker.emit(song)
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


## the open menu, in design px: a dark slanted plate on a shadow; the row you are on (mouse or keys) is a paper strip
func _draw_menu() -> void:
	var k := 1.0 - pow(1.0 - _menu_t, 3.0)
	var r: Rect2 = _menu.rect
	r.position.y -= (1.0 - k) * 6.0
	var body := UI.slab_pts(r.position.x, r.position.y, r.end.x, r.end.y, 8.0)
	UI.fill(self, UI.moved(body, Vector2(6.0, 7.0)), Color(0, 0, 0, 0.5 * k))
	UI.fill(self, body, Color(plate, 0.98 * k))
	UI.outline(self, body, Color(paper, 0.22 * k), 1.0)
	var items: Array = _menu.items
	if _menu.multi:  # stars: two rows of five, in their own colours
		var cw := (r.size.x - 20.0) / 5.0
		for i in items.size():
			var cell := Rect2(r.position.x + 12.0 + (i % 5) * cw, r.position.y + 6.0 + (i / 5) * 40.0, cw - 2.0, 38.0)
			var on: bool = items[i][2]
			var lc := level_color(items[i][1])
			var hot: bool = _hover == "item:%d" % i or _menu_i == i
			var cp := UI.slab_pts(cell.position.x, cell.position.y, cell.end.x, cell.end.y, 5.0)
			if on:
				UI.fill(self, cp, Color(lc, 0.95 * k))
			elif hot:
				UI.fill(self, cp, Color(paper, 0.2 * k))
			else:
				UI.fill(self, cp, Color(paper, 0.06 * k))
			if on and hot:
				UI.outline(self, cp, Color(paper, 0.9 * k), 1.5)
			UI.icon(self, "star", cell.position + Vector2(15, 19), 10.0, Color(ink if on else lc, k))
			UI.text(self, str(items[i][1]), cell.position + Vector2(cell.size.x - 6.0, 26.0), UI.SMALL + 3, Color(ink if on else paper, k), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
			_hits_ov.append([cell, "item", i])
		UI.text(self, "PICK ANY NUMBER OF LEVELS", Vector2(r.position.x + 14.0, r.end.y - 11.0), UI.LABEL - 2, Color(grey, k), UI.CAPS)
		return
	for i in items.size():
		var row := Rect2(r.position.x + 10.0, r.position.y + 6.0 + i * 28.0, r.size.x - 18.0, 28.0)
		var hot: bool = _hover == "item:%d" % i or _menu_i == i
		var on: bool = items[i][2]
		if hot:
			UI.fill(self, UI.slab_pts(row.position.x, row.position.y, row.end.x, row.end.y, 5.0), Color(stock, k))
		if on:
			UI.icon(self, "check", row.position + Vector2(16, 14), 11.0, Color(ink if hot else paper, k))
		UI.text(self, UI.fit(str(items[i][0]), r.size.x - 52.0, UI.SMALL), row.position + Vector2(30, 19), UI.SMALL, Color(ink if hot else paper, k))
		_hits_ov.append([row, "item", i])


## what a button does and its key: a paper slip, ink on it (browser px, it follows the mouse)
func _draw_tooltip() -> void:
	if not _tip_on():
		return
	var tip: Array = TIPS.get(_hover, [])
	if _hover.begins_with("seek"):  # the density bar: its numbers, and that a click jumps the preview
		var ss = _selected()
		var sc = _active(ss) if ss else null
		if sc and int(sc.len) > 0:
			tip = ["Average %.1f/s  ·  peak %d/s  ·  longest 1/4 %d  ·  click to jump" % [sc.avg, roundi(sc.pk), roundi(sc.st)], ""]
	if tip.is_empty():
		return
	var m := _mouse
	var tw := UI.tw(tip[0], UI.SMALL)
	var kw: float = (UI.tw(tip[1], UI.LABEL, UI.CAPS) + 28.0) if tip[1] != "" else 0.0
	var w: float = tw + kw + 26.0
	var pos := Vector2(clampf(m.x + 12.0, 8.0, _vp.x - w - 8.0), m.y + 24.0)
	if pos.y + 32.0 > _vp.y:
		pos.y = m.y - 44.0
	var slip := UI.slab_pts(pos.x, pos.y, pos.x + w, pos.y + 28.0, 6.0)
	UI.fill(self, UI.moved(slip, Vector2(4.0, 5.0)), Color(0, 0, 0, 0.5))
	UI.fill(self, slip, stock)
	UI.text(self, tip[0], pos + Vector2(14, 19), UI.SMALL, ink)
	if tip[1] != "":
		_key_cap(self, tip[1], pos.x + 28.0 + tw, pos.y + 21.0, ink)


const HELP := [["In the list", [["↑ ↓", "Move (or D K)"], ["PgUp PgDn", "Jump, or next group"], ["F J", "Play (or Enter)"], ["M", "pause / play the preview"], ["← →", "Difficulty"], ["Wheel on SPEED", "Practice speed (or Ctrl + ↑ ↓)"], ["A", "Autoplay the next play"]]],
	["Finding songs", [["/", "Search"], ["1–9, 0", "Star filters"], ["C", "Next category"], ["P", "Songs in practice"], ["Tab", "Next sort"], ["Backspace", "Clear filters"]]],
	["Other screens", [["H", "Progress"], ["G", "Diagnose"], ["S", "Skins"], ["E", "Chart maker"], ["F2", "Calibrate"], ["F4", "Settings"], ["F3", "Performance overlay"], ["F11", "Fullscreen"]]]]


## All the keys: a sheet of paper on the dimmed wall, turned a little, with an ink band at its foot
func _draw_help() -> void:
	draw_rect(Rect2(Vector2.ZERO, _vp), Color(ink, 0.7))
	var sheet := Vector2(840.0, 470.0)
	var turn := -0.026
	UI.poster(self, _vp / 2.0, sheet, turn, stock)
	UI.text(self, "ALL THE KEYS", Vector2(40, 66), 34, ink, UI.BOLD)
	UI.text(self, "Everything also has a button. Hover one to see its key.", Vector2(40, 92), UI.SMALL, Color(ink, 0.6))
	var cw := (sheet.x - 60.0) / 3.0
	for g in HELP.size():
		var x := 40.0 + g * cw
		var y := 140.0
		UI.text(self, HELP[g][0].to_upper(), Vector2(x, y), UI.LABEL, Color(ink, 0.6), UI.CAPS)
		for row in HELP[g][1]:
			y += 31.0
			var nx := _key_cap(self, row[0], x, y, ink)
			UI.text(self, row[1], Vector2(nx - 1.0, y), UI.LABEL + 1, Color(ink, 0.8))
	var band := Rect2(UI.POSTER_RIM, sheet.y - UI.POSTER_RIM - 46.0, sheet.x - 2.0 * UI.POSTER_RIM, 46.0)
	UI.ink_band(self, band, ink)
	UI.text(self, "ANY KEY OR CLICK TO CLOSE", Vector2(sheet.x / 2.0, band.end.y - 17.0), UI.LABEL, paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	UI.poster_end(self)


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



# ---------- the list ----------

const LAMP_COL := [Color(0, 0, 0, 0), Color("#8d8fa8"), Color("#ff6b6b"), Color("#5be38a"), Color("#ffd34d"), Color("#fff1b8")]


func _draw_list_layer() -> void:
	_row_hits.clear()
	var top := _list_top()
	var bottom := _list_bottom()
	_wv.draw_set_transform(Vector2(-WV_X, -top))  # the list's code works in design coordinates
	var mid := top + (bottom - top) * SEL_AT
	var span := _rows_span()
	var hf := _heads_at(scroll)
	for i in range(span.x, span.y + 1):
		var d := float(i) - scroll
		var y := mid + d * ROW_H + clampf(d, -1.0, 1.0) * (SEL_H - ROW_H) / 2.0
		if not _hc.is_empty():  # room for the group headers above this row
			y += (_hc[i] - hf) * HEAD_H
		var k := 1.0 - clampf(absf(d), 0.0, 1.0)  # how much this row is "the" selection
		k = k * k * (3.0 - 2.0 * k)
		var edge := clampf(minf((y - top - 12.0) / 34.0, (bottom - y) / 40.0), 0.0, 1.0)  # gone before the clip would cut it
		var a := pow(clampf(1.0 - absf(d) / 9.0, 0.0, 1.0), 0.9) * edge
		if a <= 0.02:
			continue
		var x := LIST_X + 26.0 * (cos(clampf(d, -7.0, 7.0) * 0.2) - 1.0)  # the wheel: the rows far off lean away
		_draw_row(shown[i], i, x, y, k, a)
		if heads.has(i):
			_draw_head(heads[i], x - 14.0, y - lerpf(34.0, 56.0, k) / 2.0 - HEAD_H / 2.0, a)
	# the position marker at the left edge: drag it to run through the whole list
	if shown.size() > 1:
		var th := bottom - top
		var thumb := maxf(26.0, th * 9.0 / shown.size())
		_bar_rect = Rect2(10.0, top, 20.0, th)
		_row_hits.append([_bar_rect, "bar", 0])
		var hot: bool = _bar_drag or _hover == "bar:0"
		_wv.draw_line(Vector2(20.0, top), Vector2(20.0, bottom), Color(paper, 0.2 if hot else 0.1), 4.0 if hot else 2.0)
		var ty := top + (th - thumb) * clampf(scroll / float(shown.size() - 1), 0.0, 1.0)
		_wv.draw_line(Vector2(20.0, ty), Vector2(20.0, ty + thumb), Color(paper, 0.95 if hot else 0.6), 4.0 if hot else 2.0)
	_wv.draw_set_transform(Vector2.ZERO)


## One row: a slanted cover, title and artist, level and our rating. The selected one (k) is pushed right, its title
## bold and white, with a short slanted tab in its course colour at its left edge; the others stay dim.
func _draw_row(s: Dictionary, i: int, x: float, y: float, k: float, a: float) -> void:
	var c = _course_of(s)
	var lc := level_color(c.lv)
	var lamp := _lamp_of(s)
	var rx := x + SEL_SHIFT * k
	var th := lerpf(30.0, 38.0, k)
	var dim := lerpf(0.62, 1.0, k)
	if k < 0.5 and _hover == "row:%d" % i:
		dim = 0.9
	_row_hits.append([Rect2(rx - 26.0, y - 24.0, LIST_R - rx + 32.0, 48.0), "row", i])
	var pts := UI.slab_pts(rx, y - th / 2.0, rx + th, y + th / 2.0, 6.0)
	var cv = _cover_tex.get(s.dir)
	if cv:
		UI.cover_poly(_wv, pts, Rect2(rx, y - th / 2.0, th, th), cv[0], Color(1, 1, 1, a * dim))
	else:
		UI.fill(_wv, pts, Color(plate, a))
		UI.text(_wv, str(s.title).left(1).to_upper(), Vector2(rx + th / 2.0 + 2.0, y + th * 0.18), int(th * 0.5), Color(paper, 0.6 * a), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	if lamp > 0:
		UI.fill(_wv, UI.slab_pts(rx - 8.0, y - th / 2.0, rx - 5.0, y + th / 2.0, 3.0), Color(paper, a * (0.35 + 0.13 * lamp)))
	if k > 0.02:  # the ink tab
		UI.fill(_wv, UI.slab_pts(rx - 24.0, y - 17.0, rx - 17.0, y + 17.0, 6.0), Color(lc, k * a))
	var tx := rx + th + 16.0
	var w := LIST_R - tx - 56.0
	if k > 0.5:
		_text_hl(UI.fit(s.title, w, 16, UI.BOLD), Vector2(tx, y - 1.0), 16, Color(paper, a), lc, UI.BOLD)
	else:
		_text_hl(UI.fit(s.title, w, UI.SMALL), Vector2(tx, y - 1.0), UI.SMALL, Color(paper, 0.92 * a * dim), lc)
	_text_hl(UI.fit(s.get("sub", ""), w, UI.LABEL), Vector2(tx, y + 15.0), UI.LABEL, Color(grey, 0.85 * a * dim), lc)
	UI.text(_wv, str(int(c.lv)), Vector2(LIST_R, y - 1.0), UI.SMALL, Color(lc, a * dim), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	if c.has("rt"):
		UI.text(_wv, "◆ %.1f" % c.rt[0], Vector2(LIST_R, y + 15.0), UI.LABEL, Color(grey, 0.85 * a * dim), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	if practice.has(s.dir):
		_wv.draw_circle(Vector2(LIST_R - 34.0, y - 6.0), 2.5, Color(paper, a * dim), true, -1, true)


const HEAD_NAMES := {"title": "TITLE", "artist": "ARTIST", "series": "SERIES", "cat": "CATEGORY", "across": "MATCHES ACROSS FIELDS", "fuzzy": "CLOSE MATCHES"}


## A search group's header: what the words matched in (tracked capitals), the name that matched
## ("Azu♪"), and how many songs are under it.
func _draw_head(h: Dictionary, x: float, cy: float, a: float) -> void:
	var name: String = HEAD_NAMES[h.kind]
	if h.more:
		name = "OTHER " + ("ARTISTS" if h.kind == "artist" else "SERIES")
	UI.text(_wv, name, Vector2(x + 4.0, cy + 5.0), UI.LABEL, Color(grey, a), UI.CAPS)
	var tx := x + 4.0 + UI.tw(name, UI.LABEL, UI.CAPS) + 12.0
	var value := str(h.value)
	if value != "":
		UI.text(_wv, UI.fit(value, LIST_R - tx - 50.0, UI.SMALL, UI.BOLD), Vector2(tx, cy + 6.0), UI.SMALL, Color(paper, a), UI.BOLD)
	UI.text(_wv, str(h.count), Vector2(LIST_R, cy + 5.0), UI.LABEL, Color(grey, a), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	_wv.draw_line(Vector2(x + 4.0, cy + 15.0), Vector2(LIST_R, cy + 15.0), Color(paper, 0.12 * a), 1.0)


## text with the part that matched the search drawn in `hl`
func _text_hl(s: String, pos: Vector2, size: int, col: Color, hl: Color, f := UI.REG) -> void:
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
	UI.text(_wv, mid, Vector2(x, pos.y), size, Color(hl, col.a), f)
	x += UI.tw(mid, size, f)
	UI.text(_wv, s.substr(at + ln), Vector2(x, pos.y), size, col, f)


# ---------- the dock: the preview ----------

## the preview: bars that bounce on the chart's beat while it plays, the song's title, its time, and a pause / resume
## button (M does the same)
func _draw_dock() -> void:
	_hits_dk.clear()
	_pan_specs["dk"] = []
	var s = _selected()
	if s == null:
		return
	var x := DOCK_X
	var y := _dh - DOCK_GAP
	var live := _live()
	var beat := _beat()
	UI.fill(_dk, UI.slab_pts(x, y, x + DOCK_W, y + DOCK_H, 10.0), Color(plate, 0.9))
	var shape := [1.0, 0.52, 0.78, 0.4, 0.66]
	for i in shape.size():
		var bh := maxf(3.0, 20.0 * (0.22 + 0.78 * (beat if live else 0.0) * shape[i]))
		_dk.draw_rect(Rect2(x + 22.0 + i * 8.0, y + 16.0 - bh / 2.0, 4.5, bh), Color(_tint, 0.95 if live else 0.4))
	var t0 := x + 22.0 + shape.size() * 8.0 + 10.0
	_pan_text(_dk, "dk", s.title, Vector2(t0, y + 21.0), UI.SMALL, Color(paper, 0.95 if live else 0.62), x + DOCK_W - t0 - 120.0)
	var at := int(_preview_time(s))
	UI.text(_dk, "%d:%02d" % [at / 60, at % 60], Vector2(x + DOCK_W - 62.0, y + 21.0), UI.SMALL, Color(paper, 0.95 if live else 0.55), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	var hot: bool = _hover == "pause:0"
	UI.fill(_dk, UI.slab_pts(x + DOCK_W - 52.0, y + 6.0, x + DOCK_W - 24.0, y + 26.0, 4.0), Color(paper, 0.3 if hot else 0.16))
	if paused:
		UI.icon(_dk, "play", Vector2(x + DOCK_W - 36.0, y + 16.0), 11.0, paper)
	else:
		for i in 2:
			_dk.draw_rect(Rect2(x + DOCK_W - 42.0 + i * 7.0, y + 11.0, 3.4, 10.0), paper)
	_hits_dk.append([Rect2(x + DOCK_W - 56.0, y, 36.0, DOCK_H), "pause", 0])


## where the preview is in the song: the position it holds while it plays or is paused, its own
## preview point while it isn't
func _preview_time(s: Dictionary) -> float:
	if preview_id == int(s.id) and preview.stream != null:
		return clampf(preview.get_playback_position(), 0.0, maxf(0.0, preview.stream.get_length() - 2.0))
	var pv = s.get("pv")
	return maxf(0.0, float(pv) if pv != null else 0.0)


# ---------- the poster ----------

## 0..1, eased: how far something that changed with the song has got (see _xf_touch)
static func _ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 3.0)


## Something on the poster that changes with the song (a title, a lamp's name, the cover): remembers the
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
		_bump(0.5)
	return st


## text that crossfades (with a small slide, none for the hero: a glyph that large is drawn again at every new
## fraction of a pixel it is put at, 7 ms a time) when its string changes
func _xf_text(ci: CanvasItem, id: String, value: String, pos: Vector2, size: int, col: Color, f := UI.REG, align := HORIZONTAL_ALIGNMENT_LEFT, slide := 5.0) -> void:
	var st := _xf_touch(id, value)
	var k := _ease_out(st.t)
	if k >= 1.0:
		UI.text(ci, value, pos, size, col, f, align)
		return
	UI.text(ci, str(st.prev), pos + Vector2(0, -slide * k), size, Color(col, col.a * (1.0 - k)), f, align)
	UI.text(ci, value, pos + Vector2(0, slide * (1.0 - k)), size, Color(col, col.a * k), f, align)


## How the poster sets a title: it steps down from 52 px until it sits in two lines (a title that can't is 52 and its
## second line pans), the lines, and where everything under it falls: the paper's blocks (title, then courses and facts)
## are spread with equal gaps whether the title takes one line or two. Worked out once per title.
## `charts`: this song has .tkc charts of its own, whose row sits under the course columns and
## takes the height it needs from the space the title block was going to use
func _title_geometry(title: String, charts := false) -> Dictionary:
	var key := title + ("|t" if charts else "|f")
	var hit = _title_geo.get(key)
	if hit != null:
		return hit
	if _title_geo.size() > 300:
		_title_geo.clear()
	var wrap_w := POSTER_SIZE.x - 2.0 * MX
	var sz: int = STEP_DOWN[0]
	var lines := UI.wrap(title, wrap_w, sz, UI.BOLD)
	for trial_sz in STEP_DOWN:
		var trial := UI.wrap(title, wrap_w, trial_sz, UI.BOLD)
		var fits := trial.size() <= 2
		for t in trial:
			fits = fits and UI.tw(t, trial_sz, UI.BOLD) <= wrap_w
		if fits:
			sz = trial_sz
			lines = trial
			break
	if lines.is_empty():
		lines = [""]
	if lines.size() > 2:
		lines = [lines[0], " ".join(lines.slice(1))]
	var n := lines.size()
	var bt := POSTER_SIZE.y - UI.POSTER_RIM - BAND_H
	var group_h := 90.0 + 54.0 * (n - 1)  # the tag line's top to the artist line's foot
	var row := (TKC_H + 4.0) if charts else 0.0  # the song's own charts, under the course columns
	var gap := (bt - UI.BAND_LEAD - COVER_H - group_h - STATS_H - row) / 3.0
	var c0 := COVER_H + gap + 14.0  # the category line's baseline
	var last := c0 + 46.0 + 54.0 * (n - 1)  # the last title line's baseline
	var geo := {"sz": sz, "lines": lines, "n": n, "c0": c0, "last": last, "ty": last + 30.0 + gap}
	_title_geo[key] = geo
	return geo


## the level's colour as it eases (the course's colour on the slab)
func _course_colour() -> Color:
	return level_color(_d.lv)


## where the highlight stands between the course columns (0 = Easy .. 4 = Ura), as it slides
func _ladder_index() -> float:
	var sum := 0.0
	var at := 0.0
	for j in COURSES.size():
		var on: float = _ladder_on.get(COURSES[j], 0.0)
		sum += on
		at += on * j
	return at / sum if sum > 0.01 else float(COURSES.find(course))


## a song's cover in the polygon `pts` of the poster (or, without one, a plate); the crop sits in `r`
func _cover_art(info: Array, pts: PackedVector2Array, a: float) -> void:
	var cv = _cover_tex.get(info[0])
	if cv:
		UI.cover_poly(_pf, pts, Rect2(0.0, -15.0, 300.0, 300.0), cv[0], Color(1, 1, 1, a))
	else:
		UI.fill(_pf, pts, Color(plate, a))
		UI.text(_pf, info[1], Vector2(COVER_W / 2.0 - 14.0, COVER_H / 2.0 + 34.0), 100, Color(paper, 0.3 * a), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)


## A song's own charts (its .tkc files, G-006): one slip per chart, under its course columns or,
## for a song of charts only, in their place. Named as the chart's header says, in its kind's
## colour, with its level. A chart that failed its check is struck out (it is listed, and cannot
## be played); the one the poster shows is filled solid. Clicking one shows it, like a course.
func _draw_own_charts(s: Dictionary, y: float, x0: float, x1: float) -> void:
	var own: Array = s.get("tkc", [])
	var x := x0
	var drawn := 0
	for c in own:
		var label := str(c.name)
		var lv := str(roundi(c.lv)) if float(c.lv) >= 1.0 else "–"
		var w := UI.tw(label, 11, UI.CAPS) + UI.tw(lv, UI.SMALL, UI.NUM) + (30.0 if c.get("ok", true) else 38.0)
		if x + w > x1:
			UI.text(_pf, "+%d" % (own.size() - drawn), Vector2(x, y + 15.0), UI.LABEL, Color(ink, 0.6), UI.CAPS)
			return
		var ok: bool = c.get("ok", true)
		var col: Color = KIND_COLOUR.get(str(c.kind), KIND_GREY) if ok else KIND_GREY
		var on: bool = str(c.key) == _active_key(s)
		var hot: bool = _hover == "chip:" + str(c.key) and not on
		var pts := UI.slab_pts(x, y, x + w, y + TKC_H, 6.0)
		UI.fill(_pf, pts, (col if ok else KIND_GREY) if on else Color(col, (0.15 if ok else 0.08) + (0.08 if hot else 0.0)))
		UI.outline(_pf, pts, Color(col, 0.75 if ok else 0.45), 1.0)
		var tx := x + 9.0
		if not ok:  # a small cross: listed, and it cannot be played
			_pf.draw_line(Vector2(tx - 2.0, y + 7.0), Vector2(tx + 4.0, y + 15.0), Color(ink, 0.8), 1.5)
			_pf.draw_line(Vector2(tx + 4.0, y + 7.0), Vector2(tx - 2.0, y + 15.0), Color(ink, 0.8), 1.5)
			tx += 8.0
		UI.text(_pf, label, Vector2(tx, y + 15.0), 11, Color(ink, 1.0 if on else 0.85), UI.CAPS)
		UI.text(_pf, lv, Vector2(x + w - 9.0, y + 15.0), UI.SMALL, Color(ink, 1.0 if on else 0.8), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		_hits_pf.append([Rect2(x, y, w, TKC_H), "chip", str(c.key)])
		x += w + 6.0
		drawn += 1


## The poster's face, in the paper's own px (the node turns it): the cover cut on the shared slant, the level on its slab,
## the courses and facts, and the dark band along its foot with the radar, your runs and PLAY. What moves (the title,
## the density) is the live part's; the numbers ease, see _ease_stage.
func _draw_poster_face() -> void:
	_hits_pf.clear()
	var s = _selected()
	var c = _active(s) if s else null
	if c == null:
		return
	if _d.is_empty():
		_ease_stage(0.0, s)
	var pw := POSTER_SIZE.x
	var ph := POSTER_SIZE.y
	var cc := _course_colour()
	var slant := UI.SLANT
	UI.poster(_pf, POSTER_SIZE / 2.0, POSTER_SIZE, 0.0, stock)
	# 1. the cover in the poster's corner: a clean slanted cut; the next song's art fades in over the one before
	var cvp := UI.cut_panel_pts(Rect2(0.0, 0.0, COVER_W, COVER_H))
	var info := [s.dir, str(s.title).left(1).to_upper()]
	var cst := _xf_touch("cover", info)
	var ck := _ease_out(cst.t)
	if ck < 1.0:
		_cover_art(cst.prev, cvp, 1.0)
	_cover_art(info, cvp, ck)
	var mine: bool = c.get("tkc", false)  # a .tkc chart this song holds, not a TJA course column
	var ok: bool = c.get("ok", true)
	# 2. the slab: the difficulty's name and its level on its colour; its dots (ink-tinted course
	# colour, smooth, regular) clipped by its edges. A chart that failed its check says why where
	# its level would be: it keeps its place in the list, and cannot be played.
	var slab := UI.slant_pts(SLAB_X0, SLAB_X1, 0.0, COVER_H)
	UI.fill(_pf, slab, cc if ok else Color(KIND_GREY, 0.5))
	var sw := SLAB_X1 - SLAB_X0
	UI.halftone_in(_pf, slab, 14.0, 6.2, Vector3(-(SLAB_X0 - slant * COVER_H) / sw * 0.5 - 0.38, 0.5 / sw, 0.8 / COVER_H), Palette.ink_tinted(cc if ok else KIND_GREY))
	if ok:
		_xf_text(_pf, "level", str(int(c.lv)), Vector2(528.0, 216.0), UI.HERO, ink, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	else:
		UI.text(_pf, "CANNOT PLAY", Vector2(436.0, 96.0), UI.LABEL, Color(ink, 0.85), UI.CAPS)
		var why := UI.wrap(str(c.why), 200.0, UI.SMALL)
		for i in mini(why.size(), 5):
			UI.text(_pf, why[i], Vector2(436.0, 120.0 + i * 19.0), UI.SMALL, ink)
	var kind_str: String = str(c.get("kind", course)).to_upper()
	_xf_text(_pf, "course", kind_str, Vector2(442.0, 34.0), UI.LABEL, ink, UI.CAPS)
	if mine:
		var name_y: float = 78.0 if c.has("rt") else 58.0
		_xf_text(_pf, "chart_name", UI.fit(str(c.name), SLAB_X1 - SLAB_X0 - 26.0, UI.LABEL), Vector2(442.0, name_y), UI.LABEL, ink)
	if c.has("rt"):  # the diamond is drawn: a new string with that glyph in the numbers' face takes ~3 ms to set, and this one changes as it eases
		var rt := "%.1f" % _d.rt0
		_diamond(_pf, Vector2(444.0, 52.5), 4.0, ink)
		UI.text(_pf, rt, Vector2(454.0, 58.0), UI.SMALL, ink, UI.NUM)
		UI.text(_pf, "OUR RATING", Vector2(454.0 + UI.tw("0.0", UI.SMALL, UI.NUM) + 8.0, 58.0), UI.LABEL, Color(ink, 0.7), UI.CAPS)
	# 3. the courses and the facts, one row of columns under the title (which the live part sets)
	var mine_row: bool = not s.get("tkc", []).is_empty()
	var geo := _title_geometry(str(s.title), mine_row)
	var ty: float = geo.ty
	var idx := _ladder_index()
	var hx := MX + idx * COURSE_P  # the highlight slides to the course
	var cols: bool = not s.courses.is_empty()  # a .tkc-only song has no course columns
	if cols and _extra_of(s) == null:
		UI.fill(_pf, UI.slab_pts(hx - 6.0, ty, hx + COURSE_P - 14.0, ty + STATS_H, 8.0), cc)
	for j in (COURSES.size() if cols else 0):
		var name: String = COURSES[j]
		var cd = s.courses.get(name)
		var dl: Dictionary = _dl.get(name, {"lv": 1.0, "rt": 0.0, "avail": 0.0})
		var av: float = dl.avail  # 0..1: how much this song has this course
		var cx := MX + j * COURSE_P
		var col := Color(ink, lerpf(0.3, 1.0, av))
		if cd:
			_hits_pf.append([Rect2(cx - 6.0, ty, COURSE_P - 8.0, STATS_H), "chip", name])
			if _hover == "chip:" + name and absf(idx - j) > 0.5:
				UI.fill(_pf, UI.slab_pts(cx - 6.0, ty, cx + COURSE_P - 14.0, ty + STATS_H, 8.0), Color(ink, 0.07))
		UI.text(_pf, name.to_upper(), Vector2(cx + 4.0, ty + 16.0), UI.LABEL, col, UI.CAPS)
		if av < 0.98:
			UI.text(_pf, "—", Vector2(cx + 4.0, ty + 38.0), UI.SMALL, Color(ink, 0.3 * (1.0 - av)), UI.NUM)
		if av < 0.02:
			continue
		UI.text(_pf, str(roundi(dl.lv)), Vector2(cx + 4.0, ty + 38.0), UI.SMALL, Color(ink, av), UI.NUM)
		if dl.rt > 0.05:
			UI.text(_pf, "◆ %.1f" % dl.rt, Vector2(cx + 4.0, ty + 54.0), UI.LABEL, Color(ink, 0.6 * av), UI.CAPS)
	var fx0 := pw - MX - 3.0 * FACT_P + 8.0
	_pf.draw_line(Vector2(fx0 - 16.0, ty), Vector2(fx0 - 22.0, ty + STATS_H), Color(ink, 0.25), 1.0)
	# a .tkc chart's numbers come from its notes too (Library.chart_stats); only one whose body
	# cannot be read has none, and then what its notes would say is drawn as —, not as a zero
	var unknown: bool = int(c.get("n", 1)) < 0
	var len_s := roundi(_d.len)
	var bpm_text: String = str(roundi(_d.b0)) if roundi(_d.b0) == roundi(_d.b1) else "%d–%d" % [roundi(_d.b0), roundi(_d.b1)]
	var facts := [["LENGTH", "—" if unknown else "%d:%02d" % [len_s / 60, len_s % 60]],
		["BPM", "—" if unknown else bpm_text], ["NOTES", "—" if unknown else str(roundi(_d.n))]]
	for j in facts.size():
		var fx := fx0 + j * FACT_P
		UI.text(_pf, facts[j][0], Vector2(fx, ty + 16.0), UI.LABEL, Color(ink, 0.6), UI.CAPS)
		UI.text(_pf, facts[j][1], Vector2(fx, ty + 38.0), UI.SMALL, ink, UI.NUM)
	_draw_own_charts(s, (ty + STATS_H + 4.0) if cols else (ty + (STATS_H - TKC_H) / 2.0), MX, pw - MX)
	# 4. the band: ink dots grow into it, then the density and PLAY on the left (the density is live), the radar, your runs
	var bt := ph - UI.POSTER_RIM - BAND_H
	UI.ink_band(_pf, Rect2(UI.POSTER_RIM, bt, pw - 2.0 * UI.POSTER_RIM, BAND_H), ink)
	# a .tkc chart's rating comes from its notes now (Library.chart_stats), so its radar is drawn
	# like a course's; one whose body cannot be read has none, and says so
	_radar(_pf, Vector2(436.0, bt + BAND_H / 2.0), 30.0, not c.get("tkc", false) or c.has("rt"))
	_draw_runs(Vector2(548.0, bt + 22.0), 150.0, s)
	_draw_play(Vector2(MX, bt + BAND_H - 14.0 - 44.0), cc, ok)
	var stamp := _stamp_word(c)
	if stamp != "":
		UI.source_stamp(_pf, STAMP_POS, STAMP_TURN, stamp, ink)
	UI.poster_end(_pf)


## a small diamond (our rating's mark) of half-size `r` centred at c
func _diamond(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	UI.fill(ci, PackedVector2Array([c + Vector2(0.0, -r), c + Vector2(r, 0.0), c + Vector2(0.0, r), c + Vector2(-r, 0.0)]), col)


## a small triangle pointing left (dir -1) or right (1) at c: the "more this way" mark of the group chips (drawn, as
## the glyph is slow to set in a string that changes)
func _tri(ci: CanvasItem, c: Vector2, dir: float, col: Color) -> void:
	UI.fill(ci, PackedVector2Array([c + Vector2(4.0 * dir, 0.0), c + Vector2(-3.0 * dir, -4.0), c + Vector2(-3.0 * dir, 4.0)]), col)


## the difficulty radar: rings, spokes, the shape (the eased ratings, so it turns as the course changes), a label and
## its value at each corner
func _radar(ci: CanvasItem, c: Vector2, rad: float, known := true) -> void:
	var n := 6
	var vals := [_d.rt1, _d.rt2, _d.rt3, _d.rt4, _d.rt5, _d.rt6]
	for k in [0.5, 1.0]:
		var ring := PackedVector2Array()
		for i in n:
			var ang := -PI / 2.0 + TAU * i / n
			ring.append(c + Vector2(cos(ang), sin(ang)) * rad * k)
		UI.outline(ci, ring, Color(grey, 0.5 if k == 1.0 else 0.25), 1.0)
	if not known:  # a .tkc chart: our rating is not made from a header, so there is none to draw
		for i in n:
			var ang := -PI / 2.0 + TAU * i / n
			ci.draw_line(c, c + Vector2(cos(ang), sin(ang)) * rad, Color(grey, 0.25), 1.0)
		UI.text(ci, "NO RATING", c + Vector2(0.0, 3.0), UI.LABEL, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var shp := PackedVector2Array()
	for i in n:
		var ang := -PI / 2.0 + TAU * i / n
		var dir := Vector2(cos(ang), sin(ang))
		ci.draw_line(c, c + dir * rad, Color(grey, 0.25), 1.0)
		shp.append(c + dir * rad * clampf(float(vals[i]) / 10.0, 0.08, 1.0))
	UI.fill(ci, shp, Color(_tint, 0.55))
	UI.outline(ci, shp, _tint.lightened(0.2) if _tint.get_luminance() < 0.6 else _tint.darkened(0.3), 1.6)
	for i in n:
		var ang := -PI / 2.0 + TAU * i / n
		var dir := Vector2(cos(ang), sin(ang))
		var lp := c + dir * (rad + 8.0)
		var label := "%s %.1f" % [RADAR_LABELS[i], float(vals[i])]
		var w := UI.tw(label, UI.LABEL, UI.CAPS)
		var lx := lp.x - w / 2.0 + dir.x * (w / 2.0 + 2.0)
		var ly := lp.y + 4.0 + dir.y * 6.0
		UI.text(ci, RADAR_LABELS[i], Vector2(lx, ly), UI.LABEL, grey, UI.CAPS)
		UI.text(ci, "%.1f" % float(vals[i]), Vector2(lx + UI.tw(RADAR_LABELS[i] + " ", UI.LABEL, UI.CAPS), ly), UI.LABEL, paper, UI.CAPS)


## your runs on this chart, `w` wide: the lamp, best, GOOD, runs and last, the sparkline and the H key; a click (or H)
## opens Progress
func _draw_runs(at: Vector2, w: float, s: Dictionary) -> void:
	var hs: Dictionary = _hist.get(_hist_key(s), {})
	var hot: bool = _hover == "history:0"
	var area := Rect2(at.x - 14.0, at.y - 20.0, w + 22.0, 112.0)
	_hits_pf.append([area, "history", 0])
	if hot:
		UI.fill(_pf, UI.slab_pts(area.position.x, area.position.y, area.end.x, area.end.y, 8.0), Color(paper, 0.08))
	UI.fill(_pf, UI.slab_pts(at.x - 8.0, at.y - 12.0, at.x - 4.0, at.y + 4.0, 3.0), Color(paper, 0.9))
	var lamp := int(hs.get("lamp", 0))
	_xf_text(_pf, "lamp", History.LAMP_NAMES[lamp], at + Vector2(4.0, 0.0), UI.LABEL, paper, UI.CAPS)
	if hs.is_empty():
		UI.text(_pf, "PLAY IT ONCE", at + Vector2(0.0, 22.0), UI.SMALL, Color(paper, 0.8))
	else:
		var best := UI.grouped(roundi(_d.best)) if _d.best >= 0.5 else "–"
		UI.text(_pf, "BEST %s" % best, at + Vector2(0.0, 22.0), UI.SMALL, paper)
		UI.text(_pf, "%.1f%% GOOD" % _d.acc if _d.acc >= 0.05 else "– GOOD", at + Vector2(0.0, 40.0), UI.LABEL, grey, UI.CAPS)
		UI.text(_pf, "%d RUN%s  ·  %s" % [hs.runs, "" if hs.runs == 1 else "S", UI.stamp(hs.last).to_upper()], at + Vector2(0.0, 56.0), UI.LABEL, grey, UI.CAPS)
		var recent: Array = hs.get("recent", [])
		if not recent.is_empty():
			UI.spark(_pf, Rect2(at.x, at.y + 66.0, w - 34.0, 18.0), recent.slice(maxi(0, recent.size() - 10)), _tint.lightened(0.2), 40.0, 100.0)
	_key_cap(_pf, "H", at.x + w - 24.0, at.y + 84.0, paper)


## PLAY (a slanted button with the F J keys) and the practice speed beside it: - value +.
## `on` false is a chart that failed its check: the button is drawn flat and takes no click.
func _draw_play(at: Vector2, cc: Color, on := true) -> void:
	var pw := 134.0
	var hot: bool = _hover == "play:0" and on
	UI.fill(_pf, UI.slab_pts(at.x, at.y, at.x + pw, at.y + 44.0, 12.0), (cc if hot else paper) if on else Color(paper, 0.22))
	UI.icon(_pf, "play", at + Vector2(28.0, 22.0), 15.0, Color(ink, 1.0 if on else 0.45))
	UI.text(_pf, "PLAY", at + Vector2(44.0, 27.0), UI.SMALL, Color(ink, 1.0 if on else 0.45), UI.CAPS)
	if not on:
		return
	var kx := _key_cap(_pf, "F", at.x + 86.0, at.y + 29.0, ink)
	_key_cap(_pf, "J", kx - 4.0, at.y + 29.0, ink)
	_hits_pf.append([Rect2(at.x - 2.0, at.y - 2.0, pw + 8.0, 48.0), "play", 0])
	# practice speed: its own box with a label; the wheel over it changes it, a click on the value types one
	var sx := at.x + pw + 12.0
	var bw := 120.0
	var fresh := Time.get_ticks_msec() / 1000.0 - speed_at < 1.2
	var off := not is_equal_approx(speed, 1.0)
	var hot_box: bool = _hover.begins_with("speed:")
	UI.fill(_pf, UI.slab_pts(sx, at.y, sx + bw, at.y + 44.0, 12.0), Color(paper, 0.18 if hot_box else 0.09))
	if off:  # not the song's own speed: the box says so in the course colour
		UI.outline(_pf, UI.slab_pts(sx, at.y, sx + bw, at.y + 44.0, 12.0), Color(cc, 0.8), 1.5)
	for spec in [[-1, 10.0, "minus"], [1, bw - 34.0, "plus"]]:
		var bx: float = sx + spec[1]
		var shot: bool = _hover == "speed:%d" % spec[0]
		UI.fill(_pf, UI.slab_pts(bx, at.y + 11.0, bx + 22.0, at.y + 33.0, 4.0), Color(paper, 0.32 if shot else 0.14))
		UI.icon(_pf, spec[2], Vector2(bx + 13.0, at.y + 22.0), 11.0, paper)
		_hits_pf.append([Rect2(bx - 3.0, at.y + 4.0, 28.0, 36.0), "speed", spec[0]])
	# the pitch: two buttons side by side, the one in use lit. Note + up-down arrow: the pitch moves with
	# the speed; note + lock: the pitch stays (tempo only)
	var keep: bool = Settings.get_v("keep_pitch")
	for spec in [[3, "pitch", false], [4, "pitch_keep", true]]:
		var px: float = sx + bw / 2.0 + (-27.0 if spec[0] == 3 else 3.0)
		var r := Rect2(px, at.y + 2.0, 24.0, 14.0)
		var lit: bool = keep == spec[2]
		var hov: bool = _hover == "speed:%d" % spec[0]
		_pf.draw_rect(r, Color(paper, 0.9) if lit else Color(paper, 0.22 if hov else 0.08))
		UI.icon(_pf, spec[1], r.get_center(), 11.0, ink if lit else Color(paper, 0.85))
		_hits_pf.append([r.grow(2.0), "speed", spec[0]])
	_speed_rect = Rect2(sx + 36.0, at.y + 17.0, bw - 72.0, 25.0)
	_hits_pf.append([_speed_rect, "speed", 0])
	_hits_pf.append([Rect2(sx - 4.0, at.y - 4.0, bw + 8.0, 52.0), "speed", 2])  # the whole box, for the wheel
	UI.text(_pf, "%s×" % ("%.2f" % speed).trim_suffix("0"), Vector2(sx + bw / 2.0, at.y + 36.0), 18, cc if off or fresh else paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	# AUTO: the next play hits every note itself (no score kept); lit in the course colour while on
	var ar := Rect2(sx + bw + 8.0, at.y, 40.0, 44.0)
	var ahot: bool = _hover == "auto:0"
	_pf.draw_rect(ar, cc if autoplay else Color(paper, 0.2 if ahot else 0.09))
	UI.icon(_pf, "play", Vector2(ar.get_center().x - 5.0, at.y + 15.0), 9.0, ink if autoplay else paper)
	UI.icon(_pf, "play", Vector2(ar.get_center().x + 4.0, at.y + 15.0), 9.0, ink if autoplay else paper)
	UI.text(_pf, "AUTO", Vector2(ar.get_center().x, at.y + 35.0), 9, ink if autoplay else Color(paper, 0.85), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_hits_pf.append([ar, "auto", 0])
	# PRACTICE: over SPEED and AUTO, after the density: the practice page, to pick a part to play
	var pr := Rect2(MX + DENS_W + 10.0, at.y - BAND_H + 58.0 + 14.0, 296.0 - DENS_W - 10.0, 32.0)
	var phot: bool = _hover == "practice_pg:0"
	_pf.draw_rect(pr, paper if phot else Color(paper, 0.14))
	UI.text(_pf, "PRACTICE", pr.get_center() + Vector2(0.0, 5.0), UI.LABEL, ink if phot else paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	_hits_pf.append([pr, "practice_pg", 0])


## The poster's live part: the title block (a line that doesn't fit pans), the density with the preview's playhead
## (a click on it seeks), and PLAY's pulse on the beat. Panning lines, see _pan_text.
func _draw_poster_live() -> void:
	_hits_pd.clear()
	_pan_specs["pd"] = []
	var s = _selected()
	var c = _active(s) if s else null
	if c == null:
		return
	if _d.is_empty():
		_ease_stage(0.0, s)
	var cc := _course_colour()
	var ok: bool = c.get("ok", true)
	var mine_row: bool = not s.get("tkc", []).is_empty()  # the poster gives its charts a row: the title sits higher
	# the title block: the old song's fades out as the new one comes in
	var tb := _xf_touch("title", [str(s.title), str(s.get("cat", "")), str(s.get("sub", ""))])
	var tk := _ease_out(tb.t)
	if tk < 1.0:
		_title_block(tb.prev, 1.0 - tk, 0.0, mine_row)
	_title_block(tb.cur, tk, _d.prac, mine_row)
	# the density over the song: bars as tall as the notes a second (0..14), played part in the course colour
	var bt := POSTER_SIZE.y - UI.POSTER_RIM - BAND_H
	var dr := Rect2(MX, bt + 14.0, DENS_W, DENS_H)
	var prog := _progress(s)
	var n := _d_sky.size()
	if n > 1:
		var bw := dr.size.x / n
		var unplayed := Color(paper, 0.4)
		for i in n:
			var bh := maxf(2.0, dr.size.y * clampf(_d_sky[i] / 14.0, 0.0, 1.0))
			var played: bool = prog < 0.0 or (i + 0.5) / n <= prog
			_pd.draw_rect(Rect2(dr.position.x + i * bw + 0.5, dr.end.y - bh, bw - 1.5, bh), cc if played else unplayed)
	_pd.draw_line(Vector2(dr.position.x, dr.end.y + 0.5), Vector2(dr.end.x, dr.end.y + 0.5), Color(paper, 0.5), 1.0)
	if prog >= 0.0:
		var px := dr.position.x + dr.size.x * prog
		_pd.draw_line(Vector2(px, dr.position.y - 4.0), Vector2(px, dr.end.y + 4.0), paper, 2.0)
	_hits_pd.append([dr.grow_individual(0.0, 8.0, 0.0, 8.0), "seek", 0])
	if _hover == "seek:0" and int(c.len) > 0:  # where a click would land (nothing to map without a length)
		var hx: float = clampf((_poster_xf.affine_inverse() * _mouse).x, dr.position.x, dr.end.x)
		_pd.draw_line(Vector2(hx, dr.position.y - 2.0), Vector2(hx, dr.end.y), Color(paper, 0.6), 1.0)
		var hs_t := int((hx - dr.position.x) / dr.size.x * float(c.len))
		UI.text(_pd, "%d:%02d" % [hs_t / 60, hs_t % 60], Vector2(hx, dr.position.y - 8.0), UI.LABEL, paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	# PLAY pulses on the beat
	var beat := _beat()
	if beat > 0.03 and _live() and ok:
		var g := 4.0 * beat
		var py := bt + BAND_H - 14.0 - 44.0
		UI.outline(_pd, UI.slab_pts(MX - g, py - g, MX + 146.0 + g, py + 44.0 + g, 12.0), Color(paper, 0.55 * beat), 1.5)


## the category line (and the IN PRACTICE tag), the title in one or two lines at the size it was fitted to, the artist
func _title_block(info: Array, a: float, prac: float, charts := false) -> void:
	var geo := _title_geometry(info[0], charts)
	var wrap_w := POSTER_SIZE.x - 2.0 * MX
	var c0: float = geo.c0
	var cat_s := UI.fit(str(info[1]).to_upper(), 400.0, UI.LABEL, UI.CAPS)
	UI.text(_pd, cat_s, Vector2(MX, c0), UI.LABEL, Color(ink, 0.6 * a), UI.CAPS)
	if prac > 0.02:
		var gx := MX + UI.tw(cat_s, UI.LABEL, UI.CAPS) + 16.0
		UI.fill(_pd, UI.slab_pts(gx, c0 - 14.0, gx + 98.0, c0 + 4.0, 6.0), Color(ink, a * prac))
		UI.text(_pd, "IN PRACTICE", Vector2(gx + 52.0, c0 - 1.0), UI.LABEL, Color(paper, a * prac), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	var by := c0 + 46.0
	for i in geo.n:
		_pan_text(_pd, "pd", geo.lines[i], Vector2(MX, by), geo.sz, Color(ink, a), wrap_w, UI.BOLD)
		by += 54.0
	_pan_text(_pd, "pd", str(info[2]), Vector2(MX + 2.0, by - 54.0 + 26.0), UI.SMALL, Color(ink, 0.7 * a), wrap_w)


## a click on the density bar: the preview jumps there (x in the poster's own px)
func _seek(x: float) -> void:
	var s = _selected()
	if s == null or not preview.playing or preview_id != int(s.id):
		return
	var c = _active(s)
	if c == null or c.len <= 0:
		return  # no length to map a click onto (a chart whose notes cannot be read)
	var pos := clampf((x - MX) / DENS_W, 0.0, 1.0) * float(c.len)
	var top: float = maxf(0.0, preview.stream.get_length() - 2.0)
	preview_start = minf(pos, top)
	_looping = false
	preview.play(preview_start)


## Ease what the poster shows toward the selected chart's numbers. Another song glides too (its lines and cover fade),
## and so does another course of the same song, so two courses can be compared by eye. True while anything is still
## on its way: the poster draws every frame until then, and not after.
func _ease_stage(delta: float, s) -> bool:
	if s == null:
		return false
	var c = _active(s)
	if c == null:
		return false
	var moved := false
	var snap := _d.is_empty()  # the first time only: every later change (song or course) glides
	var k := 1.0 if snap else 1.0 - exp(-delta * 10.0)
	var hs: Dictionary = _hist.get(_hist_key(s), {})
	var target := {"n": float(c.n), "b0": float(c.bpm[0]), "b1": float(c.bpm[1]), "avg": float(c.avg), "pk": float(c.pk), "st": float(c.st),
		"len": float(c.len), "lv": float(c.lv), "best": float(hs.get("best", 0)), "acc": float(hs.get("acc", 0.0)),
		"prac": 1.0 if practice.has(s.dir) else 0.0}
	var rt: Array = c.rt if c.has("rt") else [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for i in 7:
		target["rt%d" % i] = float(rt[i])
	for key in target:
		var to: float = target[key]
		var now_v: float = to if snap or not _d.has(key) else lerpf(_d[key], to, k)
		if absf(now_v - to) <= 0.002 * maxf(1.0, absf(to)):  # close enough: land on it, or it would never stop
			now_v = to
		elif delta > 0.0:
			moved = true
		_d[key] = now_v
	var sky: String = c.get("sky", "")
	var resized := _d_sky.size() != sky.length()
	if resized:
		_d_sky.resize(sky.length())
	for i in sky.length():
		var v := SKY_CHARS.find(sky[i]) / 2.0
		var nv: float = v if snap or resized else lerpf(_d_sky[i], v, k)
		if absf(nv - v) <= 0.01:
			nv = v
		elif delta > 0.0:
			moved = true
		_d_sky[i] = nv
	for name in COURSES:
		var on := 1.0 if name == course and not c.get("tkc", false) else 0.0
		var lit: float = on if snap or not _ladder_on.has(name) else lerpf(_ladder_on[name], on, k)
		if absf(lit - on) <= 0.005:
			lit = on
		elif delta > 0.0:
			moved = true
		_ladder_on[name] = lit
		# the courses' columns: level and rating glide; a course the song lacks fades away
		var cc = s.courses.get(name)
		var dl: Dictionary = _dl.get_or_add(name, {"lv": 1.0, "rt": 0.0, "avail": 0.0})
		var av := 1.0 if cc else 0.0
		dl.avail = av if snap else lerpf(dl.avail, av, k)
		if absf(dl.avail - av) <= 0.01:
			dl.avail = av
		elif delta > 0.0:
			moved = true
		if cc:
			var fresh: bool = snap or dl.avail < 0.08  # coming back from nothing: no counting up from a stale number
			var t_rt: float = float(cc.rt[0]) if cc.has("rt") else 0.0
			var t_lv := float(cc.lv)
			dl.lv = t_lv if fresh else lerpf(dl.lv, t_lv, k)
			dl.rt = t_rt if fresh else lerpf(dl.rt, t_rt, k)
			if absf(dl.lv - t_lv) <= 0.01:
				dl.lv = t_lv
			elif delta > 0.0:
				moved = true
			if absf(dl.rt - t_rt) <= 0.01:
				dl.rt = t_rt
			elif delta > 0.0:
				moved = true
	return moved


## lamps and the runs card: a run was saved, or the key layout changed (each layout has its own scores)
func _refresh_hist() -> void:
	var l := Settings.layout()
	if History.version != _hist_v or l != _hist_layout:
		_hist = History.chart_stats(l)
		_hist_v = History.version
		_hist_layout = l
		_bump(1.0)


## the cover of a song as [texture, blur, tint], or null if it has none or hasn't loaded yet (the player and the run page show it too)
func cover_for(dir: String) -> Variant:
	return _cover(dir)  # starts loading it if it isn't yet


## select a song if the current list has it, leaving the filters alone
func select_if_shown(dir: String) -> void:
	for i in shown.size():
		if shown[i].dir == dir:
			if i != sel:
				sel = i
				scroll = sel
				_selected_changed()
			return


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


## normalised form of a string, remembered (rows ask every frame)
func _norm_of(s: String) -> String:
	var n = _norm_cache.get(s)
	if n == null:
		if _norm_cache.size() > 2500:
			_norm_cache.clear()
		n = SongSearch.norm(s)
		_norm_cache[s] = n
	return n



## [texture, blur] for a song's cover; null while it loads (on a worker, so scrolling past a
## new cover never stalls a frame) and for a song without one
func _cover(dir: String) -> Variant:
	if not covers.has(dir):
		return null
	if _cover_tex.has(dir):
		_cover_used[dir] = Time.get_ticks_msec()
		return _cover_tex[dir]
	if _ctasks.has(dir) or _ctasks.size() >= COVER_INFLIGHT:
		return null  # already loading / the cap: a cover still on screen asks again next frame (see _want_covers)
	var path: String = covers[dir]
	var mtime := FileAccess.get_modified_time(path)
	if _cover_bad.get(dir, -1) == mtime:
		return null  # failed to load before and the file hasn't changed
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
	_cover_v += 1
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


## The colours a cover is made of, for the page swipe's dots: [[colour, share], ...], ranked by how much
## of the cover each takes (every pixel counts once), biggest first, the shares adding up to 1. A pixel
## falls in one of 12 hue bins, or, when it has little colour, one of 4 neutral bins (black, dark grey,
## grey, light); each bin's colour is the mean of its pixels, as they are in the cover. Bins under 3% of
## the cover are left out and the rest share their room; at most 8 are kept.
static func _palette_of(img: Image, tint: Color) -> Array:
	const N := 32
	const HUES := 12
	var small := img.duplicate()
	small.resize(N, N, Image.INTERPOLATE_BILINEAR)
	var count := PackedFloat32Array()
	var sum: Array = []  # each bin's summed colour (r, g, b)
	count.resize(HUES + 4)
	for k in HUES + 4:
		sum.append(Vector3.ZERO)
	for y in N:
		for x in N:
			var px: Color = small.get_pixel(x, y)
			var k: int
			if px.v < 0.15:
				k = HUES  # black
			elif px.s < 0.2:
				k = HUES + 1 + mini(int((px.v - 0.15) / 0.85 * 3.0), 2)  # dark grey, grey, light
			else:
				k = mini(int(px.h * HUES + 0.5) % HUES, HUES - 1)  # bins centred on red, orange, yellow...
			count[k] += 1.0
			sum[k] += Vector3(px.r, px.g, px.b)
	var out: Array = []
	for k in HUES + 4:
		if count[k] >= N * N * 0.03:
			var c: Vector3 = sum[k] / count[k]
			out.append([Color(c.x, c.y, c.z), count[k]])
	out.sort_custom(func(a, b): return a[1] > b[1])
	out = out.slice(0, 8)
	var kept := 0.0
	for o in out:
		kept += o[1]
	for o in out:
		o[1] /= kept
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
