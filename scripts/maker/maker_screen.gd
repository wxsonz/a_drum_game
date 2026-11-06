class_name MakerScreen
extends Control
## The chart maker: open a chart, set its timing by ear, see it on the canvas of 8-bar rows, place
## notes with the pattern brush, play the song with a moving playhead, save.
##
##   open(song or null)      the chooser: the song's charts and "new chart", or "from an audio file"
##   begin(session)          straight into a chart (what a pick does; the probes use it)
##
## The frame every mode hangs in (MakerTop): the paper header band with the song's skewed title
## slab and the mode bar (TIMING F1 · NOTES F2 · SECTIONS F3 · BLUEPRINT F4, TAB cycles), then the
## mode line with the mode's name, its hint and the transport at its right end, then the content
## (the side panel and the rows), and the whole-song strip at the foot (MakerStrip).
##
## The modes are MakerModes': today's tools sorted into the four, one at a time. TIMING has the
## tempo, the offset, TAP, the metro and set-bar-1; NOTES the brush, the radial, the rolls, the
## snaps, the zoom, select and copy/paste, the speed graph under each row and the blueprint
## shelves; SECTIONS the bar things (meter, barline, sections, go-go); BLUEPRINT its page. The mode
## is kept per chart (MakerSession.maker_mode), Tab cycles, Shift+Tab goes back, F1..F4 jump. The
## view, the snap and the selection stay where they are across a switch, and the undo history is
## one history across every mode.
##
## Every change to the chart is a TkcEdit command (so Ctrl+Z / Ctrl+Y); the screen only reads the
## doc and tells the model what to do (MakerHand does the notes).
##
## Keys: Space play from the bar under the mouse / pause (Shift+Space: carry on from the pause)
## 1-8 snap (1/1 1/2 1/3 1/4 1/6 1/8 1/12 1/16) · Tab / Shift+Tab / F1-F4 the modes
## wheel scrolls rows, Ctrl+wheel the snap
## T tap tempo, Enter applies it at 1:0 · M metronome · Left/Right nudge the offset 1 ms (Shift 10 ms)
## Shift+B set bar 1 at the playhead · Ctrl+Z / Ctrl+Y undo / redo · Ctrl+S save
## G the chart's files (the menu: export / import) · P test play in the real player, from the bar
## under the mouse (Esc there comes back here) · V the preview strip: the real lane at the cursor,
## or the song's time while it plays (no test play needed) · A autoplay, for a test play · Esc leave
## Up/Down/PageUp/PageDown/Home/End scroll the rows.
## The brush (TIMING and NOTES): click places it (Shift: every note big) · hold Q the radial
## (wheel: rings, P pins, Esc cancels) · / type a brush · F swaps don and ka · R then drag a roll
## (Shift: big) · B then drag a balloon (then type its hits) · right click deletes · Shift+drag
## selects, Delete removes, Ctrl+C and Ctrl+V copy and paste at the cursor · Alt+wheel (or - and =)
## the zoom of every row at once (1x .. 8x), Shift+wheel or a drag on a ruler pans all rows
## together; it follows the playhead.
## Blueprints (NOTES): the shelves at the right (SONG: this chart's, GLOBAL: the editor folder's).
## Drag one onto the rows (the notes show as a ghost at the snapped place; drop = a linked use,
## Alt = plain written notes); drag selected notes onto SONG (a blueprint, the notes become a use)
## or GLOBAL (a .tkb file, asks a name); drag a SONG entry onto GLOBAL to save it. A drag on a use's
## name tape moves it. Right click on a use: edit it here (BLUEPRINT mode, its own card), edit it in
## place (today's way: Esc / Enter to finish), unlink, remove, select all its uses, rename.

signal done  ## leave the maker (main.gd shows the song list again)
signal saved(dir: String)  ## a chart was written into this song folder (the browser can look again)
signal test_play(dir: String, path: String, bar: int, speed: float, autoplay: bool)  ## main.gd runs it

const SIDE_W := 196.0
const SHELF_W := 188.0  ## the blueprint shelves at the canvas's right
const CONTENT_Y := 120.0  ## the content's top (the header and the mode line are above it)
const NUDGE_REST := 0.5  ## s without a nudge, and the burst of nudges is one undo step
const CARD_LIFE := 4.5  ## s the tap card stays after the last tap
const TOAST_LIFE := 3.2
const AUTOSAVE_S := 60.0  ## s between two autosaves while the chart has unsaved edits
const DRIFT_H := 54.0  ## the band under the rows for the DRIFT helper's strip, px
const DRIFT_DEBOUNCE := 0.25  ## s a timing edit waits for quiet before the drift strip measures again
const DRIFT_DOT_PX := 3.0  ## px between the drift strip's dots: closer than this they are one dot
const SPEEDS := {25: 0.25, 50: 0.5, 75: 0.75, 100: 1.0}

## What the menu (G, or MENU on the bar) offers: [id, label, what it does], in this order.
const MENU := [
	["tja_one", "EXPORT TJA — this chart", "as it is now, edits and all"],
	["tja_song", "EXPORT TJA — every chart of the song", "one .tja, a course per chart"],
	["osu_one", "EXPORT .OSU — this chart", "osu!taiko, mode 1"],
	["osz", "EXPORT .OSZ — every chart + the audio", "a zip osu! opens"],
	["imp_tja", "IMPORT TJA — one course", "a branched chart: the branch too"],
	["imp_osu", "IMPORT .OSU / .OSZ — one difficulty", "its audio comes along"],
]
const BRANCH_WORD := {"M": "MASTER", "E": "EXPERT", "N": "NORMAL"}  ## a TJA branch's name

var session: MakerSession
var mode := "none"  ## "choose", "edit" or "none"
var mode_name := "timing"  ## the maker mode in hand (MakerModes.ORDER): kept per chart
var snap := 4
var hero := Color.WHITE
var audio: MakerAudio
var wave: MakerWave  ## TIMING's whole-song PCM (the bridge's TaikoAudio), off the frame
var grid: MakerGrid
var tap := MakerTap.new()
var brush := MakerBrush.new()
var hand: MakerHand  ## the notes' commands, for the chart in hand
var radial: MakerRadial
var side: MakerSide
var chooser: MakerChooser
var top: MakerTop
var canvas: MakerCanvas
var sections: MakerSections
var strip: MakerStrip
var preview: MakerPreview  ## the real lane in a strip (V): the chart at the cursor, or while playing
var shelf: MakerShelf  ## SONG and GLOBAL blueprints
var bp: MakerBp  ## the blueprint commands, for the chart in hand
var page: MakerBpPage  ## BLUEPRINT mode's page (one pattern alone)
var drag_layer: MakerLayer  ## what is carried, near the pointer
var dialog: MakerDialog
var menu: MakerMenu
var field: LineEdit
var toasts: MakerLayer
var cost_us := 0  ## time in _process (all of it), for the frame-cost probe
var frames := 0

var autoplay := false  ## A: a test play hits every note itself (it is never an autoplay run)
var _menu_what := ""  ## what the open menu answers: "main", "course", "branch", "osu"
var _pick_cb := Callable()  ## what the file dialog's next answer goes to
var _imp := {}  ## the import in hand: {path, courses} or {path, items}
var _ask := {}  ## the autosave question, waiting for the dialog: {session, auto}
var _autosave_t := 0.0  ## s since the last autosave check

var _song = null  ## the song entry the chooser was opened for, or null
var _file_dialog: FileDialog
var _field_id := ""  ## the value being typed in `field`: "bpm", "offset" or "name"
var _seen_rev := -1
var _nudging := false
var _nudge_t := 0.0
var _toast := ""
var _toast_t := 0.0
var toast_rect := Rect2()  ## where the toast was last drawn (the probe reads it)
var _saved_at := ""
var _save_err := false
var _follow_row := -1
var _shown_t := -1e9
var _clock_ms := 0
var _card_on := false
var _hits_at := TkcPos.NONE  ## the balloon whose hits are being typed
var _hits_end := TkcPos.NONE  ## ... and where the balloon being typed ends
var carry := {}  ## what is dragged: {src: "song" | "global" | "selection" | "use", name, notes, tint, ...}; empty for nothing
var _bp_ctx := {}  ## what an open blueprint menu, question or name field is about
var _sug := {}  ## the SUGGEST helper's answer for this chart ({bpm, offset_s, ...}), {} for none
var _sug_span := {}  ## the span it measured: {t0, t1, pos, bpm, label, from}
var _sug_why := ""  ## why SUGGEST refused, for the panel
var _drift_piece: Control = null  ## worker-2's DRIFT strip (maker_drift.gd's view) under the rows
var _drift_cost_us := 0  ## what the last drift measurement and repaint cost, us
var _drift_sig := ""  ## the timing facts the strip was last measured from (see _drift_sig_text)
var _drift_due := false  ## a measure is owed: the edit settled, the debounce is running
var _drift_t := 0.0  ## s left of it
var drift_runs := 0  ## measures since the maker opened (the probe's count of them)
var click: MakerClick  ## TIMING's own metronome at a slow speed (worker-2's MakerClick)
var _click_on := false  ## the slow click is sounding (its beat list is rebuilt when it starts)


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	audio = MakerAudio.new()
	add_child(audio)
	audio.ended.connect(_on_ended)
	click = MakerClick.new()  # TIMING's own click, in the slowed song's own time
	add_child(click)
	wave = MakerWave.new()
	top = MakerTop.new()
	top.act.connect(_on_top)
	add_child(top)
	canvas = MakerCanvas.new()
	canvas.seek.connect(_seek)
	canvas.snap_step.connect(func(d): _set_snap_index(TkcPos.SNAPS.find(snap) + d))
	canvas.zoom_step.connect(func(d, x): _set_zoom(canvas.zoom_i + d, x))
	canvas.place.connect(_on_place)
	canvas.span_done.connect(_on_span)
	canvas.erase.connect(_on_erase)
	canvas.selected.connect(_on_selected)
	canvas.use_menu.connect(_on_use_menu)
	canvas.pickup.connect(_on_canvas_pickup)
	canvas.carry_move.connect(_carry_move)
	canvas.carry_drop.connect(_carry_drop)
	canvas.carry_cancel.connect(_carry_cancel)
	canvas.view_moved.connect(_on_view_moved)
	canvas.zoom_delta.connect(_zoom_delta)
	canvas.offset_drag.connect(_on_offset_drag)
	canvas.tempo_drag.connect(_on_tempo_drag)
	canvas.wave = wave
	canvas.time.say.connect(_say)
	canvas.time.ask_value.connect(_on_time_value)
	canvas.time.ask_menu.connect(_on_time_menu)
	canvas.brush = brush
	add_child(canvas)
	shelf = MakerShelf.new()
	shelf.pickup.connect(_on_shelf_pickup)
	shelf.carry_move.connect(_carry_move)
	shelf.carry_drop.connect(_carry_drop)
	shelf.carry_cancel.connect(_carry_cancel)
	shelf.entry_menu.connect(_on_shelf_menu)
	add_child(shelf)
	side = MakerSide.new()
	side.act.connect(_on_side)
	add_child(side)
	sections = MakerSections.new()
	sections.say.connect(_say)
	sections.doc_changed.connect(_changed)
	add_child(sections)
	page = MakerBpPage.new()
	page.say.connect(_say)
	page.ask_rename.connect(func(text: String, at: Vector2): _begin_bp_field("bp_rename", text, at))
	page.ask_menu.connect(_on_shelf_menu)
	page.ask_hits.connect(_on_bp_hits)
	page.ask_delete.connect(_delete_listed)
	page.jump.connect(_jump_to_use)
	page.shelves_changed.connect(_shelves_changed)
	add_child(page)
	strip = MakerStrip.new()
	strip.seek.connect(_seek)
	add_child(strip)
	preview = MakerPreview.new()
	preview.mouse_filter = Control.MOUSE_FILTER_STOP  # the rows it covers are not clicked through it
	add_child(preview)
	toasts = MakerLayer.new()
	toasts.painter = _paint_toast
	add_child(toasts)
	drag_layer = MakerLayer.new()
	drag_layer.painter = _paint_carry
	add_child(drag_layer)
	radial = MakerRadial.new()
	add_child(radial)
	field = LineEdit.new()
	field.visible = false
	field.add_theme_font_size_override("font_size", 18)
	field.add_theme_color_override("font_color", Palette.PRINT_INK)
	field.add_theme_color_override("caret_color", Palette.PRINT_INK)
	field.add_theme_color_override("selection_color", Color(Palette.PRINT_INK, 0.25))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Palette.PRINT_PAPER
	sb.set_content_margin_all(5)
	field.add_theme_stylebox_override("normal", sb)
	field.add_theme_stylebox_override("focus", sb)
	field.text_submitted.connect(_apply_field)
	field.focus_exited.connect(_close_field)
	add_child(field)
	chooser = MakerChooser.new()
	chooser.visible = false
	chooser.picked.connect(_on_pick)
	chooser.cancel.connect(func(): done.emit())
	add_child(chooser)
	menu = MakerMenu.new()
	menu.picked.connect(_on_menu_pick)
	add_child(menu)
	dialog = MakerDialog.new()
	dialog.chosen.connect(_on_dialog)
	add_child(dialog)
	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.use_native_dialog = true
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.filters = PackedStringArray(["*.ogg, *.mp3 ; audio the game can play"])
	_file_dialog.file_selected.connect(_on_picked)
	_file_dialog.dir_selected.connect(_on_picked)
	add_child(_file_dialog)
	var vp := get_viewport()
	size = vp.get_visible_rect().size
	vp.size_changed.connect(func(): size = vp.get_visible_rect().size)
	resized.connect(_layout)
	visibility_changed.connect(_on_visibility)
	get_window().focus_exited.connect(func(): _close_radial(false))  # Q was let go in another window
	_layout()
	_show_parts()


func _on_visibility() -> void:
	if not visible and audio != null:
		audio.stop()
	set_process(visible)


# ---------- opening ----------

## The maker for a song entry of the browser (a chooser of its charts), or for none (a new chart
## from an audio file).
func open(song) -> void:
	_song = song if song is Dictionary else null
	visible = true
	if mode == "edit":
		_drop_session()
	mode = "choose"
	chooser.open(_song)
	_show_parts()


func _on_pick(id: String, file: String) -> void:
	match id:
		"audio":
			_pick_file("A new chart from an audio file",
				PackedStringArray(["*.ogg, *.mp3 ; audio the game can play"]), "", _on_audio_file)
		"new":
			_start(MakerSession.new_for_song(_song))
		"chart":
			_start(MakerSession.open_chart(str(_song.dir), file))


func _on_audio_file(path: String) -> void:
	_start(MakerSession.new_from_audio(path))


## A session is opened: unless its chart has an autosave newer than the file (then the question is
## asked first, see _on_dialog), the maker begins on it.
func _start(r: Dictionary) -> void:
	if not r.ok:
		chooser.say(r.why)
		return
	var s: MakerSession = r.session
	var a := s.autosave_newer()
	if a.is_empty():
		begin(s)
		return
	_ask = {"session": s, "auto": a}
	var when := Time.get_datetime_string_from_unix_time(int(a.mtime))
	dialog.ask("Autosave", [
		"“%s” has edits the chart file has not got: an autosave from %s." % [s.doc.name, when],
		"Restore them, keep the chart as the file has it, or drop the autosave?",
	], [["autosave_restore", "RESTORE  (R)", KEY_R], ["autosave_drop", "DELETE IT  (D)", KEY_D],
		["autosave_keep", "KEEP AS IT IS  (K)", KEY_K]], MakerLook.hero(int(s.doc.level)))


## Work on a chart (a MakerSession).
func begin(s: MakerSession) -> void:
	visible = true
	_drop_session()
	session = s
	var stream_len: float = s.stream.get_length() if s.stream else 0.0
	var stream_samples: int = int(round(stream_len * float(s.doc.rate)))
	# A chart with no `end BAR` gets one from the audio, so the song's own length is what the last
	# bar is held to. It is a change to the chart (the file on disk has no such line): it is kept,
	# said out loud below, and the chart reads UNSAVED until it is saved.
	var no_end: bool = s.doc.end_bar == null
	var repair := ""
	if no_end and s.edit.end_from_audio(stream_samples) == "":
		repair = "end set to bar %d (the audio ends there)" % int(s.doc.end_bar)
	s.edit.clear_history()
	grid = MakerGrid.new(s.doc, stream_len)
	audio.setup(s.doc, grid, s.stream)
	if click != null:
		click.setup(s.doc, audio)
		click.set_on(false)
	snap = 4
	hero = MakerLook.hero(s.doc.level)
	hand = MakerHand.new(s.edit)
	bp = MakerBp.new(s.edit)
	page.setup(s, grid, bp, brush)
	carry = {}
	_bp_ctx = {}
	canvas.hand = hand
	canvas.time.bind(s.edit)
	canvas.tool = "brush"
	canvas.snap = snap
	canvas.hero = hero
	canvas.setup(grid)
	sections.setup(s, grid)
	mode_name = s.maker_mode if MakerModes.ORDER.has(s.maker_mode) else "timing"
	_set_mode(mode_name, false)
	strip.hero = hero
	strip.setup(grid)
	preview.open(s, grid)
	tap.clear()
	_follow_row = -1
	_shown_t = -1e9
	_saved_at = ""
	_save_err = false
	_seen_rev = -1
	_autosave_t = 0.0
	_ask = {}
	mode = "edit"
	shelf.hero = hero
	_load_global()
	_wire_helpers()
	_show_parts()
	_layout()
	_changed()
	canvas.set_playhead(0.0)
	strip.set_playhead(0.0)
	strip.set_view(0.0, canvas.view_rows)
	if s.warning != "":
		_say(s.warning)
	if repair != "":
		_say(repair)


## what a chart in hand needs closing: the sound, and a new chart nobody saved leaves no folder
func _drop_session() -> void:
	if session == null:
		return
	audio.stop()
	if click != null:
		click.set_on(false)
		_click_on = false
	if wave != null:
		wave.close()  # one song alive: leaving the maker frees the PCM
	_close_field()
	_close_radial(false)
	preview.close()
	session.discard()
	session = null
	grid = null
	hand = null
	bp = null
	carry = {}
	canvas.hand = null
	canvas.grab_end()
	canvas.time.bind(null)


func _leave() -> void:
	_drop_session()
	_ask = {}
	_imp = {}
	menu.visible = false
	mode = "none"
	done.emit()


func _show_parts() -> void:
	var edit := mode == "edit"
	var rows := mode_name != "blueprint"
	var is_sec := mode_name == "sections"
	top.visible = edit
	canvas.visible = edit and rows and not is_sec
	sections.visible = edit and is_sec
	strip.visible = edit
	# the preview in BLUEPRINT mode is that pattern's first use, in the real lane
	preview.visible = edit and preview.shown and (rows or mode_name == "blueprint")
	side.visible = edit and not is_sec
	page.visible = edit and mode_name == "blueprint"
	shelf.visible = edit and mode_name == "notes"
	toasts.visible = edit
	drag_layer.visible = edit
	chooser.visible = mode == "choose"
	if menu != null and not edit:
		menu.visible = false
	queue_redraw()


func _layout() -> void:
	if top == null:
		return
	var w := size.x
	var h := size.y
	var rows := mode_name != "blueprint"
	var shelf_w := SHELF_W if mode_name == "notes" else 0.0
	var band := DRIFT_H if (mode_name == "timing" and _drift_piece != null) else 0.0
	var content_h := maxf(h - CONTENT_Y - MakerStrip.H - 4.0, 40.0)
	top.position = Vector2.ZERO
	top.size = Vector2(w, MakerTop.H)
	strip.position = Vector2(0.0, h - MakerStrip.H)
	strip.size = Vector2(w, MakerStrip.H)
	# the preview is a drawer over the bottom of the rows, not a share of the frame: the canvas's own
	# 3 rows keep their height (squeezing them would make a 15 px paper at 720p), and V gives the
	# covered rows back. It starts at the canvas's left edge, so it is narrower than the side panel:
	# the panel keeps its full height and its per-mode key list is never behind the lane. In SECTIONS
	# it starts right of the inspector (GUT_X), so nothing of the panel is under the drawer.
	var drawer_x := MakerSections.GUT_X if mode_name == "sections" else SIDE_W
	var pw := maxf(w - drawer_x, 120.0)
	var ph := minf(preview.height_at(pw) if preview != null else 0.0, content_h * 0.6)
	preview.position = Vector2(drawer_x, h - MakerStrip.H - ph)
	preview.size = Vector2(pw, ph)
	canvas.position = Vector2(SIDE_W, CONTENT_Y)
	# TIMING's drift band takes its height from the rows; SECTIONS' bar blocks fill the content as
	# they did (they are SECTIONS' only, so they take the full height). The band is the bottom of the
	# content, so while the preview drawer is up it sits ABOVE the drawer (the drawer would hide it
	# otherwise: it covers the bottom of the content), and the rows end at its top.
	var band_top := CONTENT_Y + content_h - band
	if band > 0.0 and preview.visible:
		band_top = maxf(minf(band_top, preview.position.y - band), CONTENT_Y)
	canvas.size = Vector2(maxf(w - SIDE_W - shelf_w, 120.0), maxf(band_top - CONTENT_Y, 120.0))
	if _drift_piece != null:
		_drift_piece.visible = mode == "edit" and mode_name == "timing"
		_drift_piece.position = Vector2(SIDE_W, band_top)
		_drift_piece.size = Vector2(maxf(w - SIDE_W, 120.0), band)
	sections.position = Vector2(0.0, CONTENT_Y)
	sections.size = Vector2(w, content_h)
	page.position = Vector2(SIDE_W, CONTENT_Y)
	# BLUEPRINT's page gives the drawer's height back, so its controls are never half-covered
	var page_h := content_h
	if mode_name == "blueprint" and preview.visible:
		page_h = maxf(content_h - preview.size.y - 4.0, 140.0)
	page.size = Vector2(maxf(w - SIDE_W - 6.0, 160.0), page_h)
	shelf.position = Vector2(w - SHELF_W + 8.0, CONTENT_Y + 4.0)
	shelf.size = Vector2(SHELF_W - 16.0, maxf(content_h - 8.0, 20.0))
	toasts.position = Vector2.ZERO
	toasts.size = size
	drag_layer.position = Vector2.ZERO
	drag_layer.size = size
	radial.position = Vector2.ZERO
	radial.size = size
	var pr := _panel_rect()
	side.position = pr.position
	side.size = pr.size
	chooser.position = Vector2.ZERO
	chooser.size = size
	menu.position = Vector2.ZERO
	menu.size = size
	dialog.position = Vector2.ZERO
	dialog.size = size
	if grid != null:
		strip.set_view(canvas.scroll, canvas.view_rows)
	queue_redraw()


func _panel_rect() -> Rect2:
	return Rect2(14.0, CONTENT_Y + 4.0, SIDE_W - 28.0, maxf(size.y - CONTENT_Y - MakerStrip.H - 12.0, 0.0))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Palette.PRINT_INK)
	if mode != "edit":
		return
	if mode_name != "sections":
		# the side panel's plate: a plain rectangle (the skewed end is gone from the maker)
		var r := _panel_rect()
		if r.size.y > 40.0:
			draw_rect(r, Color(Palette.PRINT_PLATE, 0.6))
			draw_rect(r, Color(Palette.PRINT_PAPER, 0.12), false, 1.0)
	if mode_name != "blueprint" and mode_name != "sections":
		# the wall behind the rows: the rows' own plates are drawn by the canvas
		draw_rect(Rect2(SIDE_W, CONTENT_Y, size.x - SIDE_W, size.y - CONTENT_Y - MakerStrip.H - 4.0),
			Color(Palette.PRINT_INK, 0.35))


# ---------- every frame ----------

func _process(delta: float) -> void:
	if mode != "edit" or session == null:
		return
	var t0 := Time.get_ticks_usec()
	grid.sync()
	if session.doc.revision != _seen_rev:
		_changed()
	audio.update(delta)
	_update_click()
	if wave != null and wave.update():  # the song finished decoding: the lanes can draw it
		canvas.refresh(true)
		_refresh_suggest()
		_drift_measure_soon(0.0)
		_update_side()
	var t := audio.now()
	if audio.playing or t != _shown_t:
		_shown_t = t
		canvas.set_playhead(t)
		strip.set_playhead(t)
		if audio.playing:
			_follow(t)
		var ms := Time.get_ticks_msec()
		if ms - _clock_ms >= 33 or not audio.playing:
			_clock_ms = ms
			top.set_clock(_time_text(t), _bar_text(t))
	if canvas.step(delta):
		strip.set_view(canvas.scroll, canvas.view_rows)
		_drift_view_window()
	if preview.visible:  # the lane at the cursor, or the song's time while it plays
		preview.moment(_preview_t(), audio.playing)
	_tick_timers(delta)
	_tick_autosave(delta)
	if _drift_due:  # a timing edit settled: measure the strip once, off the edit's own frame
		_drift_t -= delta
		if _drift_t <= 0.0:
			_drift_due = false
			if mode_name == "timing":
				_refresh_drift()
			# in another mode the strip is not on screen: entering TIMING measures it there
	cost_us += Time.get_ticks_usec() - t0
	frames += 1


## Every AUTOSAVE_S while the chart has unsaved edits it goes to editor/autosave/<id>.tkc, so an
## hour of mapping does not go with the machine. Ctrl+S drops that copy again: it is only for what
## the chart file has not got.
func _tick_autosave(delta: float) -> void:
	_autosave_t += delta
	if _autosave_t < AUTOSAVE_S:
		return
	_autosave_t = 0.0
	if session == null or not session.dirty():
		return
	var why := MakerIo.write_autosave(session.doc)
	if why != "":
		_say("autosave not written: " + why)


## The autosave, now (the probe's way in: see _tick_autosave). "" when written, else why not.
func autosave_now() -> String:
	_autosave_t = 0.0
	if session == null:
		return "no chart"
	if not session.dirty():
		return "no unsaved edits"
	return MakerIo.write_autosave(session.doc)


func _tick_timers(delta: float) -> void:
	if _nudging:
		_nudge_t -= delta
		if _nudge_t <= 0.0:
			_end_nudge(true)
	if _toast != "":
		_toast_t -= delta
		if _toast_t <= 0.0:
			_toast = ""
			toasts.queue_redraw()
	if tap.count() > 0:
		var age := tap.since(Time.get_ticks_usec() / 1e6)
		if age > CARD_LIFE:
			tap.clear()
			_update_card()
			_update_info()
		elif age > CARD_LIFE - 1.0 or not _card_on:
			_update_card()


## the chart changed (an edit, an undo, a nudge): everything that is drawn from it
func _changed() -> void:
	_seen_rev = session.doc.revision
	hand.refresh_selection()
	_keep_use_sel()
	canvas.refresh()
	_refresh_suggest()
	_drift_note_edit()
	_update_shelf()
	_update_side()
	if sections != null and mode_name == "sections":
		sections.refresh()
	strip.refresh()
	strip.set_view(canvas.scroll, canvas.view_rows)
	_update_info()
	canvas.set_playhead(audio.now())
	strip.set_playhead(audio.now())


func _update_info() -> void:
	if session == null:
		return
	var d := session.doc
	var dirty := session.dirty()
	var st := "SAVED" if session.saved_once else "NEW · CTRL+S"
	var state := "clean"
	if _save_err:
		st = "NOT SAVED"
		state = "error"
	elif dirty:
		st = "UNSAVED"
		state = "dirty"
	elif _saved_at != "":
		st = "SAVED  " + _saved_at
	var hint_str := sections.get_drag_hint() if (mode_name == "sections" and sections != null and sections.drag_active) else ""
	var top_data := {
		"title": d.title, "name": d.name, "kind": d.kind, "level": d.level, "hero": hero,
		"bpm": TkcDoc.fmt_decimal(d.tempos[0].bpm), "bars": d.last_bar(),
		"mode": mode_name, "mode_i": MakerModes.index(mode_name),
		"playing": audio.playing, "preview": preview != null and preview.shown,
		"save_text": st, "save_state": state, "auto": autoplay,
	}
	if hint_str != "":
		top_data["hint"] = hint_str
	top.set_info(top_data)


static func _offset_ms_text(d: TkcDoc) -> String:
	var s := "%.3f" % (float(d.offset) * 1000.0 / float(d.rate))
	return s.rstrip("0").rstrip(".") if s.contains(".") else s


static func _time_text(t: float) -> String:
	var a := absf(t)
	return "%s%d:%06.3f" % ["-" if t < 0.0 else "", int(a) / 60, fmod(a, 60.0)]


func _bar_text(t: float) -> String:
	var bb := grid.bar_beat_of_t(t)
	return "—" if bb.x == 0 else "%d:%d" % [bb.x, bb.y]


## the tap tempo card on the canvas
func _update_card() -> void:
	_card_on = tap.count() > 0
	if tap.count() == 0:
		canvas.card = {}
	else:
		var bpm := tap.bpm()
		var lines := ["%s BPM" % (TkcDoc.fmt_decimal(bpm) if bpm > 0.0 else "—"), "%d tap%s" % [tap.count(), "" if tap.count() == 1 else "s"]]
		if bpm > 0.0:
			lines.append("ENTER: set it at 1:0")
		else:
			lines.append("keep tapping on the beat (T)")
		canvas.card = {"lines": lines}
	canvas.layer.queue_redraw()


func _say(text: String) -> void:
	_toast = text
	_toast_t = TOAST_LIFE
	toasts.queue_redraw()


func _paint_toast(ci: MakerLayer) -> void:
	if _toast == "":
		toast_rect = Rect2()
		return
	var w := minf(UI.tw(_toast, UI.SMALL + 1, UI.BOLD) + 44.0, size.x - 80.0)
	# The foot of the screen, over the whole-song strip: that band is the song's map, not a control
	# being worked while timing (the rows, the drift strip, the panel and the preview drawer all stay
	# clear of it, at every size and whether the drawer is up or not).
	var cx := SIDE_W + (size.x - SIDE_W) * 0.5
	var r := Rect2(cx - w * 0.5, size.y - MakerStrip.H + 6.0, w, 34.0)
	toast_rect = r  # the probe reads it: it must sit above the drawer, never on it
	ci.draw_rect(Rect2(r.position + Vector2(4.0, 4.0), r.size), Color(0, 0, 0, 0.4))
	ci.draw_rect(r, Color(Palette.PRINT_PAPER, 0.97))
	UI.cut_text(ci, _toast, r.position.x + 22.0, r.position.y + 22.0, w - 44.0, UI.SMALL + 1, Palette.PRINT_INK, UI.BOLD)


## the view follows the playhead: when it moves into a row below the ones on screen (or the last
## of them), the rows scroll so it is at the second row from the top
func _follow(t: float) -> void:
	var at := grid.locate(t)
	canvas.reveal_col(at.y)  # zoomed in, the rows pan to keep the playhead on screen
	var r := int(at.x)
	if r == _follow_row:
		return
	_follow_row = r
	_reveal_row(r)


func _reveal_row(r: int) -> void:
	var first := canvas.scroll_target
	if float(r) < first or float(r) > first + float(canvas.view_rows) - 2.0:
		canvas.scroll_to_row(maxf(float(r) - 1.0, 0.0))


# ---------- playing ----------

func _toggle_play(from_rest := false) -> void:
	if audio.playing:
		audio.pause()
		canvas.set_playhead(audio.rest_t)
		strip.set_playhead(audio.rest_t)
		_update_info()
		return
	var t := audio.rest_t
	var bar_n := canvas.hover_bar()
	if bar_n > 0 and not from_rest:
		t = session.doc.time_of(Vector4i(bar_n, 0, 0, 1))
	audio.play_from(t)
	_update_click()
	_follow_row = -1
	_follow(t)
	_update_info()


func _on_ended() -> void:
	canvas.set_playhead(audio.rest_t)
	strip.set_playhead(audio.rest_t)
	_update_info()


## a click on a ruler or the strip: the playhead goes there, and carries on playing if it was
func _seek(t: float) -> void:
	if mode != "edit":
		return
	t = clampf(t, 0.0, audio.length)
	if audio.playing:
		audio.play_from(t)
		_update_click()
	else:
		audio.rest_t = t
	_follow_row = int(grid.locate(t).x)
	_reveal_row(_follow_row)
	canvas.reveal_col(grid.locate(t).y)
	canvas.set_playhead(t)
	strip.set_playhead(t)
	top.set_clock(_time_text(t), _bar_text(t))


## The moment the preview strip shows: the snapped place under the cursor in the rows (it follows
## the mouse, so no click is taken from the brush or the seek), the playhead when the mouse is away
## from the rows, and the song's own time while it plays.
func _preview_t() -> float:
	if mode_name == "blueprint" and page != null and page.has_pick():
		return session.doc.time_of(page.ref_pos())  # the pattern's first use, in the real lane
	if not audio.playing and canvas.cur_row >= 0 and canvas.cur_pos != TkcPos.NONE:
		return session.doc.time_of(canvas.cur_pos)
	return audio.now()


## V: the lane strip on and off; off, the rows take its height back.
func _toggle_preview() -> void:
	preview.shown = not preview.shown
	var rows := mode_name != "blueprint"
	preview.visible = preview.shown and mode == "edit" and (rows or mode_name == "blueprint")
	_layout()
	if not preview.shown:
		_say("preview off")
	elif mode_name == "blueprint":
		_say("preview on: the blueprint's first use, in the real lane (V hides it)")
	else:
		_say("preview on: the real lane at the cursor, or the song's time while it plays (V hides it)")


# ---------- the snap ----------

func _set_snap_index(i: int) -> void:
	i = clampi(i, 0, TkcPos.SNAPS.size() - 1)
	snap = TkcPos.SNAPS[i]
	canvas.set_snap(snap)
	if page != null:
		page.snap = snap
		page.queue_redraw()
	_update_info()
	_update_side()


## the zoom: every row stretched along the time axis, about screen x (the ladder in NOTES, without
## limit in TIMING)
func _set_zoom(i: int, anchor_x := -1.0) -> void:
	if anchor_x < 0.0:
		anchor_x = canvas.get_local_mouse_position().x
	if canvas.set_zoom(i, anchor_x):
		_say("zoom %s" % canvas.zoom_text() + ("" if canvas.zoom_i == 0 else ": the rows pan together (Shift+wheel, or drag a ruler)"))
		_update_side()


## TIMING's wheel: the zoom multiplied, about the cursor, with no top (MakerCanvas.zoom_max)
func _zoom_delta(factor: float, anchor_x: float) -> void:
	if canvas.set_zoom_f(canvas.zoom * factor, anchor_x):
		_update_side()
		_update_info()


## Bar 1's line dragged: the offset, in whole samples. One undo step for the whole drag.
func _on_offset_drag(samples: int, phase: String) -> void:
	if session == null:
		return
	match phase:
		"begin":
			session.edit.begin_group("drag bar 1")
			_cmd(session.edit.set_header("offset", samples))
		"move":
			_cmd(session.edit.set_header("offset", samples))
		"end":
			session.edit.end_group()
			_say("bar 1 at %s · offset %s smp%s" % [_time_text(float(samples) / float(session.doc.rate)),
				UI.grouped(samples), _snap_text()])
	_update_side()


## The drag's snap, for its toast: "" when the line did not land on a hit (+ = the hit is later).
func _snap_text() -> String:
	var ms := float(canvas.last_snap_ms) if canvas != null else NAN
	if is_nan(ms):
		return ""
	return " · snapped to the hit %+d ms" % int(round(ms))


## A beat line dragged: the tempo of the span it is in, so the beat lands where it was let go.
func _on_tempo_drag(pos: Vector4i, bpm: float, phase: String) -> void:
	if session == null:
		return
	match phase:
		"begin":
			session.edit.begin_group("drag tempo")
			_cmd(session.edit.set_tempo(pos, bpm))
		"move":
			_cmd(session.edit.set_tempo(pos, bpm))
		"end":
			session.edit.end_group()
			_say("tempo %s BPM from %s%s" % [TkcDoc.fmt_decimal(bpm), TkcPos.text(pos), _snap_text()])
	_update_side()


# ---------- commands on the chart ----------

## runs a TkcEdit command; its refusal is shown. True when it was done.
func _cmd(why: String) -> bool:
	if why != "":
		_say(why)
		return false
	return true


func _end_nudge(say := false) -> void:
	if _nudging:
		_nudging = false
		session.edit.end_group()
		if say and session != null:
			_say("offset %s ms now (UNDO puts it back)" % _offset_ms_text(session.doc))


## LEFT/RIGHT in TIMING: the whole chart's offset, one sample at a time (SHIFT: ten). The burst of
## presses is one undo step, ended by NUDGE_REST of quiet.
func _nudge(ms: int) -> void:
	var d := session.doc
	var samples := int(round(float(ms) * float(d.rate) / 1000.0))
	if not _nudging:
		session.edit.begin_group("nudge offset")
		_nudging = true
	_nudge_t = NUDGE_REST
	_cmd(session.edit.set_header("offset", d.offset + samples))


func _set_bar_one() -> void:
	_end_nudge()
	var t := audio.now()
	var v := int(round(t * float(session.doc.rate)))
	if _cmd(session.edit.set_header("offset", v)):
		_say("bar 1 is at %s now" % _time_text(t))


func _apply_tap() -> void:
	var bpm := tap.bpm()
	if bpm <= 0.0:
		_say("tap at least twice (T) to get a tempo")
		return
	_end_nudge()
	if _cmd(session.edit.set_tempo(TkcPos.START, TkcDoc.norm_decimal(bpm))):
		_say("tempo %s BPM from bar 1" % TkcDoc.fmt_decimal(bpm))
		tap.clear()
		_update_card()


## ACCEPT: the suggestion becomes the chart's timing, as ONE undo step (TkcEdit.run rolls the whole
## thing back if one change is refused). Nothing changes before this press: SUGGEST only measures.
## For bar 1's own span that is the BPM and the offset. Under a later tempo line the answer's offset
## is still bar 1's, so the span takes its BPM and that line is moved by the same ms — the way the
## canvas's beat-line drag moves it, re-timing the span before it (that span's BPM is what puts the
## line where it is).
##
## A suggestion under LOW_CONF is a reading, not an answer (Tengu-bayashi's first span comes back at
## 250 BPM and 0%): ACCEPT asks once before it touches the chart, and the panel has already greyed
## the numbers. Past the question it is _apply_suggestion, the same edit as always.
func _accept_suggestion() -> void:
	if _sug.is_empty():
		_say("nothing to accept: " + (_sug_why if _sug_why != "" else "no suggestion measured yet"))
		return
	var conf := float(_sug.get("confidence", 0.0))
	if conf < MakerSide.LOW_CONF:
		var pct := int(round(conf * 100.0))
		var bpm_q := "%.2f" % float(_sug.get("bpm", 0.0))
		var ask_lines := [
			"SUGGEST is only %d%% sure of this tempo:" % pct,
			"%s BPM. A wrong tempo re-times" % bpm_q,
			"every note after bar 1 (one undo step).",
		]
		dialog.ask("Low confidence", ask_lines,
			[["accept_use", "USE IT  (U)", KEY_U], ["accept_no", "NOT NOW  (ESC)", KEY_ESCAPE]], hero)
		return
	_apply_suggestion()


## The ACCEPT edit itself: the suggested tempo (and offset) written as one command.
func _apply_suggestion() -> void:
	if _sug.is_empty():
		_say("nothing to accept: " + (_sug_why if _sug_why != "" else "no suggestion measured yet"))
		return
	var d := session.doc
	var bpm := TkcDoc.norm_decimal(float(_sug.get("bpm", 0.0)))
	if bpm <= 0.0:
		_say("the suggestion has no tempo")
		return
	var pos: Vector4i = _sug_span.get("pos", TkcPos.START)
	var smp := int(round(float(_sug.get("offset_s", 0.0)) * float(d.rate)))
	var ops: Array = []
	var what := ""
	if pos == TkcPos.START:
		ops = [{"k": "tempo", "pos": TkcPos.START, "v": bpm},
			{"k": "header", "key": "offset", "v": smp}]
		what = "%s BPM · offset %s smp" % [TkcDoc.fmt_decimal(bpm), UI.grouped(smp)]
	else:
		var shift := int(round((float(_sug.get("offset_s", 0.0)) - float(d.offset) / float(d.rate))
			* 1000.0))
		var prev := -1
		for i in d.tempos.size():
			if d.tempos[i].pos == pos and i > 0:
				prev = i - 1
		if prev < 0:
			_say("the span's tempo line is not in the chart any more")
			return
		var ppos: Vector4i = d.tempos[prev].pos
		var t_line := d.time_of(pos)
		var span_s := t_line - d.time_of(ppos)
		var q_span := d.quarters_of(pos) - d.quarters_of(ppos)
		var bpm_prev := q_span * 60.0 / maxf(span_s + float(shift) / 1000.0, 0.001)
		ops = [{"k": "tempo", "pos": ppos, "v": TkcDoc.norm_decimal(bpm_prev)},
			{"k": "tempo", "pos": pos, "v": bpm}]
		what = "%s BPM from bar %d · its line moved %+d ms (bar 1's offset is untouched)" % [
			TkcDoc.fmt_decimal(bpm), pos.x, shift]
	var why := session.edit.run("accept the suggestion", ops)
	if why != "":
		_say("not accepted: " + why)
		return
	_say("accepted: " + what)


func _undo() -> void:
	_end_nudge()
	_close_field()
	var step := session.edit.undo_name()
	if _cmd(session.edit.undo()):
		_say("undo: %s" % step)


func _redo() -> void:
	_end_nudge()
	_close_field()
	var step := session.edit.redo_name()
	if _cmd(session.edit.redo()):
		_say("redo: %s" % step)


func save() -> bool:
	_end_nudge()
	var why := session.save()
	if why != "":
		_save_err = true
		_say("not saved: " + why)
		_update_info()
		return false
	_save_err = false
	_saved_at = Time.get_time_string_from_system().substr(0, 5)
	var why_bp := page.flush_globals() if page != null else ""
	MakerIo.drop_autosave(session.doc.id)  # the file has them now: the autosave is stale
	_autosave_t = 0.0
	_say("saved %s%s" % [session.path.get_file(), "" if why_bp == "" else " · " + why_bp])
	saved.emit(session.dir)
	_update_info()
	return true

# ---------- the brush and the tools ----------

# ---------- the modes ----------

## The mode in hand: the same rows stay on screen (the view, the snap and the selection are not
## touched), the strip takes its parts, the side panel its tools, and the mode is kept for this
## chart in the session (reopened, the maker comes back in it). One undo history, across modes.
func _set_mode(m: String, say := true) -> void:
	if not MakerModes.ORDER.has(m):
		return
	var was := mode_name
	if m != mode_name:
		# a mode switch puts the mode's tools down: the brush radial is a NOTES gesture and a menu
		# answers for the page it was opened from
		_close_radial(false)
		if menu != null:
			menu.visible = false
	if m != mode_name and page != null:
		page.stop_play()  # the pattern alone is not heard in another mode
	mode_name = m
	if session != null:
		session.set_maker_mode(m)
	if m == "timing" and session != null and wave != null:
		wave.open(session.audio_path)  # entering TIMING: the song opens off the frame
		_drift_measure_soon(0.0)  # ... and the drift strip measures the chart in hand
	canvas.set_mode(m)
	canvas.notes_ok = MakerModes.notes_ok(m)
	page.set_look(hero, snap, audio.metronome)
	_show_parts()
	_layout()
	if m == "sections" and sections != null:
		sections.refresh()
	_update_click()
	_update_side()
	_update_info()
	if say and mode == "edit" and was != m:
		_say("%s · TAB CYCLES · SHIFT+TAB BACK · F1-F4 JUMPS" % MakerModes.NAME[m])


# ---------- the frame's controls ----------

func _on_top(id: String, arg: int) -> void:
	if session == null:
		return
	match id:
		"mode":
			_set_mode(MakerModes.ORDER[clampi(arg, 0, MakerModes.ORDER.size() - 1)])
			return
		"cycle":
			_set_mode(MakerModes.step(mode_name, 1))
			return
		"preview":
			_toggle_preview()
			return
		"play":
			_toggle_play()
		"test":
			test()
		"save":
			save()
		"menu":
			open_files()
		"auto":
			toggle_autoplay()
		"bpm", "offset", "name":
			_begin_field(id)
		"kind":
			_end_nudge()
			var i := TkcDoc.KINDS.find(session.doc.kind)
			_cmd(session.edit.set_header("kind", TkcDoc.KINDS[posmod(i + (1 if arg == 0 else arg), TkcDoc.KINDS.size())]))
		"level":
			_end_nudge()
			var lv := clampi(session.doc.level + (1 if arg == 0 else arg), 1, 20)
			if lv != session.doc.level:
				_cmd(session.edit.set_header("level", lv))
	if id in ["kind", "level"]:
		hero = MakerLook.hero(session.doc.level)
		canvas.set_hero(hero)
		shelf.hero = hero
		shelf.queue_redraw()
		strip.hero = hero
		strip.layer.queue_redraw()
		_drift_kit()
		_update_info()
		_update_side()


## The side panel: its mode's controls (the tempo, TAP, the snaps, the tool, the bar's meter...).
func _on_side(id: String, arg: int) -> void:
	if session == null or mode != "edit":
		return
	var d := session.doc
	var bar := maxi(canvas.hover_bar(), 1)
	if id == "bp" or id == "bp_global":
		if arg < 0:  # a right click: the shelf menu, as NOTES has it
			if page.has_pick():
				_on_shelf_menu("song" if id == "bp" else "global", int(page.pick.get("i", 0)),
					get_global_mouse_position())
			return
		_pick_listed(id, arg)
		return
	match id:
		"bpm", "offset":
			_begin_field(id)
		"tap":
			_tap()
		"metro":
			audio.set_metronome(not audio.metronome)
			_update_click()
			page.set_look(hero, snap, audio.metronome)
			_update_info()
			_update_side()
		"speed":
			audio.set_speed(SPEEDS.get(arg, 1.0))
			_update_click()
			_update_info()
			_update_side()
		"bar1":
			_set_bar_one()
		"snap":
			_set_snap_index(TkcPos.SNAPS.find(arg))
		"tool":
			_set_tool(MakerSide.TOOLS[clampi(arg, 0, MakerSide.TOOLS.size() - 1)])
		"zoom":
			_set_zoom(arg)
		"meter":
			var m: Array = MakerSide.METERS[clampi(arg, 0, MakerSide.METERS.size() - 1)]
			_end_nudge()
			_cmd(session.edit.set_meter(bar, m[0], m[1]))
		"barline":
			_end_nudge()
			_cmd(session.edit.set_barline(bar, not _barline_at(d, bar)))
		"gogo":
			_toggle_gogo(bar)
		"tempo":
			var t: Dictionary = d.tempos[clampi(arg, 0, d.tempos.size() - 1)]
			_seek(d.time_of(t.pos))
		"tempo_add":
			_end_nudge()
			var at := Vector4i(maxi(arg, 1), 0, 0, 1)
			if _cmd(session.edit.add_tempo(at, d.bpm_at(at))):
				_say("tempo %s BPM from bar %d" % [TkcDoc.fmt_decimal(d.bpm_at(at)), at.x])
		"accept":
			_accept_suggestion()
		"section":
			if arg >= 0 and arg < d.sections.size():
				_seek(d.time_of(Vector4i(int(d.sections[arg].from), 0, 0, 1)))
	if id in ["meter", "barline", "gogo"]:
		_update_side()


## the go-go band at the cursor's bar: added one bar long, or taken away
func _toggle_gogo(bar: int) -> void:
	_end_nudge()
	var d := session.doc
	for gg in d.gogos:
		if gg.from.x <= bar and gg.to.x >= bar:
			_cmd(session.edit.remove_gogo(gg.from))
			return
	_cmd(session.edit.add_gogo(Vector4i(bar, 0, 0, 1), Vector4i(bar + 1, 0, 0, 1)))


# ---------- the side panel's card ----------

## TIMING's four helpers are worker-2's own files (task timing-helpers). SNAP and SUGGEST are
## static: the drags call the one, the panel the other. DRIFT's view is a Control in the band under
## the rows (its arrays and colours are fed here). CLICK is made once in _ready, as the TIMING
## mode's own metronome at a slow speed.
func _wire_helpers() -> void:
	if _drift_piece != null:
		_drift_piece.queue_free()
		_drift_piece = null
	if session == null:
		return
	var sc = MakerWave.helper("res://scripts/maker/maker_drift.gd")
	if sc == null:
		return  # the piece is not there: the rows take the band's height
	var view: Control = MakerDrift.MakerDriftView.new()
	view.visible = false
	add_child(view)
	_drift_piece = view
	_drift_kit()


## The DRIFT strip's colours: the kit's own, handed over to worker-2's view (its colours are
## properties, so it compiles and draws with no autoload in reach).
func _drift_kit() -> void:
	if _drift_piece == null:
		return
	_drift_piece.set("hero", hero)
	_drift_piece.set("paper", Palette.PRINT_PAPER)
	_drift_piece.set("ink", Palette.PRINT_INK)
	_drift_piece.set("grey", Palette.PRINT_GREY)
	_drift_piece.set("plate", Palette.PRINT_PLATE)
	_drift_piece.queue_redraw()


## The span SUGGEST measures: the tempo line in force at the cursor's bar, from its own time to the
## next line's (or the song's end). A chart with one tempo suggests for the whole song.
func _suggest_span() -> Dictionary:
	var d := session.doc
	var end_s := float(wave.length) / float(wave.rate)
	if d.tempos.size() <= 1:
		return {"t0": 0.0, "t1": end_s, "pos": TkcPos.START, "bpm": float(d.tempos[0].bpm),
			"label": "THE SONG"}
	var bar := maxi(canvas.hover_bar(), 1)
	var bi := 0
	for i in d.tempos.size():
		if int(d.tempos[i].pos.x) <= bar:
			bi = i
	var t0 := d.time_of(d.tempos[bi].pos)
	var t1 := end_s
	var last_bar := d.last_bar()
	if bi + 1 < d.tempos.size():
		t1 = d.time_of(d.tempos[bi + 1].pos)
		last_bar = maxi(int(d.tempos[bi + 1].pos.x) - 1, int(d.tempos[bi].pos.x))
	return {"t0": t0, "t1": t1, "pos": d.tempos[bi].pos, "bpm": float(d.tempos[bi].bpm),
		"label": "BARS %d–%d" % [int(d.tempos[bi].pos.x), last_bar]}


## The suggestion the panel shows (nothing changes until ACCEPT is pressed): worker-2's SUGGEST over
## the span under the cursor (or the whole song when the chart has one tempo). Measured only: the
## answer is what the panel draws, the rows draw faint, and ACCEPT applies.
func _refresh_suggest() -> void:
	_sug = {}
	_sug_why = ""
	_sug_span = {}
	if canvas != null:
		canvas.suggest = {}
		canvas.layer.queue_redraw()
	if session == null or wave == null or not wave.ready() or grid == null or canvas == null:
		return
	var d := session.doc
	var sp := _suggest_span()
	var onsets := PackedFloat64Array()
	onsets.resize(wave.onsets.size())
	for i in wave.onsets.size():
		onsets[i] = float(wave.onsets[i]) / float(wave.rate)
	var notes := MakerSuggest.chart_notes(d, float(sp.t0), float(sp.t1))
	var r := MakerSuggest.suggest(onsets, float(sp.t0), float(sp.t1), notes, float(sp.bpm),
		float(d.offset) / float(d.rate))
	sp["from"] = "THE NOTES" if notes.size() >= MakerSuggest.MIN_NOTES else "THE ONSETS"
	_sug_span = sp
	if not bool(r.get("ok", false)):
		_sug_why = str(r.get("why", "no suggestion"))
		return
	_sug = r
	canvas.suggest = {"bpm": float(r.bpm), "offset_s": float(r.offset_s)}


## The DRIFT strip, remeasured from the chart in hand: worker-2's beats() walks every beat of the
## song once, a binary search over the onsets for each, and only the 54 px band is repainted.
##
## It reads the tempo map, bar 1's offset, the meters, the rate and the chart's notes (the trend line
## is fitted through the notes when there are enough) — so it is measured on entering TIMING and
## after a TIMING edit that moved one of those, once, after DRIFT_DEBOUNCE of quiet (a burst of nudges
## is one measure). Never per frame, and never for an edit made in another mode (the strip is not on
## screen there; entering TIMING measures it).
func _refresh_drift(force := false) -> void:
	if _drift_piece == null or session == null or wave == null or not wave.ready():
		return
	var sig := _drift_sig_text()
	if not force and drift_runs > 0 and sig == _drift_sig:
		return  # nothing the strip reads has moved since its last measure
	var t0 := Time.get_ticks_usec()
	var length_s := float(wave.length) / float(wave.rate)
	var d := MakerDrift.beats(session.doc, wave.onsets, length_s, wave.rate)
	var shown := _drift_lod(d, _drift_piece.size.x)
	_drift_piece.set("ms", shown["ms"])
	_drift_piece.set("q", shown["q"])
	_drift_piece.set("t", shown["t"])
	_drift_piece.set("length_s", length_s)
	_drift_kit()
	_drift_view_window()
	_drift_cost_us = Time.get_ticks_usec() - t0
	_drift_sig = sig
	drift_runs += 1


## What the strip is asked to draw, at most one beat per ~3 px of its own width. Every beat is a
## dot and a line to the one before it, so at a huge tempo a chart's 4000 beats all land in the
## first 20 px of the band and the drawing pays for 4000 of them a frame for twenty pixels of ink.
## The graph reads the same either way; a gap (NAN) inside a dropped stretch is kept once, so the
## line still lifts at it.
func _drift_lod(d: Dictionary, w: float) -> Dictionary:
	var ms: PackedFloat64Array = d["ms"]
	var qs: PackedFloat64Array = d["q"]
	var ts: PackedFloat64Array = d["t"]
	var most := maxi(int(w / DRIFT_DOT_PX), 64)
	if ms.size() <= most:
		return d
	var step := int(ceil(float(ms.size()) / float(most)))
	var q := PackedFloat64Array()
	var t := PackedFloat64Array()
	var m := PackedFloat64Array()
	var i := 0
	while i < ms.size():
		var gap := false
		var pick := -1
		for k in range(i, mini(i + step, ms.size())):
			if is_nan(ms[k]):
				gap = true
			elif pick < 0:
				pick = k
		if gap:
			m.append(NAN)
		elif pick >= 0:
			m.append(ms[pick])
		if gap or pick >= 0:
			var at: int = pick if pick >= 0 else i
			q.append(qs[at])
			t.append(ts[at])
		i += step
	return {"q": q, "t": t, "ms": m}


## The facts the drift strip measures: the tempo map, bar 1's offset, the rate, the meters, and the
## chart's notes — the trend line is fitted through them when there are enough of them (drift-real),
## so a note that moves or goes asks for a measure too. The notes are a count and a rolling hash of
## their places: cheap, and the same chart always spells the same number.
func _drift_sig_text() -> String:
	var d := session.doc
	var parts := PackedStringArray(["%d|%d" % [d.offset, d.rate]])
	for t in d.tempos:
		parts.append("%s=%s" % [TkcPos.text(t.pos), TkcDoc.fmt_decimal(float(t.bpm))])
	for m in d.meters:
		parts.append("%d=%d/%d" % [int(m.bar), int(m.num), int(m.den)])
	var ns := d.expanded()  # the written notes and the pattern uses, in time order
	var h := 17
	for e in ns:
		var p: Vector4i = e.pos
		h = (h * 31 + p.x * 7 + p.y * 13 + p.z * 19 + p.w * 23 + int(e.kind)) & 0x3FFFFFFF
	parts.append("n%d:%d" % [ns.size(), h])
	return " ".join(parts)


## The drift strip will be measured again after `delay` s of quiet, in TIMING only.
func _drift_measure_soon(delay := DRIFT_DEBOUNCE) -> void:
	if _drift_piece == null:
		return
	_drift_due = true
	_drift_t = delay


## An edit landed: only one that moved a fact the strip reads asks for a measure.
func _drift_note_edit() -> void:
	if _drift_piece == null or session == null:
		return
	if _drift_sig_text() != _drift_sig:
		_drift_measure_soon()


## The bracket at the strip's foot: the bars the rows have on screen.
func _drift_view_window() -> void:
	if _drift_piece == null or grid == null or canvas == null:
		return
	var r0 := clampi(floori(canvas.scroll), 0, grid.nrows - 1)
	var r1 := clampi(int(ceil(canvas.scroll + float(canvas.view_rows))) - 1, 0, grid.nrows - 1)
	_drift_piece.set("view_t0", grid.t_of_q(grid.row_q0(r0)))
	_drift_piece.set("view_t1", grid.t_of_q(grid.row_q0(r1) + grid.row_span(r1)))
	_drift_piece.queue_redraw()


## TIMING's slow click: at 0.25x / 0.5x / 0.75x the METRO is worker-2's MakerClick, riding the
## clock that is being heard; MakerAudio's own click is held silent meanwhile, so a beat is not
## clicked twice. At 1x (and in every other mode) the maker's own metronome sounds as it always did.
## The click is given the chart again every time it starts (a play, a seek), so its beat list and
## its cursor start from the clock's own place — its `step` drops what is already behind, by design.
func _update_click() -> void:
	if click == null or audio == null or session == null:
		return
	var slow := mode == "edit" and mode_name == "timing" and audio.metronome \
		and not is_equal_approx(audio.speed, 1.0)
	audio.set_click_off(slow)
	var on := slow and audio.playing
	if on and not _click_on:
		click.setup(session.doc, audio)
	_click_on = on
	click.set_on(on)


## the rows moved: the strip at the foot and the drift band's bracket follow them
func _on_view_moved() -> void:
	strip.set_view(canvas.scroll, canvas.view_rows)
	_drift_view_window()


func _update_side() -> void:
	if side == null or session == null:
		return
	var d := session.doc
	var bar := 0
	if canvas != null and canvas.cur_row >= 0:
		bar = canvas.hover_bar()
	var meter := d.meter_at(maxi(bar, 1))
	side.info = {
		"mode": mode_name, "hero": hero,
		"cells": brush.cells, "big": brush.cells_for(true), "snap": snap, "tool": canvas.tool,
		"zoom_i": canvas.zoom_i, "zoom_text": canvas.zoom_text(),
		"smp_span": canvas.sample_span(),
		"wave_state": wave.state if wave != null else "none",
		"wave_why": wave.why if wave != null else "",
		"suggest": _sug,
		"suggest_why": _sug_why,
		"suggest_span": str(_sug_span.get("label", "")),
		"suggest_from": str(_sug_span.get("from", "")),
		"drift_us": _drift_cost_us,
		"picked": hand.picked.size(), "clip": hand.clip.size(),
		"bpm": TkcDoc.fmt_decimal(d.tempos[0].bpm),
		"offset_s": "%.3f s" % (float(d.offset) / float(d.rate)),
		"offset_ms": _offset_ms_text(d), "offset_smp": UI.grouped(d.offset),
		"metro": audio.metronome, "speed": audio.speed, "tap_count": tap.count(),
		"bars": d.last_bar(), "audio_s": grid.audio_len,
		"cur_bar": bar, "meter_num": meter.x, "meter_den": meter.y,
		"bar_notes": _notes_at_bar(d, bar),
		"barline_on": _barline_at(d, bar), "gogo": _gogo_at(d, bar),
		"cur_section": _section_at(d, bar),
		"sections": _section_list(d), "tempo_changes": _tempo_list(d),
		"patterns": _pattern_list(d), "globals": _global_list(),
		"pick": page.picked_name() if page != null else "", "pick_kind": str(page.pick.get("kind", "")) if page != null else "",
		"pick_i": int(page.pick.get("i", -1)) if page != null else -1,
	}
	side.refresh()


## the notes that start in a bar (written and pattern ones)
static func _notes_at_bar(d: TkcDoc, bar: int) -> int:
	if bar <= 0:
		return 0
	var n := 0
	for note in d.expanded():
		if note.pos.x == bar:
			n += 1
	return n


## the barline's state in a bar: the last one written at it, else on (barlines as before)
static func _barline_at(d: TkcDoc, bar: int) -> bool:
	var on := true
	for bl in d.barlines:
		if bl.pos.x == bar:
			on = bl.on
	return on


static func _gogo_at(d: TkcDoc, bar: int) -> bool:
	if bar <= 0:
		return false
	for gg in d.gogos:
		if gg.from.x <= bar and gg.to.x >= bar:
			return true
	return false


static func _section_at(d: TkcDoc, bar: int) -> String:
	for s in d.sections:
		if s.from <= bar and s.to >= bar:
			return str(s.label)
	return ""


static func _section_list(d: TkcDoc) -> Array:
	var out: Array = []
	for s in d.sections:
		out.append({"label": s.label, "from": s.from, "to": s.to})
	return out


static func _tempo_list(d: TkcDoc) -> Array:
	var out: Array = []
	for i in range(1, d.tempos.size()):
		out.append({"bar": d.tempos[i].pos.x, "bpm": d.tempos[i].bpm})
	return out


## the chart's blueprints, as the left panel lists them: its name, its uses, its bars and notes,
## and the tint its band, its tape and its entry share (the pattern's index)
static func _pattern_list(d: TkcDoc) -> Array:
	var out: Array = []
	for i in d.patterns.size():
		var p: Dictionary = d.patterns[i]
		out.append({"name": p.name, "uses": p.uses.size(), "notes": p.notes, "n": p.notes.size(),
			"bars": MakerBp.bars_of(d, p.notes), "tint": MakerLook.tint(i)})
	return out


## the editor folder's blueprints, as the panel lists them under the chart's own
func _global_list() -> Array:
	var out: Array = []
	if shelf == null:
		return out
	for it in shelf.glob:
		var d := {"name": it.name, "notes": it.notes, "n": (it.notes as Array).size(),
			"path": it.path, "tint": it.tint, "uses": 0}
		if session != null:
			d["bars"] = MakerBp.bars_of(session.doc, it.notes)
			var same: String = bp.same_notes(it.notes, it.name)  # the chart's copy of it, if any
			if same != "" and session.doc.pattern_named(same) != null:
				d["uses"] = session.doc.pattern_named(same).uses.size()
		out.append(d)
	return out


## a left click with the brush
func _on_place(pos: Vector4i, big: bool) -> void:
	if session == null:
		return
	_end_nudge()
	var cells := brush.cells_for(big)
	var laid := hand.laid(pos, snap, cells)
	if _cmd(hand.place(pos, snap, cells)) and not laid.is_empty():
		canvas.reveal_pos(laid[laid.size() - 1].pos)  # zoomed in, the end of the pattern may be off screen


## a roll or balloon dragged out
func _on_span(tool: String, a: Vector4i, b: Vector4i, big: bool) -> void:
	if session == null:
		return
	_end_nudge()
	match tool:
		"roll":
			if _cmd(hand.add_roll(a, b, big)):
				_set_tool("brush")
				canvas.reveal_pos(b)
		"balloon":
			session.edit.begin_group("add balloon")
			if hand.span_why(a, b) != "":
				session.edit.end_group()
				_cmd(hand.span_why(a, b))
				return
			var hits := hand.default_hits(a, b)
			if _cmd(hand.add_balloon(a, b, hits)):
				_set_tool("brush")
				_hits_at = a
				_hits_end = b
				_begin_field("hits")
				_say("balloon of %d hits: type its hits and Enter (Esc keeps %d)" % [hits, hits])
			else:
				session.edit.end_group()


## a right click on a note
func _on_erase(note: Dictionary) -> void:
	if session == null:
		return
	_end_nudge()
	_cmd(hand.erase(note))


## a range dragged with Shift
func _on_selected(a: Vector4i, b: Vector4i) -> void:
	if session == null:
		return
	var n := hand.select(a, b)
	if n == 0:
		hand.clear_selection()
		_say("no notes in that range")
	else:
		_say("%d note%s selected: Delete removes, Ctrl+C copies" % [n, "" if n == 1 else "s"])
	_update_side()
	canvas.layer.queue_redraw()


func _set_tool(t: String) -> void:
	canvas.tool = t
	canvas.cancel_drag()
	canvas.layer.queue_redraw()
	_update_side()


## R and B: pick the tool, or put it down again (back to the brush)
func _toggle_tool(t: String) -> void:
	_set_tool("brush" if canvas.tool == t else t)
	if canvas.tool == "roll":
		_say("roll: drag from where it starts to where it ends (Shift: a big roll)")
	elif canvas.tool == "balloon":
		_say("balloon: drag from where it starts to where it ends")


func _swap_brush() -> void:
	brush.swap()
	_update_side()
	canvas.layer.queue_redraw()
	page.queue_redraw()


func _brush_changed() -> void:
	_update_side()
	canvas.layer.queue_redraw()
	page.queue_redraw()


func _delete_selection() -> void:
	_end_nudge()
	if not canvas.use_sel.is_empty():  # selected uses (Select all uses): taken away, one step
		var name: String = canvas.use_sel.name
		var n: int = canvas.use_sel.ats.size()
		if _cmd(bp.remove_all(name, canvas.use_sel.ats)):
			canvas.set_use_sel("", [])
			_say("removed %d use%s of %s" % [n, "" if n == 1 else "s", name])
		return
	if _cmd(hand.delete_selection()):
		_update_side()


func _copy() -> void:
	if _cmd(hand.copy()):
		_say("copied %d note%s: Ctrl+V pastes at the cursor" % [hand.clip.size(), "" if hand.clip.size() == 1 else "s"])
		_update_side()


func _paste() -> void:
	if hand.clip.is_empty():
		_say("nothing to paste: select notes (Shift+drag) and Ctrl+C first")
		return
	if canvas.cur_row < 0:
		_say("point at where the first note should go, then Ctrl+V")
		return
	_end_nudge()
	if _cmd(hand.paste(canvas.cur_pos)):
		canvas.reveal_pos(hand.picked[hand.picked.size() - 1])
		_update_side()


# ---------- the timing strip: its menus and the values it asks for ----------

func _on_time_menu(title: String, rows: Array, gpos: Vector2) -> void:
	if session == null or menu.visible:
		return
	_bp_ctx = {"g": gpos}
	_menu_what = "time"
	menu.open_list(Rect2(gpos, Vector2(1.0, 1.0)), title, rows, hero)


## a value the strip wants typed (a BPM, a meter, a speed, a section's name)
func _on_time_value(kind: String, ctx: Dictionary, gpos: Vector2, text: String) -> void:
	if session == null:
		return
	_bp_ctx = {"time": kind, "ctx": ctx, "g": gpos}
	_begin_bp_field("tl_" + kind, text, gpos)
	field.placeholder_text = {"tempo": "BPM", "meter": "NUM/DEN, like 3/4", "meter_new": "NUM/DEN, like 3/4",
		"speed": "a speed, like 1.5", "section": "a name", "section_new": "a name"}.get(kind, "")


# ---------- blueprints: the shelves, carrying, the menus ----------

## The global shelf read again from the editor folder (TkbFile.list).
func _load_global() -> void:
	var items: Array = []
	var unread := 0
	for r in TkbFile.list():
		if r.ok:
			items.append({"name": r.doc.name, "notes": r.doc.notes, "path": r.path, "doc": r.doc,
				"tint": MakerLook.tint(items.size())})
		else:
			unread += 1
	shelf.glob = items
	shelf.unreadable = unread
	shelf.refresh()


## The song shelf from the chart's patterns (the global one only changes when files do).
func _update_shelf() -> void:
	if shelf == null or session == null:
		return
	var items: Array = []
	for i in session.doc.patterns.size():
		var p: Dictionary = session.doc.patterns[i]
		items.append({"name": p.name, "notes": p.notes, "uses": p.uses.size(), "tint": MakerLook.tint(i)})
	shelf.song = items
	shelf.refresh()
	if page != null:
		page.set_lists(shelf.song, shelf.glob)


## selected uses that an undo or an edit took away are not selected any more
func _keep_use_sel() -> void:
	if canvas.use_sel.is_empty():
		return
	var name: String = canvas.use_sel.name
	var have := bp.uses_of(name)
	var keep: Array = []
	for at in canvas.use_sel.ats:
		if at in have:
			keep.append(at)
	if keep.size() != canvas.use_sel.ats.size():
		canvas.set_use_sel(name, keep)


## BLUEPRINT mode with a blueprint picked (a use's right click in NOTES, a click on the side
## panel's list): its page shows that one alone, and its uses are listed there.
func _open_blueprint(pname: String) -> void:
	if session == null or session.doc.pattern_named(pname) == null:
		return
	_set_mode("blueprint")
	page.pick_song(pname)
	_update_side()


## A use in the page's WHERE USED: NOTES, its bar on screen, that use selected.
func _jump_to_use(pname: String, at: Vector4i) -> void:
	_set_mode("notes", false)
	var r := grid.row_of_bar(at.x)
	canvas.scroll_to_row(float(r), true)
	canvas.reveal_pos(at)
	canvas.set_use_sel(pname, [at])
	hand.clear_selection()
	_say("%s at %s: bar %d, row %d · the use is selected" % [pname, TkcPos.text(at), at.x, r + 1])


## A GLOBAL blueprint was copied into the chart by an edit: the shelves read again.
func _shelves_changed() -> void:
	_load_global()
	_update_shelf()
	_update_side()


## a balloon's hits, typed on the BLUEPRINT page
func _on_bp_hits(off: Vector2i, hits: int, at: Vector2) -> void:
	if page == null or not page.has_pick():
		return
	_bp_ctx = {"off": off, "hits": hits, "g": at}
	_begin_bp_field("bp_hits", str(hits), at)
	field.placeholder_text = "hits"


## the page's DELETE: the same question the shelf menu asks — at once when nothing uses it
func _delete_listed(pname: String, at: Vector2) -> void:
	if page == null or not page.has_pick():
		return
	var kind := "song" if str(page.pick.get("kind", "")) == "song" else "global"
	_bp_ctx = {"kind": kind, "i": int(page.pick.get("i", 0)), "name": pname, "g": at}
	_run_shelf_menu("delete")


## a left click on the left panel's list: a blueprint picked for the page (a GLOBAL one too)
func _pick_listed(id: String, i: int) -> void:
	if id == "bp_global":
		if i >= 0 and i < shelf.glob.size():
			page.pick_global(i, false)
	elif i >= 0 and i < shelf.song.size():
		page.pick_song(str(shelf.song[i].name), false)
	_update_side()


# ---------- the menus ----------

## a right click on a use of a blueprint
func _on_use_menu(u: Dictionary, gpos: Vector2) -> void:
	if session == null or menu.visible:
		return
	_bp_ctx = {"use": u, "g": gpos}
	var n := bp.use_count(u.name)
	var rows: Array = [
		{"id": "edit", "label": "EDIT BLUEPRINT HERE", "sub": "its own mode, BLUEPRINT (F4)", "on": false},
		{"id": "unlink", "label": "UNLINK HERE", "sub": "this use becomes written notes", "on": false},
		{"id": "remove", "label": "REMOVE USE", "sub": "its notes go with it", "on": false},
		{"id": "select", "label": "SELECT ALL USES", "sub": "%d of them" % n, "on": false},
		{"id": "rename", "label": "RENAME BLUEPRINT", "sub": "", "on": false},
	]
	_menu_what = "use"
	menu.open_list(Rect2(gpos, Vector2(1.0, 1.0)), "BLUEPRINT  ·  %s" % str(u.name).to_upper(), rows, MakerLook.tint(u.pi))


func _run_use_menu(id: String) -> void:
	var u: Dictionary = _bp_ctx.get("use", {})
	if u.is_empty() or session.doc.pattern_named(u.name) == null:
		return
	match id:
		"edit":
			_open_blueprint(u.name)
		"unlink":
			if _cmd(bp.unlink(u)):
				_say("unlinked: the notes at %s are written notes now" % TkcPos.text(u.at))
		"remove":
			if _cmd(bp.remove(u)):
				_say("removed the use of %s at %s" % [u.name, TkcPos.text(u.at)])
		"select":
			var ats := bp.uses_of(u.name)
			canvas.set_use_sel(u.name, ats)
			_say("%d use%s of %s selected: Delete removes them, Esc lets go" % [ats.size(), "" if ats.size() == 1 else "s", u.name])
		"rename":
			_begin_bp_field("bp_rename", u.name, _bp_ctx.g)


## a right click on a shelf entry
func _on_shelf_menu(kind: String, i: int, gpos: Vector2) -> void:
	if session == null or menu.visible:
		return
	var items: Array = shelf.song if kind == "song" else shelf.glob
	if i < 0 or i >= items.size():
		return
	var it: Dictionary = items[i]
	_bp_ctx = {"kind": kind, "i": i, "name": it.name, "g": gpos}
	var rows: Array = [{"id": "rename", "label": "RENAME", "sub": "", "on": false}]
	if kind == "song":
		var n: int = it.uses
		rows.append({"id": "delete", "label": "DELETE", "sub": "not used" if n == 0 else "used %d time%s: asks" % [n, "" if n == 1 else "s"], "on": false})
		rows.append({"id": "to_global", "label": "SAVE TO GLOBAL", "sub": "a .tkb in the editor folder", "on": false})
	else:
		rows.append({"id": "delete", "label": "DELETE", "sub": "the file: asks", "on": false})
		rows.append({"id": "to_song", "label": "COPY INTO SONG", "sub": "the chart gets its own copy", "on": false})
	_menu_what = "shelf"
	menu.open_list(Rect2(gpos, Vector2(1.0, 1.0)), "%s  ·  %s" % ["SONG" if kind == "song" else "GLOBAL", str(it.name).to_upper()], rows, it.tint)


func _run_shelf_menu(id: String) -> void:
	var kind: String = _bp_ctx.get("kind", "")
	var i: int = _bp_ctx.get("i", -1)
	var name: String = _bp_ctx.get("name", "")
	match id:
		"rename":
			_begin_bp_field("bp_rename" if kind == "song" else "bp_rename_global", name, _bp_ctx.g)
		"delete":
			if kind == "song":
				var n := bp.use_count(name)
				if n == 0:
					if _cmd(bp.delete(name, "")):
						_say("deleted %s" % name)
					return
				dialog.ask("Delete blueprint", [
					"“%s” is used %d time%s in the chart." % [name, n, "" if n == 1 else "s"],
					"Unlink them (each becomes written notes) or remove them (their notes go too)?",
				], [["bpdel_unlink", "UNLINK THEM  (U)", KEY_U], ["bpdel_remove", "REMOVE THEM  (R)", KEY_R],
					["keep", "KEEP IT  (ESC)", KEY_ESCAPE]], hero)
			else:
				dialog.ask("Delete blueprint file", ["“%s” is a file in the editor folder: deleting it is final." % name,
					"The chart's own copies, if any, stay."], [["bpdel_file", "DELETE IT  (D)", KEY_D], ["keep", "KEEP IT  (ESC)", KEY_ESCAPE]], hero)
		"to_global":
			_save_song_global(name)
		"to_song":
			_import_global(i)


func _delete_blueprint(pname: String, how: String) -> void:
	if session == null:
		return
	_end_nudge()
	if _cmd(bp.delete(pname, how)):
		_say("deleted %s (%s)" % [pname, "its uses are written notes now" if how == "unlink" else "its uses went too"])


func _delete_global_file() -> void:
	var i: int = _bp_ctx.get("i", -1)
	if i < 0 or i >= shelf.glob.size():
		return
	var why := TkbFile.remove(shelf.glob[i].path)
	_load_global()
	_say("not deleted: " + why if why != "" else "deleted the file %s" % str(_bp_ctx.get("name", "")))


# ---------- the files of the global shelf ----------

func _save_song_global(pname: String) -> void:
	var r := bp.save_global(pname)
	if r.why != "":
		_say("not saved: " + r.why)
		return
	_load_global()
	_say("saved %s on the global shelf" % pname)


## A global blueprint copied into the chart (not placed): the song shelf gets it.
func _import_global(i: int) -> void:
	if i < 0 or i >= shelf.glob.size():
		return
	_end_nudge()
	var r := bp.import_global(shelf.glob[i].doc)
	if r.why != "":
		_say(r.why)
	elif r.had:
		_say("the chart has %s already" % r.name)
	else:
		_say("copied %s into the song: it is the chart's own now" % r.name)


# ---------- a name typed for a blueprint ----------

## the name field, over the pointer's place (`at`, screen coordinates)
func _begin_bp_field(id: String, text: String, at: Vector2) -> void:
	_close_field()
	_field_id = id
	field.text = text
	field.placeholder_text = "a name"
	field.size = Vector2(240.0, 34.0)
	field.position = Vector2(clampf(at.x - 20.0, 8.0, size.x - 250.0), clampf(at.y - 8.0, 8.0, size.y - 44.0))
	field.visible = true
	field.grab_focus()
	field.select_all()


func _apply_bp_field(id: String, text: String) -> void:
	if session == null:
		return
	text = text.strip_edges()
	match id:
		"bp_rename":
			var old: String = _bp_ctx.get("name", _bp_ctx.get("use", {}).get("name", ""))
			if _cmd(bp.rename(old, text)):
				_say("renamed %s to %s" % [old, text])
		"bp_hits":
			var bool_ok := text.is_valid_int() and text.strip_edges().to_int() >= 1
			if not bool_ok:
				_say("hits are a whole number, 1 or more")
				return
			page.set_hits(_bp_ctx.get("off", Vector2i(-1, 1)), text.strip_edges().to_int())
		"bp_rename_global":
			var i: int = _bp_ctx.get("i", -1)
			if i < 0 or i >= shelf.glob.size():
				return
			var doc: TkbDoc = (shelf.glob[i].doc as TkbDoc).clone()
			doc.name = text
			var r := TkbFile.store(doc)
			_load_global()
			_say("not renamed: " + r.why if r.why != "" else "renamed to %s" % text)
		"bp_save_sel":
			var r2 := bp.save_notes_global(_bp_ctx.get("positions", []), text)
			if r2.why != "":
				_say("not saved: " + r2.why)
			else:
				_load_global()
				_say("saved %s on the global shelf" % text)


# ---------- carrying ----------

## a drag out of the canvas began: the selection, or a use's name tape
func _on_canvas_pickup(kind: String, u: Dictionary) -> void:
	if session == null:
		canvas.cancel_drag()
		return
	if kind == "selection":
		var clip := session.edit.copy_notes(hand.picked)
		if clip.is_empty():
			canvas.cancel_drag()
			return
		var n := clip.size()
		_carry_begin({"src": "selection", "name": "%d NOTE%s" % [n, "" if n == 1 else "S"], "notes": clip, "tint": hero,
			"positions": hand.picked.duplicate()}, false)
	else:
		var p = session.doc.pattern_named(u.name)
		if p == null:
			canvas.cancel_drag()
			return
		_carry_begin({"src": "use", "name": u.name, "notes": p.notes, "tint": MakerLook.tint(u.pi), "use": u}, true)


## a drag out of a shelf began
func _on_shelf_pickup(kind: String, i: int) -> void:
	var items: Array = shelf.song if kind == "song" else shelf.glob
	if session == null or i < 0 or i >= items.size():
		shelf.cancel_carry()
		return
	var it: Dictionary = items[i]
	_carry_begin({"src": kind, "name": it.name, "notes": it.notes, "tint": it.tint, "index": i}, true)


## `ghost`: the canvas shows the notes at the snapped place
func _carry_begin(c: Dictionary, ghost: bool) -> void:
	_end_nudge()
	carry = c
	carry.g = Vector2.ZERO
	carry.hint = ""
	canvas.set_carry(c.duplicate() if ghost else {})
	drag_layer.queue_redraw()


func _carry_end() -> void:
	carry = {}
	shelf.hot = ""
	shelf.queue_redraw()
	canvas.set_carry({})
	drag_layer.queue_redraw()


## Esc, or a right click: put it down, nothing happens
func _carry_cancel() -> void:
	if carry.is_empty():
		return
	_carry_end()
	canvas.cancel_drag()
	shelf.cancel_carry()
	_say("dropped nothing")


## the shelf a screen point is over (and only the ones this carry may drop on)
func _carry_zone(gpos: Vector2) -> String:
	var r := shelf.get_global_rect()
	if carry.is_empty() or not r.has_point(gpos):
		return ""
	var z := shelf.zone_at(gpos - r.position)
	match str(carry.src):
		"song":
			return "global" if z == "global" else ""
		"global":
			return "song" if z == "song" else ""
		"selection":
			return z
	return ""


func _over_rows(gpos: Vector2) -> bool:
	return canvas.get_global_rect().has_point(gpos)


func _carry_move(gpos: Vector2, alt: bool) -> void:
	if carry.is_empty() or session == null:
		return
	carry.g = gpos
	var zone := _carry_zone(gpos)
	shelf.hot = zone
	if _over_rows(gpos):
		canvas.carry_over(gpos - canvas.get_global_rect().position, alt)
	else:
		canvas.carry_over(Vector2(-1.0, -1.0), alt)
	var hint := ""
	match str(carry.src):
		"song":
			hint = "SAVE TO GLOBAL" if zone == "global" else "DROP ON THE ROWS  ·  OR ON GLOBAL"
		"global":
			hint = "COPY INTO THE SONG" if zone == "song" else "DROP ON THE ROWS  ·  OR ON SONG"
		"selection":
			hint = {"song": "MAKE A BLUEPRINT OF THEM", "global": "SAVE AS A GLOBAL BLUEPRINT"}.get(zone, "DROP ON A SHELF")
		"use":
			hint = "DROP ON THE ROWS TO MOVE IT"
	carry.hint = hint
	drag_layer.queue_redraw()


func _carry_drop(gpos: Vector2, alt: bool) -> void:
	if carry.is_empty() or session == null:
		return
	_carry_move(gpos, alt)
	var c := carry
	var zone := _carry_zone(gpos)
	var at := TkcPos.NONE
	if _over_rows(gpos) and canvas.cur_row >= 0:
		at = canvas.cur_pos
	_carry_end()
	_end_nudge()
	match str(c.src):
		"song":
			if not TkcPos.is_none(at):
				if _cmd(bp.drop_song(c.name, at, alt)):
					_say("copied %s as written notes at %s" % [c.name, TkcPos.text(at)] if alt
						else "%s placed at %s: every use follows it" % [c.name, TkcPos.text(at)])
					canvas.reveal_pos(at)
			elif zone == "global":
				_save_song_global(c.name)
		"global":
			var doc: TkbDoc = shelf.glob[c.index].doc if c.index < shelf.glob.size() else null
			if doc == null:
				return
			if not TkcPos.is_none(at):
				if _cmd(bp.drop_global(doc, at, alt)):
					_say("copied %s as written notes at %s" % [c.name, TkcPos.text(at)] if alt
						else "%s copied into the song and placed at %s" % [c.name, TkcPos.text(at)])
					canvas.reveal_pos(at)
			elif zone == "song":
				_import_global(c.index)
		"selection":
			if zone == "song":
				var pname := session.edit.fresh_pattern_name()
				if _cmd(bp.make(c.positions, pname)):
					hand.clear_selection()
					_say("made %s: the notes are a use of it now (right click its entry to rename)" % pname)
			elif zone == "global":
				_bp_ctx = {"positions": c.positions, "g": gpos}
				_begin_bp_field("bp_save_sel", "", gpos - Vector2(120.0, 0.0))
		"use":
			if not TkcPos.is_none(at):
				if _cmd(session.edit.move_use(c.use.name, c.use.at, at)):
					_say("moved %s to %s" % [c.use.name, TkcPos.text(at)])


## what is carried, near the pointer when the rows' ghost is not showing it
func _paint_carry(ci: MakerLayer) -> void:
	if carry.is_empty() or carry.g == Vector2.ZERO:
		return
	if str(carry.src) != "selection" and canvas.cur_row >= 0 and _over_rows(carry.g):
		return  # the ghost on the rows says it
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	var w := 210.0
	var r := Rect2(carry.g + Vector2(16.0, 14.0), Vector2(w, 52.0))
	if r.end.x > size.x - 6.0:
		r.position.x = carry.g.x - w - 16.0
	if r.end.y > size.y - 6.0:
		r.position.y = size.y - 58.0
	ci.draw_rect(Rect2(r.position + Vector2(4.0, 4.0), r.size), Color(0, 0, 0, 0.5))
	ci.draw_rect(r, Color(ink, 0.97))
	ci.draw_rect(r, carry.tint, false, 2.0)
	UI.cut_text(ci, str(carry.name), r.position.x + 12.0, r.position.y + 17.0, w - 30.0, 12, paper, UI.BOLD)
	MakerShelf.paint_mini(ci, Rect2(r.position.x + 12.0, r.position.y + 21.0, w - 36.0, 14.0), carry.notes)
	UI.text(ci, str(carry.hint), Vector2(r.position.x + 12.0, r.position.y + 46.0), 9, Palette.PRINT_GREY, UI.CAPS)


# ---------- the radial ----------

func _open_radial() -> void:
	if radial.visible or session == null:
		return
	_end_nudge()
	canvas.cancel_drag()
	radial.size = size
	radial.open(get_local_mouse_position(), brush.cells, hero)
	canvas.ghost_on = false
	canvas.layer.queue_redraw()


## Q let go (`take`: the slice flicked toward is the brush) or the radial cancelled
func _close_radial(take: bool) -> void:
	if radial == null or not radial.visible:
		return
	var cells := radial.pick() if take else ""
	radial.close()
	canvas.ghost_on = true
	if cells != "":
		brush.set_cells(cells)
		_update_side()
		page.queue_redraw()
	if canvas.grid != null:
		canvas._update_cursor(canvas.get_local_mouse_position())
	canvas.layer.queue_redraw()


## P while the radial is open: the brush in hand goes on the pin slice under the mouse
func _pin_here() -> void:
	var why := radial.pin_here(brush.cells)
	_say("pinned %s" % brush.cells if why == "" else why)


# ---------- typing a value ----------

func _begin_field(id: String) -> void:
	var r := top.rect_of(id)
	var d := session.doc
	match id:
		"bpm":
			field.text = TkcDoc.fmt_decimal(d.tempos[0].bpm)
		"offset":
			field.text = _offset_ms_text(d)
		"name":
			field.text = d.name
		"brush":  # over the brush's card in the side panel
			field.text = brush.cells
			r = Rect2(_panel_rect().position + Vector2(0.0, 28.0) - top.position, Vector2(SIDE_W - 40.0, 0.0))
		"hits":  # beside the end of the balloon
			var written = canvas.hand.edit.note_at(_hits_at)
			var xy := canvas.xy_of(written.end if written != null else _hits_end)
			field.text = str(written.hits if written != null else hand.default_hits(_hits_at, _hits_end))
			if is_nan(xy.x):
				xy = Vector2(canvas.size.x * 0.5, canvas.size.y * 0.5)
			r = Rect2(canvas.position + xy + Vector2(14.0, -14.0) - top.position, Vector2(60.0, 0.0))
	if r.size == Vector2.ZERO and not id in ["brush", "hits"]:
		return
	_field_id = id
	field.position = top.position + r.position + Vector2(-6.0, -8.0)
	field.size = Vector2(maxf(r.size.x + 40.0, 110.0), 34.0)
	field.placeholder_text = "d k D K .  (. = rest)" if id == "brush" else ""
	field.visible = true
	field.grab_focus()
	field.select_all()


func _close_field() -> void:
	var id := _field_id
	_field_id = ""  # first: hiding the field loses its focus, which comes back here
	if field != null and field.visible:
		field.visible = false
	if id == "hits" and session != null:
		session.edit.end_group()  # the balloon and its hits are one step


func _apply_field(text: String) -> void:
	var id := _field_id
	if id.begins_with("bp_"):
		_close_field()
		_apply_bp_field(id, text)
		return
	if id.begins_with("tl_"):
		_close_field()
		if session != null:
			_end_nudge()
			var why := canvas.time.apply_value(id.substr(3), _bp_ctx.get("ctx", {}), text)
			if why != "":
				_say(why)
		return
	if id == "hits" and session != null:  # inside the step the balloon opened
		if text.strip_edges().is_valid_int() and text.strip_edges().to_int() >= 1:
			var n := text.strip_edges().to_int()
			_cmd(hand.set_hits(_hits_at, n))
		else:
			_say("hits are a whole number, 1 or more")
	_close_field()
	if session == null or id == "" or id == "hits":
		return
	_end_nudge()
	var d := session.doc
	match id:
		"brush":
			if brush.set_cells(text) != "":
				_say(MakerBrush.parse(text).why)
			else:
				_brush_changed()
		"bpm":
			if not text.is_valid_float():
				_say("a tempo is a number")
				return
			_cmd(session.edit.set_tempo(TkcPos.START, TkcDoc.norm_decimal(TkcNum.typed(text))))
		"offset":
			if not text.is_valid_float():
				_say("an offset is a number of milliseconds")
				return
			_cmd(session.edit.set_header("offset", int(round(TkcNum.typed(text) * float(d.rate) / 1000.0))))
		"name":
			_cmd(session.edit.set_header("name", text.strip_edges()))


# ---------- the tap tempo's card ----------

func _tap() -> void:
	tap.tap(Time.get_ticks_usec() / 1e6)
	_update_card()
	_update_info()


# ---------- a test play ----------

## P / TEST PLAY: the chart as it is now (unsaved edits too) in the real player, from the bar under
## the cursor, at the maker's playback speed. The maker writes a copy of the chart (never the chart
## itself) and main.gd plays that; Esc in the player comes back here, the chart and its undo
## history untouched, the playhead on the bar that was tried.
func test() -> void:
	if session == null or mode != "edit":
		return
	_end_nudge()
	_close_field()
	var bar_n := canvas.hover_bar()
	if bar_n <= 0:  # not over a row: the bar the playhead is in
		bar_n = maxi(1, grid.bar_beat_of_t(audio.now()).x)
	var why := session.write_test()
	if why != "":
		_say("test play: " + why)
		return
	audio.pause()  # the maker's sound stops; its playhead stays where it was
	test_play.emit(session.dir, session.test_path, bar_n, audio.speed, autoplay)


## A / AUTOPLAY: a test play hits every note itself, to hear a passage as the game plays it.
func toggle_autoplay() -> void:
	autoplay = not autoplay
	_say("autoplay on: a test play hits every note" if autoplay else "autoplay off: you play the test")
	_update_info()


## Back from the player (main.gd): the maker as it was (scroll, tool, brush, selection), the
## playhead on the bar that was tried, the test play's copy gone.
func back_from_test(bar_n := 1) -> void:
	if session == null:
		return
	session.drop_test()
	audio.pause()
	var at := clampi(bar_n, 1, TkcPos.BAR_CAP - 1)
	_seek(maxf(0.0, session.doc.time_of(Vector4i(at, 0, 0, 1))))
	_follow_row = -1
	_say("back from the test play, at bar %d" % at)
	_update_info()


## For main.gd: a test play that could not start says why, here (the screen is still on).
func say(text: String) -> void:
	_say(text)


# ---------- the chart's files: the menu ----------

## G / MENU: exporting and importing, as a list in the browser's menu style. Every way out needs a
## path: the folder to write into (editor/exports/ for an export, the song's folder for an import),
## and for an import the file to read. The file dialog asks for it; every function below also takes
## it as an argument, so a probe can run them without a dialog.
func open_files() -> void:
	if session == null or mode != "edit" or menu.visible:
		return
	var rows: Array = []
	for m in MENU:
		rows.append({"id": m[0], "label": m[1], "sub": m[2], "on": false})
	_menu_what = "main"
	menu.open_list(_menu_anchor(), "CHART FILES", rows, hero)


## where the menu drops from: the header's own FILES chip
func _menu_anchor() -> Rect2:
	var r := top.rect_of("menu")
	return r if r.size.x > 1.0 else Rect2(MakerTop.TAB_X, 0.0, 120.0, MakerTop.BAND_H)


## The song's folder: where an import goes (a chart lives beside its audio) and where the dialog
## looks first.
func _song_dir() -> String:
	if session == null:
		return ""
	return MakerSession.song_folder(session.dir) if session.dir != "" else session.audio_path.get_base_dir()


func _on_menu_pick(id: String) -> void:
	match _menu_what:
		"time":
			canvas.time.menu_pick(id, _bp_ctx.get("g", Vector2.ZERO))
		"use":
			_run_use_menu(id)
		"shelf":
			_run_shelf_menu(id)
		"main":
			_run_menu(id)
		"course":
			_ask_branch(int(id))
		"branch":
			_do_import_tja(id)
		"osu":
			_do_import_osu(int(id))


func _run_menu(id: String) -> void:
	match id:
		"tja_one":
			_pick_dir("EXPORT TJA — WHERE", MakerIo.exports_dir(), func(d): _do_export_tja(d, true))
		"tja_song":
			_pick_dir("EXPORT TJA — WHERE", MakerIo.exports_dir(), func(d): _do_export_tja(d, false))
		"osu_one":
			_pick_dir("EXPORT .OSU — WHERE", MakerIo.exports_dir(), func(d): _do_export_osu(d))
		"osz":
			_pick_dir("EXPORT .OSZ — WHERE", MakerIo.exports_dir(), func(d): _do_export_osz(d))
		"imp_tja":
			_pick_file("IMPORT TJA", PackedStringArray(["*.tja ; TJA charts"]), _song_dir(), _on_tja_file)
		"imp_osu":
			_pick_file("IMPORT .OSU / .OSZ", PackedStringArray(["*.osu, *.osz ; osu! beatmaps"]),
				_song_dir(), _on_osu_file)


## The name an export is written under: the song's title (a .tja, a .osz: one song), and for one
## chart also the difficulty's name.
func _file_base(one: bool) -> String:
	var t := session.doc.title
	return ("%s (%s)" % [t, session.doc.name]) if one else t


func _do_export_tja(folder: String, one: bool) -> void:
	var docs: Array = [session.doc]
	var warnings: Array = []
	if not one:
		var r := MakerIo.song_docs(session.dir, session.doc, session.path)
		if not r.ok:
			_report("EXPORT TJA", ["NOT WRITTEN  " + str(r.why)])
			return
		docs = r.docs
		warnings = r.warnings
	_report_io("EXPORT TJA", MakerIo.export_tja(docs, folder, _file_base(one)), warnings)


func _do_export_osu(folder: String) -> void:
	_report_io("EXPORT .OSU", MakerIo.export_osu(session.doc, folder, _file_base(true)), [])


func _do_export_osz(folder: String) -> void:
	var r := MakerIo.song_docs(session.dir, session.doc, session.path)
	if not r.ok:
		_report("EXPORT .OSZ", ["NOT WRITTEN  " + str(r.why)])
		return
	_report_io("EXPORT .OSZ", MakerIo.export_osz(r.docs, session.audio_path, folder, _file_base(false)),
		r.warnings)


func _on_tja_file(path: String) -> void:
	var r := MakerIo.tja_pick_list(path)
	if not r.ok:
		_report("IMPORT TJA", ["NOT READ  " + str(r.why)])
		return
	_imp = {"path": path, "courses": r.courses}
	var rows: Array = []
	for i in r.courses.size():
		var c: Dictionary = r.courses[i]
		var sub := "LV %s" % str(c.level)
		if not c.branches.is_empty():
			sub += "  ·  " + " ".join(c.branches)
		rows.append({"id": str(i), "label": "%s  ·  %s" % [str(c.name), str(c.kind)], "sub": sub, "on": false})
	_menu_what = "course"
	menu.open_list(_menu_anchor(), "IMPORT TJA — WHICH COURSE", rows, hero)


## A course was picked: a chart with branches asks which of them, as the importer does.
func _ask_branch(i: int) -> void:
	var courses: Array = _imp.get("courses", [])
	if i < 0 or i >= courses.size():
		return
	_imp["course"] = i
	var br: Array = courses[i].branches
	if br.size() <= 1:
		_do_import_tja(str(br[0]) if br.size() == 1 else "M")
		return
	var rows: Array = []
	for b in br:
		rows.append({"id": str(b), "label": str(MakerScreen.BRANCH_WORD.get(b, b)), "sub": "the " + str(b) + " branch", "on": false})
	_menu_what = "branch"
	menu.open_list(_menu_anchor(), "IMPORT TJA — WHICH BRANCH", rows, hero)


## The branch picked: where the chart goes (the song's folder unless another is picked), then it is
## made there.
func _do_import_tja(branch: String) -> void:
	_imp["branch"] = branch
	_pick_dir("IMPORT TJA — WHERE", _song_dir(), func(folder): _import_tja(folder))


func _import_tja(folder: String) -> void:
	var courses: Array = _imp.get("courses", [])
	var i: int = int(_imp.get("course", 0))
	if i < 0 or i >= courses.size():
		return
	var res := MakerIo.import_tja(str(_imp.path), str(courses[i].name), str(_imp.get("branch", "M")), folder)
	_report_io("IMPORT TJA", res, [])
	if res.ok:
		saved.emit(session.dir)  # the folder has a chart the song list has not seen


func _on_osu_file(path: String) -> void:
	var r := MakerIo.osu_pick_list(path)
	if not r.ok:
		_report("IMPORT .OSU / .OSZ", ["NOT READ  " + str(r.why)])
		return
	_imp = {"path": path, "items": r.items}
	var rows: Array = []
	for i in r.items.size():
		var it: Dictionary = r.items[i]
		var sub: String = str(it.by)
		if str(it.song) != "":
			sub = str(it.song) if sub == "" else "%s  ·  %s" % [it.song, sub]
		rows.append({"id": str(i), "label": str(it.name), "sub": sub, "on": false})
	_menu_what = "osu"
	menu.open_list(_menu_anchor(), "IMPORT .OSU / .OSZ — WHICH DIFFICULTY", rows, hero)


## The difficulty picked: where the chart goes (the song's folder unless another is picked), then it
## is made there.
func _do_import_osu(i: int) -> void:
	_imp["pick"] = i
	_pick_dir("IMPORT .OSU / .OSZ — WHERE", _song_dir(), func(folder): _import_osu(folder))


func _import_osu(folder: String) -> void:
	var res := MakerIo.import_osu(str(_imp.get("path", "")), int(_imp.get("pick", 0)), folder)
	_report_io("IMPORT .OSU / .OSZ", res, [])
	if res.ok:
		saved.emit(session.dir)


## What an export or an import did, and every warning the converters gave: a list to read, so
## nothing is lost on the way out.
func _report_io(title: String, res: Dictionary, extra: Array) -> void:
	var lines: Array = []
	lines.append(("WROTE  " + str(res.path)) if res.ok else ("NOT WRITTEN  " + str(res.why)))
	lines.append_array(extra)
	lines.append_array(res.get("warnings", []))
	_report(title, lines)


func _report(title: String, lines: Array) -> void:
	var warns := maxi(0, lines.size() - 1)
	var tail := "NO WARNINGS" if warns == 0 else "%d WARNING%s" % [warns, "" if warns == 1 else "S"]
	menu.open_read(_menu_anchor(), "%s  ·  %s" % [title, tail], lines, hero)


# ---------- the file dialog ----------

## The file dialog, for a file: `cb` gets the path picked. `start` is the folder it opens in.
func _pick_file(what: String, filters: PackedStringArray, start: String, cb: Callable) -> void:
	_pick_cb = cb
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.filters = filters
	_file_dialog.title = what
	if start != "" and DirAccess.dir_exists_absolute(start):
		_file_dialog.current_dir = start
	_file_dialog.popup_centered_ratio(0.7)


## The file dialog, for a folder: `cb` gets the folder picked.
func _pick_dir(what: String, start: String, cb: Callable) -> void:
	_pick_cb = cb
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_file_dialog.title = what
	if start != "" and DirAccess.dir_exists_absolute(start):
		_file_dialog.current_dir = start
	_file_dialog.popup_centered_ratio(0.7)


func _on_picked(path: String) -> void:
	var cb := _pick_cb
	_pick_cb = Callable()
	if cb.is_valid():
		cb.call(path)


# ---------- the keys ----------

## The middle button pans the rows, as in most editors: hold it and drag over the rows or over the
## shelves beside them (the canvas runs it: grab_start / grab_move / grab_end). It never places,
## selects or deletes anything.
func _input(event: InputEvent) -> void:
	if mode != "edit" or session == null or canvas == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		if event.pressed:
			if menu.visible or dialog.visible or not canvas.grab.is_empty():
				return
			var gp: Vector2 = event.global_position
			if Rect2(canvas.global_position, canvas.size).has_point(gp) or Rect2(shelf.global_position, shelf.size).has_point(gp):
				_end_nudge()
				canvas.grab_start(gp)
				_set_grab_cursor(true)
				get_viewport().set_input_as_handled()
		elif not canvas.grab.is_empty():
			canvas.grab_end()
			_set_grab_cursor(false)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and not canvas.grab.is_empty():
		canvas.grab_move(event.global_position)
		get_viewport().set_input_as_handled()


## the shelves show the grabbing hand too while a pan is held (the canvas does its own)
func _set_grab_cursor(on: bool) -> void:
	shelf.mouse_default_cursor_shape = Control.CURSOR_DRAG if on else Control.CURSOR_ARROW


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	if not event.pressed:  # what happens when a key is let go: Q takes the radial's slice
		if event.keycode == KEY_Q and mode == "edit":
			_close_radial(true)
		elif event.keycode == KEY_SHIFT:
			canvas.set_shift(false)
		return
	if event.keycode == KEY_SHIFT:
		canvas.set_shift(true)  # the ghost goes big while it is held
		return
	if dialog.visible:
		dialog.key(event)
		accept_event()
		return
	if menu.visible:
		menu.key(event)
		accept_event()
		return
	if mode == "choose":
		if chooser.key(event):
			accept_event()
		return
	if mode != "edit" or session == null:
		return
	if _field_id != "":
		if event.keycode == KEY_ESCAPE:
			_close_field()
			accept_event()
		return
	if mode_name == "blueprint" and page.key(event):
		accept_event()
		return
	var ctrl: bool = event.ctrl_pressed or event.meta_pressed
	var used := true
	if radial.visible:  # while the radial is open it has the keys
		match event.keycode:
			KEY_ESCAPE:
				_close_radial(false)
			KEY_P:
				_pin_here()
		accept_event()
		return
	match event.keycode:
		KEY_ESCAPE:
			_escape()
		KEY_TAB:
			if not event.echo:
				_set_mode(MakerModes.step(mode_name, -1 if event.shift_pressed else 1))
		KEY_F1, KEY_F2, KEY_F3, KEY_F4:
			if not event.echo and not ctrl:
				_set_mode(MakerModes.ORDER[event.keycode - KEY_F1])
			else:
				used = false
		KEY_SPACE:
			if not event.echo:
				_toggle_play(event.shift_pressed)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
			if not ctrl:
				_set_snap_index(event.keycode - KEY_1)
			else:
				used = false
		KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6, KEY_KP_7, KEY_KP_8:
			_set_snap_index(event.keycode - KEY_KP_1)
		KEY_T:
			if not event.echo and not ctrl:
				_tap()
		KEY_ENTER, KEY_KP_ENTER:
			if not event.echo:
				_apply_tap()
		KEY_M:
			if not event.echo and not ctrl:
				audio.set_metronome(not audio.metronome)
				page.set_look(hero, snap, audio.metronome)
				_update_info()
		KEY_G:
			if not event.echo and not ctrl:
				open_files()
		KEY_P:
			if not event.echo and not ctrl:
				test()
		KEY_A:
			if not event.echo and not ctrl:
				toggle_autoplay()
			else:
				used = false
		KEY_B:
			if not event.echo and not ctrl:
				if event.shift_pressed:
					_set_bar_one()
				else:
					_toggle_tool("balloon")
		KEY_R:
			if not event.echo and not ctrl:
				_toggle_tool("roll")
			else:
				used = false
		KEY_Q:
			if not event.echo and not ctrl:
				_open_radial()
			else:
				used = false
		KEY_F:
			if not event.echo and not ctrl:
				_swap_brush()
			else:
				used = false
		KEY_SLASH:
			if not event.echo and not ctrl:
				_begin_field("brush")
		KEY_DELETE, KEY_BACKSPACE:
			if not event.echo:
				_delete_selection()
		KEY_C:
			if ctrl:
				_copy()
			else:
				used = false
		KEY_V:
			if ctrl:
				_paste()
			else:
				_toggle_preview()
		KEY_MINUS, KEY_KP_SUBTRACT:
			_set_zoom(canvas.zoom_i - 1)
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			_set_zoom(canvas.zoom_i + 1)
		KEY_LEFT, KEY_RIGHT:
			# the offset nudge is TIMING's (bar 1's line is what moves): in another mode the arrows
			# are not a chart edit, so NOTES placing notes cannot move bar 1 by accident
			if mode_name != "timing":
				used = false
			elif event.keycode == KEY_LEFT:
				_nudge(-10 if event.shift_pressed else -1)
			else:
				_nudge(10 if event.shift_pressed else 1)
		KEY_UP:
			canvas.scroll_to_row(canvas.scroll_target - 1.0)
		KEY_DOWN:
			canvas.scroll_to_row(canvas.scroll_target + 1.0)
		KEY_PAGEUP:
			canvas.scroll_to_row(canvas.scroll_target - float(canvas.view_rows - 1))
		KEY_PAGEDOWN:
			canvas.scroll_to_row(canvas.scroll_target + float(canvas.view_rows - 1))
		KEY_HOME:
			canvas.scroll_to_row(0.0)
		KEY_END:
			canvas.scroll_to_row(float(grid.nrows - 1))
		KEY_Z:
			if ctrl and event.shift_pressed:
				_redo()
			elif ctrl:
				_undo()
			else:
				used = false
		KEY_Y:
			if ctrl:
				_redo()
			else:
				used = false
		KEY_S:
			if ctrl:
				save()
			else:
				used = false
		_:
			used = false
	if used:
		accept_event()


# ---------- leaving ----------

## Esc puts down what is in hand, one thing at a time: a drag, the tool, the selection; then it leaves
func _escape() -> void:
	if mode_name == "sections" and sections != null and sections.drag_active:
		sections.cancel_drag()
	elif not carry.is_empty():
		_carry_cancel()
	elif not canvas.drag.is_empty() or not canvas.time.drag.is_empty():
		canvas.cancel_drag()
	elif not canvas.use_sel.is_empty():
		canvas.set_use_sel("", [])
		_say("no uses selected")
	elif canvas.tool != "brush":
		_set_tool("brush")
	elif hand.has_selection():
		hand.clear_selection()
		_update_side()
		canvas.layer.queue_redraw()
	else:
		_try_leave()


func _try_leave() -> void:
	if session != null and session.dirty():
		dialog.ask("Unsaved changes", ["“%s” has changes that are not saved." % session.doc.name],
				[["save", "SAVE  (S)", KEY_S], ["discard", "DISCARD  (D)", KEY_D], ["keep", "KEEP EDITING  (ESC)", KEY_ESCAPE]], hero)
		return
	_leave()


func _on_dialog(id: String) -> void:
	match id:
		"save":
			if save():
				_leave()
		"discard":
			_leave()
		"autosave_restore":
			_take_autosave(true, false)
		"autosave_drop":
			_take_autosave(false, true)
		"autosave_keep":
			_take_autosave(false, false)
		"bpdel_unlink":
			_delete_blueprint(str(_bp_ctx.get("name", "")), "unlink")
		"bpdel_remove":
			_delete_blueprint(str(_bp_ctx.get("name", "")), "remove")
		"bpdel_file":
			_delete_global_file()
		"accept_use":
			_apply_suggestion()
		"accept_no":
			_say("the suggestion is only a reading: nothing was changed")


## The autosave question's answer: `restore` puts its edits in (before the maker builds itself
## around the chart), `drop` deletes the file. Either way the session begins on the chart file.
func _take_autosave(restore: bool, drop: bool) -> void:
	var s: MakerSession = _ask.get("session", null)
	var a: Dictionary = _ask.get("auto", {})
	_ask = {}
	if s == null:
		return
	if restore and a.has("doc"):
		s.restore_autosave(a.doc)
	if drop:
		MakerIo.drop_autosave(s.doc.id)
	begin(s)
	if restore:
		_say("restored the autosave: Ctrl+S writes it into the chart")
