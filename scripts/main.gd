extends Node
## Screens: song browser -> player / calibration, with a settings panel (F4) over the browser.
## The way a page comes in says where you are going (transition.gd): the play flow goes sideways (browser ->
## play -> run page, and back); the tool pages go vertically from the browser: Progress and Diagnose (your
## data) are pulled down from the top, Skins, Calibrate and Settings (setting things up) rise from the bottom.
## Leaving a page reverses the way it came.
##
## Command line (after --): --song ID [--course Oni] [--from M --to M --speed X]  play directly
##   --calibrate  open calibration   --progress  open the progress screen   --skin VALUE   --fps N   and test options (settings.gd)

var catalog: Array = []
var player: Player
var calib: Calibrate
var browser: Browser
var skin_page: SkinPage
var practice_page: PracticePage
var _loop_opts := {}  ## LOOP on the practice page: the part a finished run starts again
var _from_practice := false  ## the run was started on the practice page: it goes back there, never to the run page
var progress_page: RunPage
var transition: Transition
var _loading := false  ## a song is loading on a worker
var diagnose_page: DiagnosePage
var _diagnose_from := ""  ## the screen to go back to
var _run_way := "side"  ## how the run page was opened: "side" (after a song) or "top" (Progress): leaving reverses it
var skin_value := "builtin"  ## the base skin in use
var skin_dialog: FileDialog
# hot reload: the library is watched while the game runs (see _watch)
const KNOWN_FILE := "user://known_songs.json"
var known := {}  ## song folders already announced (or there at the first launch)
var unknown_dirs := {}  ## folders that turned out not to be songs: not parsed again
var fresh: Array = []  ## new songs not yet acknowledged, newest last
var _scan_task := -1  ## a batch of songs being built (a group task, Catalog.build)
var _scan_queue: Array = []  ## song folders waiting to be built
var _queued := {}  ## folders queued or being built
var _scan_out: Array = []  ## the batch's results, one slot each
var _scan_total := 0  ## folders queued since the queue was last empty (for the progress line)
var _scan_done := 0
var _scan_timer: Timer
var _cache_dirty := false  ## songs were built or removed since the catalog was last saved
var songs_cat: Catalog  ## the game's own song list (G-011): the cache and where each song is
var _scan_label: Label  ## "Reading songs 340 / 2,477"
var _empty_panel: Control  ## no songs at all: where to find some
var folder_dialog: FileDialog
const SCAN_BATCH := 64  ## songs built per group task: ~1 s on 4 cores, then the list grows
var _list_task := -1  ## the folder and cover listing (see _watch)
var _tkc_task := -1  ## the library's own charts, read on a worker (see _build_tkc_scan)
var _tkc_result := {}
var _tkc_timer: Timer
var _saved_tasks: Array = []  ## workers reading a saved chart's folder (see _on_maker_saved)
var _list_result := {}
var _last_dirs := PackedStringArray()
var _scan_mutex := Mutex.new()
var notice: Button
var maker: MakerScreen  ## the chart maker (scripts/maker/maker_screen.gd)
var stats: Stats
var _test := {}  ## a test play from the maker is running: {bar, autoplay, history, noreport}
var _quitting := false
const QUIT_WAIT := 0.15  ## s between stopping the sound and quitting (a few mixes)
const TEST_RUNS := "user://testplay"  ## where a test play's record goes (and is deleted from)


func _ready() -> void:
	get_tree().auto_accept_quit = false  # see _notification
	Input.use_accumulated_input = false  # every key event on its own, as it arrives
	# Input is read once per loop, so the loop runs fast with vsync off. On native Wayland
	# (the project's display driver) the compositor still shows only whole frames, the newest
	# at each refresh, so this doesn't tear; through X11/XWayland it can judder.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# the loop rate (default 1000 Hz) is set in Settings.apply_pacing
	_apply_fullscreen()
	get_window().title = "Taiko Practice"
	NoteLog.song_path = Settings.song_path  # where a report's song is, whichever folder holds it
	songs_cat = Catalog.new()
	var opened := songs_cat.open()  # the cached songs still as they are on disk; the rest is built below
	catalog = opened.songs
	for d in opened.empty:
		unknown_dirs[d] = true

	player = Player.new()
	player.visible = false
	player.exited.connect(_show_browser)
	player.finished.connect(_on_finished)
	add_child(player)
	calib = Calibrate.new()
	calib.visible = false
	calib.done.connect(_close_tool.bind(Vector2.DOWN))
	add_child(calib)
	browser = Browser.new()
	browser.play.connect(func(s, c, stream):
		player.autoplay = browser.autoplay or Settings.args.has("autoplay")  # AUTO by PLAY
		_loop_opts = {}
		_from_practice = false
		_play(s, c, _practice_opts(), stream, browser))
	browser.calibrate.connect(_calibrate)
	browser.settings.connect(_toggle_settings)
	browser.skins.connect(_open_skin_page)
	browser.progress.connect(_open_progress)
	browser.diagnose.connect(func(song, c): _open_diagnose(song, c, -1.0, "browser", "", true))
	browser.open_maker.connect(_open_maker)
	add_child(browser)
	skin_page = SkinPage.new()
	skin_page.visible = false
	skin_page.done.connect(_close_tool.bind(Vector2.DOWN))
	skin_page.base_picked.connect(func(v): _use_skin(v))
	skin_page.part_picked.connect(_on_part_picked)
	skin_page.load_requested.connect(func(dir): _on_skin_picked_dialog(dir))
	skin_page.song_wanted.connect(_skin_song)
	add_child(skin_page)
	practice_page = PracticePage.new()
	practice_page.visible = false
	practice_page.browser = browser
	practice_page.done.connect(_close_tool.bind(Vector2.DOWN))
	practice_page.play.connect(_practice_play)
	add_child(practice_page)
	browser.practice_page.connect(_open_practice)
	maker = MakerScreen.new()
	maker.visible = false
	maker.done.connect(_close_tool.bind(Vector2.DOWN))
	maker.saved.connect(_on_maker_saved)
	maker.test_play.connect(_on_maker_test_play)
	add_child(maker)
	progress_page = RunPage.new()
	progress_page.browser = browser
	progress_page.visible = false
	progress_page.done.connect(_leave_run_page)
	progress_page.play.connect(func(d, c, o): _on_page_play(d, c, o, progress_page))
	progress_page.diagnose.connect(func(song, c, t, l): _open_diagnose(song, c, t, "run", l))
	diagnose_page = DiagnosePage.new()
	diagnose_page.browser = browser
	diagnose_page.visible = false
	diagnose_page.done.connect(func():
		if _diagnose_from == "run":
			progress_page.visible = true
		else:
			_close_tool(Vector2.UP))
	diagnose_page.play.connect(func(d, c, o): _on_page_play(d, c, o, diagnose_page))
	add_child(progress_page)
	add_child(diagnose_page)
	transition = Transition.new()
	add_child(transition)
	browser.setup(catalog.duplicate())  # its own list: add_songs/remove_songs keep it in step
	_load_known()
	_build_notice()
	var timer := Timer.new()
	timer.wait_time = 3.0
	timer.timeout.connect(_watch)
	add_child(timer)
	timer.start()
	_scan_timer = Timer.new()
	_scan_timer.wait_time = 0.2
	_scan_timer.timeout.connect(_poll_scan)
	add_child(_scan_timer)
	_build_scan_ui()
	_last_dirs = songs_cat.dirs
	_diff_library(songs_cat.dirs, songs_cat.where)  # new and changed songs, built now
	Settings.song_folders_changed.connect(_on_folders_changed)
	get_window().files_dropped.connect(_on_files_dropped)
	_watch()
	_build_tkc_scan()  # and every folder's own .tkc charts (G-006)
	_build_settings()
	stats = Stats.new()
	stats.extra = player.stats_lines
	add_child(stats)
	stats.show_stats(Settings.get_v("stats"))
	_use_skin(str(Settings.args.get("skin", Settings.get_v("skin"))), not Settings.args.has("skin"))  # --skin: this run only

	var a := Settings.args
	if a.has("diagnose"):  # --diagnose [--song ID --course NAME]: the diagnose page
		var found_d = catalog.filter(func(s): return str(int(s.id)) == str(a.get("song", "")) or s.dir == str(a.get("song", "")))
		_open_diagnose(found_d[0] if found_d.size() else {}, str(a.get("course", Settings.get_v("course"))), -1.0, "browser")
		return  # (no pull: nothing to pull over)
	if a.has("progress"):  # --progress [--song ID --course NAME]: the progress screen
		var found = catalog.filter(func(s): return str(int(s.id)) == str(a.get("song", "")) or s.dir == str(a.get("song", "")))
		_open_progress(found[0] if found.size() else {}, str(a.get("course", Settings.get_v("course"))), false)
		return
	if a.has("song"):
		var entry = catalog.filter(func(s): return str(int(s.id)) == str(a.song) or s.dir == str(a.song))
		if entry.size():
			_play(entry[0], str(a.get("course", Settings.get_v("course"))),
				{"from": int(a.get("from", 1)), "to": int(a.get("to", 0)), "speed": float(a.get("speed", 1.0))})
			return
	if a.has("calibrate"):
		_calibrate(false)
		return
	_show_browser()


# ---------- hot reload ----------

## Every 3 s: new song folders in taiko_library are parsed in the background and added to
## the browser (with a notice that stays until clicked); removed ones go; covers rescan.
## Every few seconds: pick up new covers and new or removed song folders. The listing is done
## on a worker (a library of thousands of folders took ~46 ms here, a visible hitch every 3 s)
## and only when it differs from the last one is anything worked out on the main thread. Not
## while a song is playing.
func _watch() -> void:
	if player.visible:
		return
	if _list_task != -1:
		if not WorkerThreadPool.is_task_completed(_list_task):
			return
		WorkerThreadPool.wait_for_task_completion(_list_task)
		_list_task = -1
		_scan_mutex.lock()
		var listing := _list_result
		_list_result = {}
		_scan_mutex.unlock()
		browser.apply_cover_scan(listing.covers)
		if listing.dirs != _last_dirs or listing.where != songs_cat.where:
			_last_dirs = listing.dirs
			_diff_library(listing.dirs, listing.where)
	var folders := Settings.song_folders()
	_list_task = WorkerThreadPool.add_task(func():
		var r := Catalog.listing(folders)
		r.covers = Browser.scan_covers()
		_scan_mutex.lock()
		_list_result = r
		_scan_mutex.unlock())


## `where`: song folder name -> the song folder holding it (Catalog.listing). A song now found in
## another folder (one was removed, and another has the same name) is built again from there.
func _diff_library(dirs: PackedStringArray, where: Dictionary) -> void:
	var moved := {}
	for d in where:
		if songs_cat.where.has(d) and songs_cat.where[d] != where[d]:
			moved[d] = true
			unknown_dirs.erase(d)
			songs_cat.stamps.erase(d)
	songs_cat.where = where
	songs_cat.dirs = dirs
	Settings.set_song_roots(where)
	var have := {}
	for s in catalog:
		have[s.dir] = true
	var on_disk := {}
	var todo: Array = []
	var from_cache: Array = []
	for d in dirs:
		if not moved.has(d):
			on_disk[d] = true
		if (moved.has(d) or not have.has(d)) and not unknown_dirs.has(d) and not _queued.has(d):
			var c := songs_cat.cached(d)  # a folder added back, or found again: from the cache when it can be
			if c.is_empty():
				todo.append(d)
				_queued[d] = true
			else:
				from_cache.append([d, c.entry, c.stamp])
	var gone := have.keys().filter(func(d): return not on_disk.has(d))
	if gone.size():
		catalog = catalog.filter(func(s): return on_disk.has(s.dir))
		fresh = fresh.filter(func(s): return on_disk.has(s.dir))
		browser.remove_songs(gone)
		_update_notice()
		_cache_dirty = true
	for d in unknown_dirs.keys():
		if not where.has(d):
			unknown_dirs.erase(d)
			_cache_dirty = true
	if from_cache.size():
		_take(from_cache)
	if todo.size():
		if _scan_queue.is_empty() and _scan_task == -1:
			_scan_total = 0
			_scan_done = 0
		_scan_queue.append_array(todo)
		_scan_total += todo.size()
		_scan_timer.start()
	_poll_scan()


## The song builds, a batch at a time on every core but one (Catalog.build, ~55 ms a song): each
## batch's songs join the list as it finishes, so a first start fills the list as it goes. No new
## batch starts while a song is playing. When the queue is empty the catalog is saved.
func _poll_scan() -> void:
	if _scan_task != -1:
		if not WorkerThreadPool.is_group_task_completed(_scan_task):
			return
		WorkerThreadPool.wait_for_group_task_completion(_scan_task)  # done; this releases it
		_scan_task = -1
		_scan_mutex.lock()
		var built := _scan_out.duplicate()
		_scan_mutex.unlock()
		_scan_done += built.size()
		for r in built:
			if r is Array:
				_queued.erase(r[0])
		_take(built.filter(func(r): return r is Array and songs_cat.where.has(r[0])))
	if not _scan_queue.is_empty() and not player.visible:
		var batch := _scan_queue.slice(0, SCAN_BATCH)
		_scan_queue = _scan_queue.slice(SCAN_BATCH)
		_scan_out.clear()
		_scan_out.resize(batch.size())
		_scan_task = WorkerThreadPool.add_group_task(func(i: int):
			var r := Catalog.build(batch[i])
			_scan_mutex.lock()
			_scan_out[i] = r
			_scan_mutex.unlock(), batch.size(), maxi(1, OS.get_processor_count() - 1))
	elif _scan_task == -1:
		if _scan_queue.is_empty():
			_scan_timer.stop()
			if _cache_dirty:
				songs_cat.save(catalog, unknown_dirs)
				_cache_dirty = false
	_update_scan_ui()


## Every song folder's own charts (.tkc, G-006) are read on a worker: 2,475 folders, most with
## none, and Library caches each read by path and mtime. A fast timer attaches them to the
## entries and stops itself, so each song shows its charts a moment after the list is up.
func _build_tkc_scan() -> void:
	var dirs: Array = []
	for s in catalog:  # a copy: the worker must not walk the list the main thread adds to
		dirs.append(str(s.dir))
	_tkc_task = WorkerThreadPool.add_task(func():
		var out := {}
		for d in dirs:
			out[d] = Library.charts_in(d)
		_scan_mutex.lock()
		_tkc_result = out
		_scan_mutex.unlock())
	_tkc_timer = Timer.new()
	_tkc_timer.wait_time = 0.1
	_tkc_timer.timeout.connect(_take_tkc)
	add_child(_tkc_timer)
	_tkc_timer.start()


func _take_tkc() -> void:
	if _tkc_task == -1:
		_tkc_timer.stop()
		return
	if not WorkerThreadPool.is_task_completed(_tkc_task):
		return
	WorkerThreadPool.wait_for_task_completion(_tkc_task)  # done; this releases it
	_tkc_task = -1
	_scan_mutex.lock()
	var charts := _tkc_result
	_tkc_result = {}
	_scan_mutex.unlock()
	var n := 0
	for d in charts:
		n += charts[d].size()
	browser.set_tkc(charts)
	print("library: %d charts of their own found in %d song folders" % [n, charts.size()])


func _take(built: Array) -> void:
	var added: Array = []
	for pair in built:
		songs_cat.stamps[pair[0]] = pair[2]
		_cache_dirty = true
		if pair[1].is_empty():
			unknown_dirs[pair[0]] = true  # no playable chart (yet): skip it from now on
			continue
		catalog.append(pair[1])
		added.append(pair[1])
		if not known.has(pair[0]):
			fresh.append(pair[1])
	if added.size():
		browser.add_songs(added)
		_update_notice()
		print("library: added %s" % ", ".join(added.map(func(s): return s.dir)))


func _load_known() -> void:
	if FileAccess.file_exists(KNOWN_FILE):
		for d in JSON.parse_string(FileAccess.get_file_as_string(KNOWN_FILE)):
			known[d] = true
		return
	for d in songs_cat.dirs:  # first launch: nothing is "new"
		known[d] = true
	_save_known()


func _save_known() -> void:
	var f := FileAccess.open(KNOWN_FILE, FileAccess.WRITE)
	f.store_string(JSON.stringify(known.keys()))
	f.close()


## top-right notice on every screen; stays until clicked
func _build_notice() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	notice = Button.new()
	notice.visible = false
	notice.focus_mode = Control.FOCUS_NONE
	notice.add_theme_font_size_override("font_size", 17)
	notice.pressed.connect(_open_fresh)
	layer.add_child(notice)
	Palette.changed.connect(_style_notice)
	_style_notice()


func _style_notice() -> void:
	for state in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(Palette.bg.darkened(0.3).lightened(0.08 if state == "hover" else 0.0), 0.96)
		sb.border_color = Palette.accent
		sb.set_border_width_all(1)
		sb.shadow_size = 18
		sb.shadow_color = Color(0, 0, 0, 0.5)
		sb.set_content_margin_all(14)
		notice.add_theme_stylebox_override(state, sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		notice.add_theme_color_override(c, Palette.paper)


func _update_notice() -> void:
	notice.visible = fresh.size() > 0
	if not notice.visible:
		return
	var last: Dictionary = fresh[-1]
	notice.text = ("★  New song added: %s" % last.title) if fresh.size() == 1 else ("★  %d new songs added (latest: %s)" % [fresh.size(), last.title])
	notice.text += "\n     click to show it"
	notice.reset_size()
	notice.position = Vector2(get_viewport().get_visible_rect().size.x - notice.size.x - 20, 20)


func _open_fresh() -> void:
	if fresh.is_empty():
		notice.visible = false
		return
	var last: Dictionary = fresh[-1]
	for s in fresh:
		known[s.dir] = true
	_save_known()
	fresh.clear()
	_update_notice()
	if browser.visible:
		browser.focus_song(last.dir)
	else:
		browser.pending_focus = last.dir  # shown when back in the browser


## The chart maker asked for (a song, or none): it rises from the bottom, as the other pages that set
## things up do, and sinks back when it is left (maker.done).
func _open_maker(song) -> void:
	var entry = song if song is Dictionary else null
	transition.pull(func():
		if settings_open:
			_set_settings(false)
		browser.visible = false
		player.visible = false
		maker.open(entry), _swipe_colors(browser.cover_for(str(entry.get("dir", ""))) if entry != null else browser.current_cover()), Vector2.UP)


## A chart was saved into a song folder: the song list shows it at once (the charts of that folder
## are read again), and a folder that is new, or had no chart until now, is looked at again by the
## next library check (it was marked "no playable chart" when it held only the audio).
func _on_maker_saved(dir: String) -> void:
	unknown_dirs.erase(dir)
	_last_dirs = PackedStringArray()  # the library's folder list is compared again
	if not _entry_by_dir(dir).is_empty():
		_read_saved(dir)
	elif not known.has(dir):
		known[dir] = true  # a song the maker made: not announced as a new song
		_save_known()
	_watch()  # the check now, not at its next tick


## The charts of one folder, read on a worker (each cold .tkc costs ~8 ms: its notes are read
## for the numbers); the list is updated when it is done, a moment after the save.
func _read_saved(dir: String) -> void:
	_saved_tasks = _saved_tasks.filter(func(t):
		if not WorkerThreadPool.is_task_completed(t):
			return true
		WorkerThreadPool.wait_for_task_completion(t)  # done; this releases it
		return false)
	_saved_tasks.append(WorkerThreadPool.add_task(func():
		_took_saved.call_deferred(dir, Library.charts_in(dir))))


func _took_saved(dir: String, charts: Array) -> void:
	if not _entry_by_dir(dir).is_empty():  # the song may be gone by now
		browser.set_tkc({dir: charts})


## The window's close: the sound stops first and the mixer gets a moment to let go of it. Quitting
## while a song played left its stream behind ("ObjectDB instances were leaked at exit").
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST or _quitting:
		return
	_quitting = true
	for p in get_tree().root.find_children("*", "AudioStreamPlayer", true, false):
		p.stop()
	await get_tree().create_timer(QUIT_WAIT).timeout
	get_tree().quit()


func _exit_tree() -> void:
	for t in _saved_tasks:
		WorkerThreadPool.wait_for_task_completion(t)
	for t in [_list_task, _tkc_task]:  # quitting mid-scan: let it finish so it can be released
		if t != -1:
			WorkerThreadPool.wait_for_task_completion(t)
	if _scan_task != -1:
		WorkerThreadPool.wait_for_group_task_completion(_scan_task)
		for r in _scan_out:  # kept for the next start (the browser is leaving too)
			if r is Array:
				songs_cat.stamps[r[0]] = r[2]
				_cache_dirty = true
				if r[1].is_empty():
					unknown_dirs[r[0]] = true
				else:
					catalog.append(r[1])
	if _cache_dirty:
		songs_cat.save(catalog, unknown_dirs)  # what was built so far is kept for the next start


# ---------- a test play from the maker ----------

## The maker's P / TEST PLAY: the chart as it is now (the maker wrote a copy of it, never the chart
## itself), from a bar, at its playback speed, in the real player. Esc in the player, or the song's
## end, brings the maker back where it was (_end_test_play).
func _on_maker_test_play(dir: String, path: String, bar: int, speed: float, autoplay: bool) -> void:
	if _loading or not _test.is_empty() or maker.session == null:
		return
	var head: Dictionary = Library.read_header(path)
	if not head.get("ok", false):
		maker.say("test play: the copy cannot be read: " + str(head.get("why", "")))
		return
	var stream: AudioStream = maker.session.stream
	if stream == null:
		maker.say("test play: the maker has no audio for this song")
		return
	_test = {"bar": bar, "autoplay": player.autoplay, "history": History.file,
		"noreport": Settings.args.has("no-report")}
	_quiet(true)
	player.autoplay = autoplay
	if settings_open:
		_set_settings(false)
	browser.visible = false
	progress_page.visible = false
	diagnose_page.visible = false
	maker.visible = false
	player.cover = browser.cover_for(dir)
	player.visible = true
	player.setup({"dir": dir, "title": str(maker.session.doc.title), "tkc_path": path}, {},
		"tkc:" + str(head.get("id", "")), stream, head)
	player.start({"from": maxi(1, bar), "to": 0, "speed": speed})  # the practice range's "from"


## A test play is nobody's score: like an autoplay run it keeps no record. The player decides that
## on a flag this cannot borrow (it would then play the notes itself), so the record goes to a
## throwaway file for the length of the run -- History.file is the hook its tests use -- the note
## log the player writes is deleted at the end, and no debug report is written either.
func _quiet(on: bool) -> void:
	if on:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_RUNS))
		History.file = TEST_RUNS.path_join("history.jsonl")
		Settings.args["no-report"] = true
	else:
		History.file = str(_test.get("history", History.DEFAULT_FILE))
		if not bool(_test.get("noreport", false)):
			Settings.args.erase("no-report")
	History._loaded = false  # the cache belongs to the file that was read: read the other one
	History._cache = []


## Back to the maker, at the bar that was tried: the chart, its undo history and the autosave were
## never touched (the player opened a copy), and what the test run wrote is dropped.
func _end_test_play(rec := {}) -> void:
	if _test.is_empty():
		return
	var t := _test
	_test = {}
	_quiet(false)
	player.autoplay = bool(t.get("autoplay", false))
	player.visible = false
	player.stop()
	_drop_test_files(rec)
	maker.visible = true
	maker.back_from_test(int(t.get("bar", 1)))


## The throwaway the test run was recorded in, and its note log: gone.
func _drop_test_files(rec: Dictionary) -> void:
	if rec.has("t"):
		var log := ProjectSettings.globalize_path("user://notes/%d.json" % roundi(float(rec.t) * 1000.0))
		if FileAccess.file_exists(log):
			DirAccess.remove_absolute(log)
	var dir := ProjectSettings.globalize_path(TEST_RUNS)
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)


# ---------- settings ----------

var settings_page: SettingsPage
var settings_open := false
var volume: VolumeOverlay  ## the wheel's volume knobs, over every page


## F4 in the song list: the settings screen (scripts/settings_page.gd) over it; F4 or Esc closes it
func _build_settings() -> void:
	settings_page = SettingsPage.new()
	settings_page.browser = browser
	settings_page.visible = false
	settings_page.calibrate.connect(_calibrate)
	settings_page.open_skin_page.connect(_open_skin_page)
	settings_page.skin_chosen.connect(func(v): _use_skin(v))
	settings_page.load_skin.connect(func(dir): _on_skin_picked_dialog(dir))
	settings_page.stats_changed.connect(func(on): stats.show_stats(on))
	settings_page.fullscreen_changed.connect(_apply_fullscreen)
	settings_page.add_song_folder.connect(_pick_song_folder)
	volume = VolumeOverlay.new()
	volume.wheel_free = _wheel_free
	add_child(volume)
	add_child(settings_page)
	skin_dialog = FileDialog.new()
	skin_dialog.access = FileDialog.ACCESS_FILESYSTEM
	skin_dialog.use_native_dialog = true
	skin_dialog.filters = PackedStringArray(["*.osk, *.zip ; osu! skins"])
	skin_dialog.file_selected.connect(_add_skin)
	skin_dialog.dir_selected.connect(_add_skin)
	add_child(skin_dialog)
	folder_dialog = FileDialog.new()
	folder_dialog.access = FileDialog.ACCESS_FILESYSTEM
	folder_dialog.use_native_dialog = true
	folder_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	folder_dialog.title = "The folder your songs are in (one folder per song)"
	folder_dialog.dir_selected.connect(_add_song_folder)
	add_child(folder_dialog)


# ---------- song folders (G-011) ----------

func _pick_song_folder() -> void:
	folder_dialog.popup_centered_ratio(0.7)


## A folder dropped on the window is added as a song folder.
func _on_files_dropped(files: PackedStringArray) -> void:
	for f in files:
		if DirAccess.dir_exists_absolute(f):
			_add_song_folder(f)


## The songs already in a folder when it is added aren't announced as new: the whole folder is new.
func _add_song_folder(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for d in DirAccess.get_directories_at(path):
		known[d] = true
	_save_known()
	Settings.add_song_folder(path)


func _on_folders_changed() -> void:
	_last_dirs = PackedStringArray()  # the next listing is compared again
	if _list_task != -1:
		return  # a listing is running; the next tick takes the new folders
	var l := Catalog.listing(Settings.song_folders())
	_last_dirs = l.dirs
	_diff_library(l.dirs, l.where)


func _build_scan_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 49
	add_child(layer)
	_scan_label = Label.new()
	_scan_label.add_theme_font_size_override("font_size", 15)
	_scan_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_scan_label)
	_empty_panel = VBoxContainer.new()
	_empty_panel.add_theme_constant_override("separation", 14)
	_empty_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := Label.new()
	title.text = "No songs yet"
	title.add_theme_font_size_override("font_size", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var body := Label.new()
	body.text = ("Add the folder your songs are in: one folder per song, each holding a .tja chart\n"
		+ "and its audio (.ogg or .mp3), or .tkc charts. Drop a folder on this window, or:")
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var add := Button.new()
	add.text = "  ADD SONG FOLDER  "
	add.focus_mode = Control.FOCUS_NONE
	add.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add.pressed.connect(_pick_song_folder)
	var more := Label.new()
	more.text = "More folders: Settings (F4) > Songs."
	more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for c in [title, body, add, more]:
		_empty_panel.add_child(c)
	layer.add_child(_empty_panel)
	Palette.changed.connect(_update_scan_ui)


func _update_scan_ui() -> void:
	if _scan_label == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var busy := _scan_task != -1 or not _scan_queue.is_empty()
	_scan_label.visible = busy and not player.visible
	if busy:
		_scan_label.text = "Reading songs  %d / %d" % [_scan_done, _scan_total]
		_scan_label.add_theme_color_override("font_color", Palette.paper)
		_scan_label.reset_size()
		_scan_label.position = Vector2(vp.x - _scan_label.size.x - 24, vp.y - _scan_label.size.y - 18)
	_empty_panel.visible = catalog.is_empty() and not busy and browser != null and browser.visible and not settings_open
	if _empty_panel.visible:
		for c in _empty_panel.get_children():
			if c is Label:
				c.add_theme_color_override("font_color", Palette.paper)
		_empty_panel.reset_size()
		_empty_panel.position = (vp - _empty_panel.size) / 2.0


## the page rises from the bottom over the song list, and sinks back down
func _toggle_settings() -> void:
	var opening := not settings_open
	transition.pull(func(): _set_settings(opening), _swipe_colors(browser.current_cover()), Vector2.UP if opening else Vector2.DOWN)


func _set_settings(on: bool) -> void:
	settings_open = on
	_update_scan_ui()
	browser.set_process_input(not on)  # the song list's own keys rest; its preview keeps playing
	if on:
		browser.search.release_focus()
		settings_page.open(browser.current_cover())
	else:
		settings_page.visible = false


## Exclusive fullscreen lets the compositor show the game's frames directly (no compositing
## with other windows): a window was delayed whenever anything else on screen redrew
## (debug reports: bursts of 12-25 ms frames on other apps' timers). --windowed overrides.
func _apply_fullscreen() -> void:
	var full: bool = Settings.get_v("fullscreen") and not Settings.args.has("windowed")
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)


func _input(event: InputEvent) -> void:  # before any focused field can take Esc
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F11:
		Settings.set_v("fullscreen", not Settings.get_v("fullscreen"))
		_apply_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
		Settings.set_v("stats", not stats.visible)
		stats.show_stats(Settings.get_v("stats"))
		get_viewport().set_input_as_handled()
		return
	if settings_open and event is InputEventKey and event.pressed and event.physical_keycode in [KEY_ESCAPE, KEY_F4]:
		_toggle_settings()
		get_viewport().set_input_as_handled()


## PRACTICE by PLAY: the chart and its audio are read on a worker, then the practice page comes down.
func _open_practice(s: Dictionary, course_name: String) -> void:
	var entry := _chart_entry(s, course_name)
	if entry.is_empty() or str(entry.get("tkc_path", "")) != "" or str(entry.get("tja", "")) == "":
		push_warning("practice: charts made in the maker aren't shown on the practice page yet")
		return
	var path := Settings.song_path(str(entry.tja))
	var audio_path := Settings.song_path(str(entry.get("audio", ""))) if str(entry.get("audio", "")) != "" else ""
	var box: Array = []
	var task := WorkerThreadPool.add_task(func():
		box.append(Tja.parse(Tja.read_file(path)))
		box.append(Browser.load_audio(audio_path) if audio_path != "" else null))
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	var parsed: Dictionary = box[0]
	if parsed.get("courses", []).is_empty():
		return
	transition.pull(func():
		if settings_open:
			_set_settings(false)
		browser.visible = false
		practice_page.open(entry, parsed, course_name, box[1]), _swipe_colors(browser.current_cover()), Vector2.UP)


## PLAY on the practice page: that part (and LOOP: again after each run)
func _practice_play(entry: Dictionary, course_name: String, opts: Dictionary) -> void:
	player.autoplay = browser.autoplay or Settings.args.has("autoplay")
	_loop_opts = opts.duplicate() if practice_page.loop else {}
	_from_practice = true
	opts = opts.duplicate()
	opts["practice"] = true  # the play screen says so, and Space / ` restart the part
	_play(entry, course_name, opts, practice_page._song, practice_page)  # the song as it is, not LISTEN's stretched copy


## a practice run ended (or was left): swipe back to the practice page as it was; the song stops
func _back_to_practice() -> void:
	player.stop()
	transition.swipe(func():
		player.visible = false
		player.run = null
		player.results = null
		practice_page.come_back(), _swipe_colors(browser.current_cover()), true)


## The skin page's lane on the song selected in the list: the chart is read on a worker, then the
## page plays a stretch of it (no sound, autoplay) in the skin being tried.
func _skin_song() -> void:
	var s := browser.selected_song()
	if s.is_empty():
		skin_page.song_failed("No song is selected in the list")
		return
	var entry := _chart_entry(s, browser.course)
	if entry.is_empty() or str(entry.get("tkc_path", "")) != "" or str(entry.get("tja", "")) == "":
		skin_page.song_failed("This chart shows in the demo only (a chart made in the maker)")
		return
	var path := Settings.song_path(str(entry.tja))
	var audio_path := Settings.song_path(str(entry.get("audio", ""))) if str(entry.get("audio", "")) != "" else ""
	var box: Array = []
	var task := WorkerThreadPool.add_task(func():
		box.append(Tja.parse(Tja.read_file(path)))
		box.append(Browser.load_audio(audio_path) if audio_path != "" else null))
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	var parsed: Dictionary = box[0]
	if parsed.get("courses", []).is_empty():
		skin_page.song_failed("Could not read this song's chart")
		return
	skin_page.show_song(entry, parsed, browser.course, box[1])


## Whether the screen under the pointer leaves the mouse wheel alone, so a turn sets the volume
## (VolumeOverlay). The play screen never uses it; the song list does over its songs and the speed;
## a page with wheel_used() keeps it only where it says; the others keep it everywhere.
func _wheel_free() -> bool:
	for page in [settings_page, skin_page, practice_page, maker, progress_page, diagnose_page, calib]:
		if page.visible:  # a page that says where it uses the wheel gives it up elsewhere
			return page.has_method("wheel_used") and not page.wheel_used()
	if player.visible:
		return true
	if browser.visible:
		return not browser.wheel_used()
	return true


func _practice_opts() -> Dictionary:
	return {"from": settings_page.practice_from, "to": settings_page.practice_to, "speed": browser.speed}


# ---------- skins ----------

## rises from the bottom (from the song list, or from the settings over it)
func _open_skin_page() -> void:
	transition.pull(func():
		if settings_open:
			_set_settings(false)
		browser.visible = false
		skin_page.base_value = skin_value
		skin_page.song_title = str(browser.selected_song().get("title", ""))
		skin_page.open(), _swipe_colors(browser.current_cover()), Vector2.UP)


func _on_skin_picked_dialog(dir: bool) -> void:
	skin_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR if dir else FileDialog.FILE_MODE_OPEN_FILE
	skin_dialog.popup_centered_ratio(0.7)


func _on_part_picked(part: String, value: String) -> void:
	var picks: Dictionary = Settings.get_v("skin_parts").duplicate()
	if value == "":
		picks.erase(part)
	else:
		picks[part] = value
	Settings.set_v("skin_parts", picks)
	_use_skin(skin_value)


func _add_skin(path: String) -> void:
	var paths: Array = Settings.get_v("skin_paths").duplicate()
	if path not in paths:
		paths.append(path)
		Settings.set_v("skin_paths", paths)
	_use_skin(path)


func _use_skin(value: String, keep := true) -> void:
	var s := TaikoSkin.open_mixed(value, Settings.get_v("skin_parts"))
	if s.kind == "builtin" and s.parts.is_empty():
		value = "builtin"
	skin_value = value
	skin_page.base_value = value
	if skin_page.visible:
		skin_page.refresh()
	player.set_skin(s)
	if keep:
		Settings.set_v("skin", value)
	settings_page.skin_value = value
	settings_page.refresh_skins()
	print("skin: %s (%d images, %d sounds)" % [s.name, s.imgs.size(), s.sounds.size()])


# ---------- screens ----------

## from "browser": pulled down from the top (animate); from the run page it just replaces it
func _open_diagnose(song: Dictionary, course_name: String, t: float, from: String, key_layout := "", animate := false) -> void:
	var swap := func():
		if settings_open:
			_set_settings(false)
		_diagnose_from = from
		browser.visible = false
		player.visible = false
		diagnose_page.open(song, course_name, t, key_layout)
	if animate:
		transition.pull(swap, _swipe_colors(browser.cover_for(str(song.get("dir", "")))) if not song.is_empty() else _swipe_colors(null), Vector2.DOWN)
	else:
		swap.call()


## a tool page closes the way it came: dir is DOWN for the ones that rose from the bottom (they sink back),
## UP for the ones pulled down from the top (they are pushed back up)
func _close_tool(dir: Vector2) -> void:
	transition.pull(_show_browser, _swipe_colors(browser.current_cover()), dir)


func _show_browser() -> void:
	if not _test.is_empty():  # the player left a test play it never finished
		_end_test_play()
		return
	player.fade_out()  # a song still playing on under the run page
	skin_page.visible = false
	progress_page.visible = false
	maker.visible = false
	player.visible = false
	calib.visible = false
	browser.visible = true
	browser.changed_at = Time.get_ticks_msec() / 1000.0  # restart its preview
	_update_scan_ui()
	if browser.pending_focus != "":
		browser.focus_song(browser.pending_focus)
		browser.pending_focus = ""


## from: the page this came from. The chart and audio load on a worker (the list stays alive meanwhile),
## then the page swipes to the run. null (--song): straight to the run.
## A .tkc chart (G-006) is named by its key "tkc:<id>" (a record's course) or by its name (the
## browser, --course): _chart_entry finds its file; the rest of the run is the same as a course's.
func _play(entry: Dictionary, course_name: String, opts: Dictionary, stream: AudioStream = null, from: CanvasItem = null) -> void:
	if _loading:
		return
	entry = _chart_entry(entry, course_name)
	if entry.is_empty():
		push_error("could not find %s in the song list" % course_name)
		browser.hold_preview = false
		return
	var loaded := _is_loaded(entry, course_name)
	var res: Dictionary = {}
	if not loaded:
		if from:
			_loading = true
			var box: Array = []  # a lambda gets copies of variables, but not of what an array holds
			var task := WorkerThreadPool.add_task(func(): box.append(_load_song(entry, stream)))
			while not WorkerThreadPool.is_task_completed(task):
				await get_tree().process_frame
			WorkerThreadPool.wait_for_task_completion(task)  # done; this releases it
			_loading = false
			res = box[0]
		else:
			res = _load_song(entry, stream)
	var cname := course_name
	if res.has("tkc"):  # a .tkc chart: the run is keyed by its id, whatever its file is called
		var head: Dictionary = res.tkc
		if not head.get("ok", false) or res.audio == null:
			push_error("could not load %s: %s" % [entry.dir, str(head.get("why", "no audio"))])
			browser.hold_preview = false
			return
		cname = "tkc:" + str(head.get("id", ""))
	elif not loaded and (res.chart.courses.is_empty() or res.audio == null):  # loaded: nothing was read, the player holds it
		push_error("could not load %s" % entry.dir)
		browser.hold_preview = false
		return
	if settings_open:
		_set_settings(false)
	# TEMPO at another speed: the song stretched to it first (once per song and speed, ~1 s on a worker)
	var sp := float(opts.get("speed", 1.0))
	player.stretched_stream = null
	if Settings.get_v("keep_pitch") and not is_equal_approx(sp, 1.0) and str(entry.get("audio", "")) != "" and str(entry.get("tkc_path", "")) == "":
		_loading = true  # one PLAY at a time while it's made
		player.stretched_stream = await Stretch.make(Settings.song_path(str(entry.audio)), sp)
		player.stretched_rate = sp
		_loading = false
	var cover = browser.cover_for(entry.dir)
	var begin := func():
		if from:
			from.visible = false
		browser.visible = false
		progress_page.visible = false
		if not res.is_empty():
			player.setup(entry, res.chart, cname, res.audio, res.get("tkc", {}))
		player.cover = cover
		player.visible = true
		var o := opts.duplicate()
		if from:  # the run starts under the swipe, so it gets that long extra to count in
			o.lead = Player.LEAD + transition.length()
		player.start(o)
	if from:
		transition.swipe(begin, _swipe_colors(cover))
	else:
		begin.call()


## The song's entry for one of its own charts (G-006): the browser passes the chart's file
## (`tkc_path`), a record passes its key "tkc:<id>", a chart-only song is its charts. {} when a
## key names no chart; a song with TJA courses and a course name this song lacks keeps that
## course (the course list decides, as before) unless one of its charts is named that.
func _chart_entry(entry: Dictionary, course_name: String) -> Dictionary:
	var courses: Dictionary = entry.get("courses", {})
	if str(entry.get("tkc_path", "")) != "" or courses.has(course_name):
		return entry  # already found, or a TJA course
	var id := course_name.substr(4) if course_name.begins_with("tkc:") else ""
	var charts := Library.charts_in(str(entry.get("dir", "")))
	for c in charts:
		if not c.get("ok", false):
			continue  # a chart that failed its check cannot be played
		if id != "" and not _chart_has_id(entry, str(c.file), id):
			continue
		if id == "" and str(c.name) != course_name:
			continue
		return _with_chart(entry, str(c.file))
	if id != "":
		return {}
	if courses.is_empty():  # a chart-only song, no chart named: its first playable chart
		for c in charts:
			if c.get("ok", false):
				return _with_chart(entry, str(c.file))
	return entry


## the song's entry with the chart `file` as the one to play (its path, library-relative)
func _with_chart(entry: Dictionary, file: String) -> Dictionary:
	var e := entry.duplicate()
	e["tkc_path"] = str(entry.dir).path_join(file)
	return e


## Whether the chart file `file` of this song carries `id` (its header's id): the key a run
## of that chart is saved under, so a renamed file is still found.
func _chart_has_id(entry: Dictionary, file: String, id: String) -> bool:
	var path := Settings.song_path(str(entry.get("dir", ""))).path_join(file)
	return str(Library.read_header(path).get("id", "")) == id


## runs on a worker. The chart's side of a song is loaded here: a .tkc chart (entry.tkc_path,
## set by the browser's _play or by _chart_entry) as its header and the audio the header names,
## a TJA course parsed. The core reads the chart file itself when the player opens it.
static func _load_song(entry: Dictionary, stream: AudioStream) -> Dictionary:
	if str(entry.get("tkc_path", "")) != "":
		# a .tkc chart: its audio is the one its header names, relative to the chart's folder —
		# never the song's stream (a chart may bring its own audio)
		var folder := Settings.song_path(str(entry.get("dir", "")))
		var head := Library.read_header(Settings.song_path(str(entry.tkc_path)))
		var own: AudioStream = null
		if head.get("ok", false):
			own = Browser.load_audio(folder.path_join(str(head.get("audio", ""))))
		return {"chart": {}, "tkc": head, "audio": own}
	var audio: AudioStream = stream
	if audio == null and str(entry.get("audio", "")) != "":
		audio = Browser.load_audio(Settings.song_path(entry.audio))
	return {"chart": Tja.parse(Tja.read_file(Settings.song_path(entry.tja))), "audio": audio}


## Whether the player already holds this chart: its song folder and, for a .tkc chart, the file
## itself (a folder may hold several); for a course, its name.
func _is_loaded(entry: Dictionary, course_name: String) -> bool:
	if player.course.is_empty() or player.song.get("dir", "") != entry.get("dir", ""):
		return false
	var path := str(entry.get("tkc_path", ""))
	if path != "" or not player.tkc.is_empty():
		return path != "" and player.chart_path() == Settings.song_path(path)
	return ("Ura" if player.course.name == "Edit" else player.course.name) == ("Ura" if course_name == "Edit" else course_name)


## a run ended (or was left early): swipe to the run page with that run selected. The song plays on under it.
func _on_finished(rec: Dictionary, info: Dictionary) -> void:
	if not _test.is_empty():  # a test play ended (Esc, or the song): back to the maker
		_end_test_play(rec)
		return
	if _from_practice:  # song list <-> practice <-> play: a run never reaches the run page
		if not _loop_opts.is_empty() and not rec.get("forfeit", false):
			player.start(_loop_opts)  # LOOP: the part again, until a run is left with Esc
			return
		_back_to_practice()
		return
	var cover = browser.cover_for(str(rec.dir))
	_run_way = "side"
	transition.swipe(func():
		player.visible = false
		browser.visible = false
		progress_page.open_result(rec, info), _swipe_colors(cover))


## Esc on the run page: back to the song list the way the page came: swiped back sideways after a song,
## pushed back up when it was pulled down from the top (Progress)
func _leave_run_page() -> void:
	var r := progress_page._cur()
	var e := _entry_by_dir(str(r.get("dir", ""))) if not r.is_empty() else {}
	var cover = browser.cover_for(str(e.get("dir", ""))) if not e.is_empty() else null
	var swap := func():
		if not e.is_empty():
			browser.select_if_shown(e.dir)
		_show_browser()
	if _run_way == "top":
		transition.pull(swap, _swipe_colors(cover), Vector2.UP)
	else:
		transition.swipe(swap, _swipe_colors(cover), true)


## the colours the swipe's dots are made of: a cover's palette, or the theme's accent
func _swipe_colors(cover) -> Array:
	if cover and cover.size() > 3:
		return cover[3]
	return [[cover[2] if cover else Palette.accent, 1.0]]


func _entry_by_dir(dir: String) -> Dictionary:
	for s in catalog:
		if s.dir == dir:
			return s
	return {}


## "play again" from the run page, "practise this spot" from the diagnose page
func _on_page_play(dir: String, course_name: String, opts: Dictionary, from: CanvasItem = null) -> void:
	player.autoplay = Settings.args.has("autoplay")  # AUTO is the song list's; a page's play is your own
	_loop_opts = {}
	_from_practice = false
	var e := _entry_by_dir(dir)
	if e.is_empty():
		_show_browser()
		return
	_play(e, course_name, opts, null, from)


## from the song list: pulled down from the top (--progress: nothing to pull over)
func _open_progress(entry: Dictionary, course_name: String, swipe := true) -> void:
	var cover = browser.cover_for(str(entry.get("dir", ""))) if not entry.is_empty() else null
	var swap := func():
		if settings_open:
			_set_settings(false)
		_run_way = "top"
		browser.visible = false
		player.visible = false
		player.stop()
		progress_page.open_progress(entry, course_name)
	if swipe:
		transition.pull(swap, _swipe_colors(cover), Vector2.DOWN)
	else:
		swap.call()


## rises from the bottom (from the song list, or from the settings over it)
func _calibrate(animate := true) -> void:
	var swap := func():
		if settings_open:
			_set_settings(false)
		browser.visible = false
		player.visible = false
		calib.visible = true
		calib.state = "ready"
	if animate:
		transition.pull(swap, _swipe_colors(browser.current_cover()), Vector2.UP)
	else:
		swap.call()
