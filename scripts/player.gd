class_name Player
extends Node2D
## The lane: plays one course, judges the drum keys (Settings.keymap), draws it all, shows results.
## Port of taiko_sim/src/game.js. Drawn in the 1280x720 viewport with taiko-web's arcade
## geometry: notes 70/106, lane 130, left panel 332, judge mark at 413, 250 per beat at
## scroll 1 (about 3.5 beats ahead of the judge mark).

signal exited  ## Esc from results / idle: back to the song list
signal finished(rec: Dictionary, info: Dictionary)  ## the run is over: its record, and {saved, report, row, autoplay, entry}; the run page shows it

var _keys_armed := false  ## the key thread starts the drum sounds (see _arm_keys)
var _keymap := {}  ## physical key -> [colour, hand], from the settings when a run starts
## the four parts of the drum, by key: outer left, inner left, inner right, outer right (as skins name them)
const PADS := ["Lk", "Ld", "Rd", "Rk"]
const WIN := {"good": 0.025, "ok": 0.075, "bad": 0.108}  # real seconds
const LEAD := 2.0  # chart seconds before the start measure
const BRANCH_NAME := {"N": "Normal", "E": "Expert", "M": "Master"}

const LANE_Y := 260.0
const LANE_H := 130.0
const PANEL_W := 332.0
const JUDGE_X := 413.0
const PER_BEAT := 250.0
const NOTE_R := 35.0
const BIG_R := 53.0
const DRUM_X := 250.0
const FLY_MS := 450.0  ## a hit note's flight from the judge mark to the gauge end
const FLY_ARC := 150.0  ## how far the arc rises above the straight line
const BURST_MS := 260.0

# ---------- arcade feel ----------
# Timings taken from the cabinet: the judgement pops in large, settles, drifts up and fades;
# the combo and score tick over instead of jumping; the gauge fills rather than snapping and
# flashes when it crosses its clear line; the drum head keeps its hit glow a little longer
# than a frame or two, so a stream of notes reads as a roll.
const JUDGE_MS := 520.0  ## how long a judgement stays up
const JUDGE_SIZE := 30
const JUDGE_KANJI := {"good": "良", "ok": "可", "bad": "不可"}  # built-in skin, as the cabinet
const JUDGE_WORD := {"good": "GOOD", "ok": "OK", "bad": "BAD"}  # without a CJK face
const JUDGE_COL := {"good": Color("#ffd34d"), "ok": Color("#e8e8e8"), "bad": Color("#5a7cff")}
const COMBO_POP_MS := 130.0  ## the combo number swells on each hit
const HIT_FLASH_MS := 150.0  ## lane glow and gauge bump after a hit
const DRUM_GLOW_MS := 160.0  ## a hit half keeps its colour this long, easing back
const CLEAR_FLASH_MS := 420.0  ## the gauge flashing as it passes its clear line
const GAUGE_EASE := 14.0  ## per second: the fill catches up with the score
const SCORE_EASE := 20.0  ## per second: the score counts up
const RESULT_EASE := 6.0  ## slower count-up on the results screen

const C_DON := Color("#ff5b3a")
const C_KA := Color("#31c4ff")
const C_ROLL := Color("#ffcf3d")
const C_BALLOON := Color("#e05ab0")
# theme colours, refreshed from the Palette each frame (see _draw_all)
var C_LANE: Color
var C_PANEL: Color
var C_BAR: Color
var C_PAPER: Color
var C_MIST: Color
var C_ACCENT: Color

var song := {}  ## catalog entry
var chart := {}
var course := {}
var stream: AudioStream
var clock := SongClock.new()
var song_player := AudioStreamPlayer.new()
var drum_players := {}  ## "d"/"k" -> AudioStreamPlayer, one each so a hit never swaps a stream
var font: Font
var run = null  ## Dictionary while a run is set up (playing or showing results)
var results = null  ## Dictionary once finished
var skin := TaikoSkin.new()  ## built-in until main sets one
var cover = null  ## [texture, blurred texture, tint] of the song's cover, or null (set by main)
var best_score := 0  ## your best whole-song score on this chart, 0 = none yet
var timing_log := false
var autoplay := false  ## --autoplay: hits every note on time (tests, demos)
var core = null  ## TaikoCore (engine/godot): the run's rules and view
var view := {}  ## the last state() from the core
var _tja_path := ""  ## the chart file, globalized: what the core opens
var _course_name := ""  ## the course asked for (Ura finds Edit)
var tkc := {}  ## a .tkc chart's header; empty for a TJA course (G-006)
## The run's identity in the history and the note log: "tkc:<id>" for a .tkc chart (its id, so a
## renamed or moved file keeps its runs), else the course name ("Ura" for Edit).
var chart_key := ""
var _measure_m := {}  ## bar start (s) -> measure number, for the HUD label
var _clock_pending := false  ## start the song clock on the first tick (when the core says where)
var _prepared := false  ## Hud.prepare has run (the core's density and span are in)
var _stopped := false  ## CMD_STOP sent for this run: one per run, and only while it plays (ENGINE-11)
var _over := false  ## the core said the run ended this tick: read its last view, then finish
var _forfeit := false  ## that end was the player leaving early
var _note_fx := {}  ## note id -> {hit_at, popped_at}, for the drawing
var report: DebugReport  ## this run's debug report (written when the run ends)
## The maker's preview (scripts/maker/maker_preview.gd): this same lane and core run, drawn in a
## strip from the chart in hand. `preview` turns off the keys, the sound and the record, and the
## time comes from the maker (preview_step) instead of the song clock; `preview_chart` is the
## chart's bytes, read from memory so no copy of the chart goes to disk.
var preview := false
var stretched_stream: AudioStream = null  ## the song stretched to stretched_rate, pitch kept (main makes it: Stretch)
var stretched_rate := 1.0
var preview_bare := false  ## a preview with no backdrop (it lies on the host's own page: the skin page)
var preview_drum := false  ## a preview that draws the left bar and the drum too (the skin page shows drum skins)
var preview_play := false  ## a preview with sound, that the host can play by hand (preview_key): the skin page
var preview_clock: SongClock = null  ## the host's clock of the song it plays, to time those keys
var preview_chart := PackedByteArray()
var _preview_s := 0.0  ## the audio second the preview shows

## the core's enums (core/state), as the drawing and the note log name them
const KIND_NAMES := ["d", "k", "D", "K", "roll", "bigroll", "balloon"]
const GRADE_NAMES := ["", "good", "ok", "bad"]
const HAND_NAMES := ["", "L", "R"]
const COLOR_NAMES := ["", "d", "k"]
const BRANCH_NAMES := ["", "N", "E", "M"]
var _proc_us := 0  ## time in _process this frame
var _last_draw := 0  ## usec of the previous frame's draw
var _draw_chart := 0.0  ## chart time this frame was drawn at
var _cjk: Font  ## kanji for the built-in skin's judgement and combo (null: English)
var _score_shown := 0.0  ## eased score, for the count-up
var _gauge_shown := 0.0  ## eased gauge fill
var _prev_gauge := 0.0  ## last frame's gauge, to spot crossing the clear line
var _combo_at := -100000  ## msec of the last judged note (combo pop)
var _flash_at := -100000  ## msec of the last judged note (lane glow, gauge bump)
var _flash_col := Color.WHITE
var _clear_at := -100000  ## msec the gauge crossed its clear line
var _sec := {}  ## where this frame's time went (for slow frames in the report)
var _mark_at := 0
var _marked_at := -100000  ## msec of the last F9, for the on-screen note


func _mark(name: String) -> void:
	var u := Time.get_ticks_usec()
	_sec[name] = _sec.get(name, 0) + u - _mark_at
	_mark_at = u


func _ready() -> void:
	font = ThemeDB.fallback_font
	_cjk = _load_cjk()
	song_player.bus = "Song"
	add_child(song_player)
	for color in ["d", "k"]:
		var p := AudioStreamPlayer.new()
		p.bus = "Drum"
		p.max_polyphony = 8
		p.stream = Sounds.drum(color)
		add_child(p)
		drum_players[color] = p
	# the backdrop + title and the HUD on their own canvas items, under the lane (behind this
	# node): they change rarely, so they are redrawn only when they change, not every frame
	_back = Node2D.new()
	_back.show_behind_parent = true
	add_child(_back)
	_back.draw.connect(_draw_back)
	_hud_layer = Node2D.new()
	_hud_layer.show_behind_parent = true
	add_child(_hud_layer)
	_hud_layer.draw.connect(_draw_hud_layer)
	_warm_fonts()
	timing_log = Settings.args.has("timing-log")
	clock.log_frames = Settings.args.has("clock-log")
	autoplay = Settings.args.has("autoplay")
	clock.on_event = func(kind, text): if report: report.event(Time.get_ticks_usec(), chart_now(), kind, text)


## Rasterize the glyphs and sizes the lane uses up front, so the first combo or judgement
## of a run doesn't stall a frame.
func _warm_fonts() -> void:
	var text := "0123456789,% GOODOKBADGREATMISSsame handbranchNormalExpertMaster"
	for size in [15, 16, 18, 20, 22, 26, 28, 30, 32]:
		font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
		for ch in text:
			font.get_char_size(ch.unicode_at(0), size)
	if _cjk:  # the first judgement or combo of a run would otherwise rasterize mid-frame
		for size in [12, JUDGE_SIZE]:
			for ch in "良可不可コンボ":
				_cjk.get_char_size(ch.unicode_at(0), size)


## A face with kanji for the built-in skin's judgement and combo, as the cabinet writes them.
## The engine's fallback font has none, so ask fontconfig for the usual CJK faces and use the
## first that really has 良; without one the built-in skin falls back to GOOD / OK / BAD.
func _load_cjk() -> Font:
	return Look.load_cjk()


## ease-out cubic on 0..1, for the pops and decays below
static func _ease_out(p: float) -> float:
	p = clampf(p, 0.0, 1.0)
	return 1.0 - pow(1.0 - p, 3.0)


func set_skin(s: TaikoSkin) -> void:
	skin.detach()
	skin = s
	skin.attach(self)
	if not _keymap.is_empty():
		_tell_keys()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and run and not results:
		if core:  # ask the core for the result first, so the record is whole
			_stop_core()
			core.tick()
			view = core.state()
			_read_view(view)
		_finish(true)  # still write the debug report


func _exit_tree() -> void:
	DebugReport.wait_all()


## One run's chart into the lane. A TJA course comes parsed (its course, measures and offset);
## a .tkc chart comes as its header (main.gd read it) and its path: the core parses the file,
## and the engine side only needs the audio and the few numbers the screen shows.
func setup(entry: Dictionary, parsed: Dictionary, course_name: String, audio: AudioStream, head := {}) -> void:
	song = entry
	chart = parsed
	stream = audio
	song_player.stream = audio
	tkc = head
	if not tkc.is_empty():
		_setup_tkc(entry, course_name)
		return
	course = chart.courses[0]
	for c in chart.courses:
		if c.name == course_name or (course_name == "Ura" and c.name == "Edit"):
			course = c
	_course_name = course_name
	_tja_path = str(entry.get("tja", ""))
	if _tja_path != "" and not _tja_path.is_absolute_path():
		_tja_path = Settings.library.path_join(_tja_path)
	chart_key = "Ura" if course.name == "Edit" else str(course.name)
	_measure_m = {}
	for m in course.get("measures", []):
		_measure_m[snappedf(m.t, 0.0001)] = m.m


## A .tkc chart (G-006): one course, named as the header says, whose core-side name is its
## `kind` (core/chart B7: easy..ura -> Easy..Edit). Its `offset` is a sample, and the core's
## offset_s is -offset / rate (B8), which is the chart time the drawing needs.
func _setup_tkc(entry: Dictionary, course_name: String) -> void:
	var kind := str(tkc.get("kind", ""))
	_course_name = {"ura": "Edit"}.get(kind, kind.capitalize())
	chart_key = course_name
	course = {"name": str(tkc.get("name", "")), "level": str(tkc.get("level", "")), "kind": kind,
		"tkc": true, "measures": []}
	chart = {"title": str(entry.get("title", tkc.get("title", ""))), "courses": [course],
		"offset": -float(tkc.get("offset", 0)) / maxf(1.0, float(tkc.get("rate", 1)))}
	_tja_path = str(entry.get("tkc_path", ""))
	if _tja_path != "" and not _tja_path.is_absolute_path():
		_tja_path = Settings.library.path_join(_tja_path)
	_measure_m = {}


## the chart file the core opens (globalized): for a .tkc chart, its own path
func chart_path() -> String:
	return _tja_path


## Open the core on this chart: the three data tables and the chart's bytes.
## A fresh block each run (B1 frees the earlier one), so a restart really restarts.
func _open_core() -> bool:
	if preview:
		if preview_chart.is_empty():
			push_error("Player: the preview has no chart to open")
			return false
	elif _tja_path == "" or not FileAccess.file_exists(_tja_path):
		push_error("Player: chart file not found: %s" % _tja_path)
		return false
	var files := {}
	for f in ["judge.csv", "course.csv", "play.csv"]:
		files[f] = FileAccess.get_file_as_bytes("res://data/" + f)
	var chart_bytes := preview_chart if preview else FileAccess.get_file_as_bytes(_tja_path)
	var is_tkc := chart_bytes.size() >= 13 and chart_bytes.slice(0, 13).get_string_from_ascii() == "taiko-chart 1" and (chart_bytes.size() == 13 or chart_bytes[13] == 10 or chart_bytes[13] == 13)
	files["chart.tkc" if is_tkc else "chart.tja"] = chart_bytes
	var log_dir := ""
	if not preview:  # a preview builds a run per edit: its replays would be thousands of files
		log_dir = ProjectSettings.globalize_path("user://logs")
		DirAccess.make_dir_recursive_absolute(log_dir)
	if core == null:
		core = TaikoCore.new()
	var err: String = core.open(files, _tja_path, log_dir)
	if err != "":
		push_error("Player: TaikoCore.open: %s" % err)
		return false
	return true


# ---------- run ----------

## opts: from (measure), to (measure, 0 = end), speed, lead (chart s before the start), and from_s / to_s:
## a time span (chart s; the practice page's part) that, when to_s > from_s, is the range instead
func start(opts := {}) -> void:
	stop()
	_keymap = Settings.keymap()
	_tell_keys()
	var from: int = maxi(1, int(opts.get("from", 1)))
	var to: int = int(opts.get("to", 0))
	var speed: float = float(opts.get("speed", 1.0))
	var extra_lead: float = maxf(0.0, float(opts.get("lead", LEAD)) - LEAD)
	var from_s: float = float(opts.get("from_s", 0.0))
	var to_s: float = float(opts.get("to_s", 0.0))
	# TEMPO (pitch kept) at a speed other than 1x: the song stretched to it, played at 1x (clean), when
	# main has made it; else the original, with the pitch shift on the bus
	var use_stretch: bool = stretched_stream != null and Settings.get_v("keep_pitch") and is_equal_approx(speed, stretched_rate) and not is_equal_approx(speed, 1.0)
	song_player.stream = stretched_stream if use_stretch else stream
	clock.stretched = use_stretch
	if not _open_core():
		run = null
		return
	var layout: String = Settings.layout()
	core.start(_course_name, from, to, speed, int(Settings.get_v("offset_ms")), extra_lead,
		History.is_alternating(layout), autoplay, from_s, to_s)
	run = {
		"from": from, "to": to, "speed": speed, "layout": layout, "from_s": from_s, "to_s": to_s,
		"practice": bool(opts.get("practice", false)),
		"alt": History.is_alternating(layout), "clear": 80.0,
		"stats": {"good": 0, "ok": 0, "bad": 0, "combo": 0, "max_combo": 0, "slips": 0, "checked": 0, "drum": 0, "gauge": 0.0},
		"points": 0, "gauge": 0.0, "gauge_shown": 0.0, "total": 1, "now_s": 0.0, "phase": 0,
		"notes": [], "rolls": [], "bars": [], "marks": [], "ticks": [], "flying": [], "pads": {},
		"judge": null, "branch_flash": null, "branch": "", "gogo": 0, "landed": -100000,
		"span": [0.0, 1.0], "density": PackedFloat64Array(),
	}
	view = {}
	results = null
	_stopped = false
	_over = false
	_forfeit = false
	_prepared = false
	_note_fx.clear()
	_score_shown = 0.0
	_gauge_shown = 0.0
	_prev_gauge = 0.0
	_combo_at = -100000
	_flash_at = -100000
	_clear_at = -100000
	_clock_pending = true  # the core says where the audio starts, on the first tick
	report = null if preview or Settings.args.has("no-report") else DebugReport.new()  # --no-report: test runs leave your reports alone
	if report: report.begin({
		"song": "%s (%s)" % [song.get("title", chart.title), song.get("dir", "")],
		"course": _report_course(), "skin": skin.name,
		"practice": "m%d–%s at %s×" % [from, str(to) if to > 0 else "end", _num(speed)], "_speed": speed,
		"offset / scroll": "%d ms / %s" % [int(Settings.get_v("offset_ms")), Settings.get_v("scroll")],
		"autoplay": autoplay,
	})
	_last_draw = 0
	if Settings.args.has("timing-log"):  # lets outside tools line their samples up with the report
		print("run start ticks_usec %d unix %.6f" % [Time.get_ticks_usec(), Time.get_unix_time_from_system()])


func stop() -> void:
	_stop_core()
	if _song_fade:
		_song_fade.kill()
		_song_fade = null
	song_player.volume_db = 0.0
	clock.stop()


## CMD_STOP, once per run and only while it plays (ENGINE-11): a second one, or one to a core
## whose run already ended, changes nothing and is not sent.
func _stop_core() -> void:
	if core == null or _stopped or _over or run == null or results != null:
		return
	if int(view.get("has_result", 0)) == 1:  # the core's run is over already: nothing to stop
		return
	_stopped = true
	core.stop()


var _song_fade: Tween


## Fade the song out and stop it (leaving the run page while it plays on). stop() cancels it.
func fade_out(secs := 0.4) -> void:
	if not song_player.playing:
		stop()
		return
	if _song_fade:
		_song_fade.kill()
	_song_fade = create_tween()
	_song_fade.tween_property(song_player, "volume_db", -40.0, secs)
	_song_fade.tween_callback(func():
		clock.stop()
		song_player.volume_db = 0.0
		_song_fade = null)


func chart_now() -> float:
	if preview:  # the maker's moment, not a clock's
		return _preview_s + chart.offset
	if _clock_pending and run != null:  # before the first tick the core's start time is all there is
		return float(run.now_s)
	return clock.now() + chart.offset


## One physics tick (250 a second): the song clock's audio time in, the core's
## tick, then every event (ENGINE-5). Nothing bigger crosses at tick rate
## (ENGINE-3): the view and the notes are read once a frame, in _process.
func _physics_process(_delta: float) -> void:
	if run == null or results != null:
		return
	if preview:  # the maker's preview ticks the run itself (preview_step)
		return
	var t0 := Time.get_ticks_usec()
	_sec.clear()
	_mark_at = t0
	if not _clock_pending:  # the first tick has no clock yet: the core's start tick ignores it
		core.time(clock.now())
	core.tick()
	_mark("tick")
	_read_events(core.events())
	_mark("events")
	if _clock_pending:  # the one view read a tick needs: where the core starts the audio
		_read_core()
		clock.start(song_player, float(view.get("start_audio_s", 0.0)), float(view.get("speed", 1.0)))
		_clock_pending = false
	var over := _over
	if over:  # the run ended this tick: its last view, then the result
		_over = false
		_read_core()
	_proc_us = Time.get_ticks_usec() - t0
	if over:
		_finish(_forfeit)


func _process(delta: float) -> void:
	_arm_keys()
	clock.update(delta)
	# once a drawn frame: the loop runs ~4x the screen rate, and rebuilding every note's
	# dictionary on each pass held the loop to ~270 passes a second on dense charts (keys
	# were read that rarely); nothing but the drawing reads the view and the notes
	if run != null and results == null and not _clock_pending and Settings.render_due:
		_read_core()
		_read_notes()
		if int(view.get("has_result", 0)) == 1:  # the run ended, and no OVER event said so
			_finish(int(view.get("forfeit", 0)) == 1)
		elif not _prepared and int(view.get("phase", 0)) == 1:
			Hud.prepare(self)  # a run that is already over never needs it
			if not tkc.is_empty():  # its best is the chart's own (Hud looks a course up by name)
				best_score = int(History.chart_stats(run.layout).get("%s|%s" % [song.get("dir", ""), chart_key], {}).get("best", 0))
			_prepared = true
	if Settings.render_due:
		queue_redraw()
		_update_layers()
	_animate(delta)


## The view, once a frame (ENGINE-3): the core's state and the scalars the drawing reads.
func _read_core() -> void:
	view = core.state()
	_read_view(view)


## Every event of the tick: sounds and the flashes the drawing pops from
## (ENGINE-5: read them after every tick).
func _read_events(events: Array) -> void:
	for e in events:
		var at := Time.get_ticks_msec()
		match int(e.type):
			0:  # JUDGE
				var grade: String = GRADE_NAMES[int(e.grade)]
				var kind: String = KIND_NAMES[int(e.kind)]
				var big: bool = kind == "D" or kind == "K"
				run.judge = {"grade": grade, "slip": int(e.slip) == 1, "at": at, "big": big, "kind": kind}
				_combo_at = at
				_flash_at = at
				_flash_col = JUDGE_COL[grade]
				if grade == "bad":
					if int(e.combo_lost) >= 20:
						_snd("combobreak")
				else:
					skin.combo(int(e.combo))
					if int(e.pressed) == 1 and big:
						if not _snd("bigd" if kind == "D" else "bigk"):
							_snd("finish")
				if preview_play and autoplay and grade != "bad" and not big:  # the skin page hears the skin on autoplay too
					if not _snd(kind.to_lower()):
						_drum(kind.to_lower())
				if int(e.pressed) == 1:
					run.ticks.append([at, float(e.dt_s), grade])
					if timing_log:  # the core's own dt for that press (ENGINE-2)
						print("keydt %s %.6f" % [grade, float(e.dt_s)])
					if run.ticks.size() > 40:
						run.ticks.pop_front()
					if grade != "bad":
						run.flying.append({"kind": kind.to_lower(), "big": big, "at": at, "grade": grade})
			1:  # DRUM: a roll or balloon hit
				var nid := int(e.note)
				var fx: Dictionary = _note_fx.get_or_add(nid, {})
				fx.hit_at = at
				var kname: String = KIND_NAMES[int(e.kind)]
				if int(e.popped) == 1:
					fx.popped_at = at
					if not _snd("bigd"):
						_snd("finish")
				elif kname == "balloon":
					_drum("d")
				else:
					run.flying.append({"kind": "roll", "big": false, "at": at, "grade": ""})
			2:  # BRANCH: the chosen branch, for the flash
				run.branch_flash = {"b": BRANCH_NAMES[int(e.branch)], "at": at}
			3:  # OVER: the run ended on this tick; the result comes off the last view
				_over = true
				_forfeit = int(e.forfeit) == 1


## The view's scalars into what the drawing and the HUD read.
func _read_view(st: Dictionary) -> void:
	run.phase = int(st.get("phase", 0))
	run.from = int(st.get("from", run.from))
	run.to = int(st.get("to", run.to))
	run.speed = float(st.get("speed", run.speed))
	run.now_s = float(st.get("now_s", 0.0))
	run.points = int(st.get("points", 0))
	run.gauge = float(st.get("gauge", 0.0))
	run.gauge_shown = float(st.get("gauge_shown", 0.0))
	run.total = maxi(1, int(st.get("total", 1)))
	run.clear = float(st.get("clear_pct", run.clear))
	run.branch = BRANCH_NAMES[int(st.get("branch_now", 0))]
	run.gogo = int(st.get("gogo", 0))
	run.span = [float(st.get("span0_s", 0.0)), float(st.get("span1_s", 1.0))]
	var dens: PackedFloat64Array = st.get("density", PackedFloat64Array())
	if dens.size() > 0:  # once the core has one: a view without it keeps the last (start(), a closed core)
		run.density = dens
	var s: Dictionary = run.stats
	s.good = int(st.get("good", 0))
	s.ok = int(st.get("ok", 0))
	s.bad = int(st.get("bad", 0))
	s.combo = int(st.get("combo", 0))
	s.max_combo = int(st.get("max_combo", 0))
	s.slips = int(st.get("slips", 0))
	s.checked = int(st.get("checked", 0))
	s.drum = int(st.get("drum", 0))
	s.gauge = run.gauge
	run.bars = _bars_from(core.bars())
	var md: Dictionary = core.marks(run.marks.size())
	var mts: PackedFloat64Array = md.get("t_s", PackedFloat64Array())
	var mslip: PackedInt32Array = md.get("slip", PackedInt32Array())
	for i in mts.size():
		run.marks.append([mts[i], mslip[i]])


## bars() -> the drawing's barlines, with the measure number for the HUD label.
func _bars_from(b: Dictionary) -> Array:
	var out: Array = []
	var ts: PackedFloat64Array = b.get("t_s", PackedFloat64Array())
	var bpms: PackedFloat64Array = b.get("bpm", PackedFloat64Array())
	var scrolls: PackedFloat64Array = b.get("scroll", PackedFloat64Array())
	for i in int(b.get("bars_count", ts.size())):
		var t: float = ts[i]
		out.append({"t": t, "bpm": bpms[i], "scroll": scrolls[i],
			"m": int(_measure_m.get(snappedf(t, 0.0001), 0))})
	return out


## notes() -> the run's notes, in the shape the drawing and the skins read.
func _read_notes() -> void:
	var nd: Dictionary = core.notes()
	var n := int(nd.get("notes_count", 0))
	var ts: PackedFloat64Array = nd.t_s
	var ends: PackedFloat64Array = nd.end_s
	var bpms: PackedFloat64Array = nd.bpm
	var scrolls: PackedFloat64Array = nd.scroll
	var ids: PackedInt32Array = nd.id
	var rhits: PackedInt32Array = nd.roll_hits
	var counts: PackedInt32Array = nd.count
	var kinds: PackedInt32Array = nd.kind
	var has_end: PackedInt32Array = nd.has_end
	var grades: PackedInt32Array = nd.grade
	var hands: PackedInt32Array = nd.hand
	var frees: PackedInt32Array = nd.free
	if _note_fx.size() > 8192:
		_note_fx.clear()
	var notes: Array = []
	var rolls: Array = []
	var now_ms := Time.get_ticks_msec()
	for i in n:
		var nid := ids[i]
		var kind: String = KIND_NAMES[kinds[i]]
		var fx: Dictionary = _note_fx.get_or_add(nid, {})
		if kind == "balloon" and counts[i] > 0 and rhits[i] >= counts[i] and not fx.has("popped_at"):
			fx.popped_at = now_ms
		var d := {
			"t": ts[i], "end": ends[i] if has_end[i] == 1 else null,
			"bpm": bpms[i], "scroll": scrolls[i], "id": nid, "kind": kind,
			"hits": rhits[i], "count": counts[i], "judged": GRADE_NAMES[grades[i]],
			"hand": HAND_NAMES[hands[i]], "free": frees[i],
		}
		for k in fx:
			d[k] = fx[k]
		notes.append(d)
		if d.end != null:
			rolls.append(d)
	run.notes = notes
	run.rolls = rolls


## The numbers tick over instead of jumping: the score counts up, the gauge fills, and the
## moment the gauge passes its clear line is remembered so the bar can flash.
func _animate(delta: float) -> void:
	if not run:
		return
	var gauge: float = run.stats.gauge
	if (gauge >= run.clear) != (_prev_gauge >= run.clear):
		_clear_at = Time.get_ticks_msec()
	_prev_gauge = gauge
	_gauge_shown = lerpf(_gauge_shown, gauge, minf(1.0, delta * GAUGE_EASE))
	if absf(_gauge_shown - gauge) < 0.2:
		_gauge_shown = gauge
	var score := float(summary().score)
	var rate := RESULT_EASE if results else SCORE_EASE
	_score_shown = lerpf(_score_shown, score, minf(1.0, delta * rate))
	if absf(_score_shown - score) < 1.0:
		_score_shown = score


# ---------- the maker's preview ----------

## One tick of the preview at the maker's moment (audio seconds): the core steps to it as it does
## on a tick of a play, the sound stays off (see _snd) and no hand judges anything.
## The first call is the run's first tick: the core says there where its run starts (start_audio_s),
## which is the time the maker ticks from.
func preview_step(t_audio: float) -> void:
	if core == null or run == null:
		return
	_preview_s = t_audio
	if _clock_pending:  # as _physics_process's first tick: no clock yet, the core's start ignores it
		_clock_pending = false
		core.tick()
		_read_core()
		return
	core.time(t_audio)
	core.tick()
	_read_events(core.events())


## Where the core starts the run it holds (audio seconds): the maker ticks from here to its moment.
func preview_start_s() -> float:
	return float(view.get("start_audio_s", 0.0))


## A sound the skin would make: the preview is silent (the maker's own song is what is heard), and a
## skin that "played" it keeps the step's fallback from running.
func _snd(what: String) -> bool:
	if preview and not preview_play:
		return true
	return skin.play(what)


func _drum(color: String) -> void:
	if not preview or preview_play:
		if not HitSounds.play(drum_players[color].stream):
			drum_players[color].play()


## The key thread starts a drum key's sound itself while a run is on (G-010): it needs each key's.
func _tell_keys() -> void:
	if preview:
		return
	var out := {}
	for code in _keymap:
		var color: String = _keymap[code][0]
		var st := skin.stream_of(color)
		if st == null and not skin.is_off("sounds"):
			st = drum_players[color].stream  # no sound of the skin's: the built-in drum
		var s := HitSounds.slot(st)
		if s >= 0:
			out[code] = s
	Settings.key_sounds(out)


func _arm_keys() -> void:
	var on: bool = not preview and is_visible_in_tree() and run != null and results == null
	if on != _keys_armed:
		_keys_armed = on
		Settings.arm_keys(on)


## A drum key on a preview played by hand (the skin page passes its keys: a SubViewport gets none):
## its sound, and the hit, timed by the host's clock of the heard song. False: not a drum key.
func preview_key(code: int, usec: int) -> bool:
	if not _keymap.has(code):
		return false
	var key: Array = _keymap[code]
	if not _snd(key[0]):
		_drum(key[0])
	if run and not results and preview_clock != null and not autoplay:
		_hit(key[0], key[1], preview_clock.heard(usec), PADS[key[2]])
	return true


# ---------- input ----------

func _input(event: InputEvent) -> void:
	if preview:  # the maker has the keys: a preview is not played
		return
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var code: Key = event.physical_keycode
	var usec := Settings.pressed_usec(int(code))  # when the key was pressed, not when it reached us
	if _keymap.has(int(code)):
		var key: Array = _keymap[int(code)]
		if not Settings.key_sounded() and not _snd(key[0]):
			_drum(key[0])
		if run and not results:
			var audio_s: float = clock.heard(usec)  # the core applies the offsets itself (judge B2)
			if timing_log:  # the audio time the core judges by: no calibrated maths on this side (ENGINE-2)
				var unix := Time.get_unix_time_from_system() - (Time.get_ticks_usec() - usec) / 1e6
				print("key %s %.6f %.6f" % [key[0] + key[1], unix, audio_s])
			_hit(key[0], key[1], audio_s, PADS[key[2]])
		get_viewport().set_input_as_handled()
	elif code == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if run and not results:
			stop()  # CMD_STOP: the core ends the run (forfeit) on the next tick
		else:
			stop()
			run = null
			results = null
			exited.emit()
	elif (code == KEY_SPACE or _is_restart_key(event)) and run and run.practice:  # practice runs only
		get_viewport().set_input_as_handled()
		start({"from": run.from, "to": run.to, "speed": run.speed, "from_s": run.from_s, "to_s": run.to_s, "practice": true})
	elif code == KEY_F9 and run and not results and report:
		report.mark(usec, clock.heard(usec) + chart.offset)
		_marked_at = Time.get_ticks_msec()


## The ` / ~ key: a second restart (practice runs), far from the drum keys. Matched by where it is (the key left of 1;
## Godot calls that position QUOTELEFT or, on some setups, SECTION) and by what it types.
static func _is_restart_key(event: InputEventKey) -> bool:
	return event.physical_keycode in [KEY_QUOTELEFT, KEY_SECTION] or event.keycode in [KEY_QUOTELEFT, KEY_ASCIITILDE]


## A drum key (or a replay's hit) into the core: the colour and hand as the
## core's enums, and the audio time it was heard. The core applies the chart
## and run offsets itself (judge B2), so no timing maths happens here.
func _hit(color: String, hand: String, audio_s: float, pad := "") -> void:
	if run == null or results != null:
		return
	var r = run
	r.pads[pad if pad != "" else hand + color] = Time.get_ticks_msec()  # a key lights its own part, whatever colour it plays
	core.hit(1 if color.begins_with("d") else 2, {"L": 1, "R": 2}.get(hand, 0), audio_s)


func summary() -> Dictionary:
	return {
		"score": int(run.get("points", 0)),
		"gauge": snappedf(float(run.get("gauge_shown", 0.0)), 0.1),
	}


## The run is over: the record main.gd saves comes from result() (B8).
func _finish(forfeit := false) -> void:
	if results != null:
		return
	if preview:  # the preview keeps no record and writes no report: its run just stops
		results = {"preview": true}
		stop()
		return
	var r = run
	if forfeit:  # left early: the music stops. A run that played to its end lets the song play on under
		stop()  # the run page, to its own end (then silence), and fades out when you leave the page
	var res: Dictionary = core.result()
	var name: String = chart_key  # "tkc:<id>" for a .tkc chart, else the course's name (Ura not Edit)
	var m_total := int(res.get("m_total", 0))
	var mg: PackedInt32Array = res.get("m_good", PackedInt32Array())
	var mo: PackedInt32Array = res.get("m_ok", PackedInt32Array())
	var mb: PackedInt32Array = res.get("m_bad", PackedInt32Array())
	var msl: PackedInt32Array = res.get("m_slip", PackedInt32Array())
	var bm := {}  # measure -> [good, ok, bad, slips]: where in the song the run went wrong
	for m in range(1, m_total + 1):
		if m < mg.size():
			bm[str(m)] = [mg[m], mo[m], mb[m], msl[m]]
	var names := PackedStringArray()
	var route: PackedInt32Array = res.get("route", PackedInt32Array())
	for b in route:
		names.append(BRANCH_NAMES[b] if b < BRANCH_NAMES.size() else "N")
	var rec := {
		"t": snappedf(Time.get_unix_time_from_system(), 0.001), "dir": song.get("dir", ""),
		"title": song.get("title", chart.get("title", "?")), "course": name, "level": str(course.level),
		"speed": r.speed, "from": r.from, "to": r.to, "partial": int(res.get("partial", 0)) == 1,
		"forfeit": int(res.get("forfeit", 0)) == 1, "cleared": int(res.get("cleared", 0)) == 1,
		"good": int(res.get("good", 0)), "ok": int(res.get("ok", 0)), "bad": int(res.get("bad", 0)),
		"total": int(res.get("total", 1)), "score": int(res.get("points", 0)),
		"gauge": float(res.get("gauge_shown", 0.0)),
		"max_combo": int(res.get("max_combo", 0)), "drum": int(res.get("drum", 0)),
		"slips": int(res.get("slips", 0)), "checked": int(res.get("checked", 0)),
		"hits": int(res.get("hits", 0)),
		"mean_ms": snappedf(float(res.get("mean_s", 0.0)) * 1000.0, 0.1),
		"sd_ms": snappedf(float(res.get("sd_s", 0.0)) * 1000.0, 0.1),
		"offset_ms": int(Settings.get_v("offset_ms")), "layout": r.layout,
		"m_total": m_total, "bm": bm,
		"hist": Array(res.get("hist", PackedInt32Array())),
		"route": " ".join(names),
		"clear": float(res.get("clear_pct", r.clear)),
	}
	if not tkc.is_empty():  # a .tkc chart: its id keys the run, its name is what the screens show
		rec["name"] = str(tkc.get("name", ""))
		rec["tkc"] = str(tkc.get("id", ""))
	var info := {"saved": false, "report": "", "autoplay": autoplay, "entry": song, "row": History.log_row(rec)}
	print(info.row)
	if autoplay:  # autoplay is for tests and demos: not a score to keep
		rec["autoplay"] = true
	else:
		info.saved = History.record(rec)
		if info.saved:
			var head := {"t": rec.t, "dir": rec.dir, "title": rec.title, "course": name, "level": rec.level,
				"speed": r.speed, "from": r.from, "to": r.to, "forfeit": forfeit, "layout": r.layout}
			if not tkc.is_empty():  # the same key as the record, and the name the screens show
				head["name"] = rec.name
			NoteLog.save(head, _note_rows(res))
	results = info  # the run is over; the run page takes it from here
	if report:
		info.report = report.finish("%s%s" % [info.row, " (left early)" if forfeit else ""])
		report = null
		print("debug report: ", info.report)
	finished.emit(rec, info)


## result().rows -> the note log's rows: [ms, kind, measure, free, key, grade, dt ms|null, ghost, bpm]
func _note_rows(res: Dictionary) -> Array:
	var rd: Dictionary = res.get("rows", {})
	var n := int(rd.get("row_count", res.get("row_count", 0)))
	var ts: PackedFloat64Array = rd.get("t_s", PackedFloat64Array())
	var dts: PackedFloat64Array = rd.get("dt_s", PackedFloat64Array())
	var bpms: PackedFloat64Array = rd.get("bpm", PackedFloat64Array())
	var ms: PackedInt32Array = rd.get("measure", PackedInt32Array())
	var ghosts: PackedInt32Array = rd.get("ghost", PackedInt32Array())
	var kinds: PackedInt32Array = rd.get("kind", PackedInt32Array())
	var frees: PackedInt32Array = rd.get("free", PackedInt32Array())
	var pressed: PackedInt32Array = rd.get("pressed", PackedInt32Array())
	var colors: PackedInt32Array = rd.get("color", PackedInt32Array())
	var hands: PackedInt32Array = rd.get("hand", PackedInt32Array())
	var grades: PackedInt32Array = rd.get("grade", PackedInt32Array())
	var out: Array = []
	for i in n:
		var key: String = "" if pressed[i] == 0 else COLOR_NAMES[colors[i]] + HAND_NAMES[hands[i]]
		out.append([roundi(ts[i] * 1000.0), KIND_NAMES[kinds[i]], ms[i], frees[i], key,
			GRADE_NAMES[grades[i]].left(1), snappedf(dts[i] * 1000.0, 0.1) if key != "" else null,
			ghosts[i], snappedf(bpms[i], 0.01)])
	return out


func _num(x: float) -> String:
	return str(int(x)) if x == int(x) else str(x)


## the debug report's course line: the name the screen shows, and for a .tkc chart the key its
## runs are saved under (so a report still says which chart of the folder it was)
func _report_course() -> String:
	if tkc.is_empty():
		return "%s ★%s" % [course.name, course.level]
	return "%s ★%s (%s)" % [course.name, course.level, chart_key]


# ---------- drawing ----------

const HUD_HZ := 60  ## the HUD's animations redraw at most this often (a hit redraws it at once)
var ink: CanvasItem = self  ## where Hud draws: the layer being drawn
var _back: Node2D  ## backdrop + title slab
var _hud_layer: Node2D  ## score, gauge, panels, song bar
var _back_sig := ""
var _hud_sig := ""
var _hud_at := 0
var _layer_us := 0  ## layer drawing since the last frame, for the debug report
var _scroll_k := 1.0  ## the scroll setting, read once a frame in _draw_all (not per note)


func _x_at(t: float, n: Dictionary, now: float) -> float:
	return JUDGE_X + (t - now) * (n.bpm / 60.0) * PER_BEAT * _scroll_k * n.scroll


func _text(s: String, pos: Vector2, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		pos.x -= width / 2.0 if width > 0 else font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		pos.x -= font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _draw() -> void:
	var t0 := Time.get_ticks_usec()
	_mark_at = t0
	_draw_all()
	if report and run and not results:
		var draw_us := Time.get_ticks_usec() - t0 + _layer_us  # the layers drawn since the last frame count too
		_layer_us = 0
		var interval := (t0 - _last_draw) / 1000.0 if _last_draw else 0.0
		report.frame(t0, interval, _proc_us / 1000.0, draw_us / 1000.0, _draw_chart, clock)
		if interval > DebugReport.SLOW_MS:
			var parts := []
			for k in _sec:
				if _sec[k] > 500:
					parts.append("%s %.1f" % [k, _sec[k] / 1000.0])
			report.event(t0, _draw_chart, "SLOW", "%.1f ms frame; our time: %s" % [interval, ", ".join(parts) if parts.size() else "under 0.5 ms per part"])
	_last_draw = t0


func _draw_all() -> void:
	C_LANE = Palette.plate
	C_PANEL = Palette.panel
	C_BAR = Palette.rim
	C_PAPER = Palette.paper
	C_MIST = Palette.mist
	C_ACCENT = Palette.accent
	var W := get_viewport_rect().size.x
	var H := 720.0 if preview else get_viewport_rect().size.y  # the preview shows a strip of a 1280x720 screen
	if course.is_empty():
		return
	var now := chart_now() if run else -INF
	_scroll_k = float(Settings.get_v("scroll"))
	_draw_chart = now
	var cur = null
	if run:
		for b in run.bars:  # bars() near now; the last one started is the current measure
			if b.t <= now:
				cur = b
	var gogo: bool = run != null and int(run.gogo) == 1
	var top := LANE_Y - LANE_H / 2.0

	var beat := int(floor((now - cur.t) * cur.bpm / 60.0)) if cur else 0  # skin overlay frame
	if not skin.lane(self, W, LANE_Y, gogo):
		Look.lane(self, W, LANE_Y, gogo)
	if run and Settings.get_v("fx_rings"):
		_hit_glow(top)
	var br: String = str(run.branch) if run else ""
	if br == "E" or br == "M":
		draw_rect(Rect2(0, top, W, LANE_H), Color(0.78, 0.31, 1, 0.18) if br == "M" else Color(0.24, 0.59, 1, 0.18))
	if not skin.target(self, JUDGE_X, LANE_Y, gogo):
		Look.target(self, LANE_Y)

	_mark("draw lane")
	if run:
		if run.judge and Settings.get_v("fx_explosion"):
			skin.explosion(self, JUDGE_X, LANE_Y, run.judge, Time.get_ticks_msec())  # under the notes
		for b in run.bars:
			var x := _x_at(b.t, b, now)
			if x > -20 and x < W and not skin.barline(self, x, top, LANE_H):  # on to the screen edge, under the left panel as the notes go
				Look.barline(self, x, LANE_Y)
		var hands: bool = Settings.get_v("hands") and run.alt
		var labels := []  ## [x, note] for the hand labels, drawn after the notes
		for i in range(run.notes.size() - 1, -1, -1):  # back to front: earlier notes on top
			var n: Dictionary = run.notes[i]
			if n.t > now + 12.0 or (n.t < now - 3.0 and n.get("end") == null):
				continue
			var x := _x_at(n.t, n, now)
			if n.get("end") != null:
				_draw_roll(n, x, _x_at(n.end, n, now), now, W, beat)
				continue
			if x > W + 60 or x < -60 or (n.judged != "" and n.judged != "bad"):
				continue
			if not skin.note(self, Vector2(x, LANE_Y), n.kind, beat):
				Look.note(self, Vector2(x, LANE_Y), n.kind, 0.3 if n.judged != "" else 1.0)
			if hands and x > PANEL_W + NOTE_R:
				labels.append([x, n])
		# the hand labels after the notes (they sit under the lane, never on a note): text between
		# notes broke the notes' batching
		for xl in labels:
			var n: Dictionary = xl[1]
			if n.free and n.judged == "":  # either hand starts this stretch
				_text("R/L", Vector2(xl[0], LANE_Y + LANE_H / 2.0 + 30), 17, Color(0.3, 0.3, 0.3) if preview_bare else Color(C_MIST, 0.8), HORIZONTAL_ALIGNMENT_CENTER)
			else:
				var h: String = str(n.hand)  # the label the core says to show; darker inks on the skin page's paper
				var hc := (Color("#2f6fae") if h == "L" else Color("#b5602a")) if preview_bare else (Color("#a8d8ff") if h == "L" else Color("#ffd0a8"))
				_text(h, Vector2(xl[0], LANE_Y + LANE_H / 2.0 + 30), 20, hc, HORIZONTAL_ALIGNMENT_CENTER)

	_mark("draw notes")
	# left panel and drum, over the notes so misses slide under it (not in the maker's preview:
	# the strip is the lane alone, so the drum and its ring stay out of it)
	var pads: Dictionary = run.pads if run else {}
	if not preview or preview_drum:
		if not skin.bar_left(self, LANE_Y):
			Look.bar_left(self, LANE_Y)
		if not skin.drum(self, LANE_Y, pads, Time.get_ticks_msec()):
			Look.drum(self, LANE_Y, pads, Time.get_ticks_msec(), Settings.get_v("fx_rings"), run.layout if run else Settings.layout())
	if not preview and run and run.stats.combo >= 10:  # combo on the drum, as on the cabinet
		var label := str(run.stats.combo)
		var cx: float = skin.drum_x()
		if cx < 0.0:
			cx = DRUM_X
		var wide := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		var pop: float = 1.0 + 0.22 * (1.0 - _ease_out(float(Time.get_ticks_msec() - _combo_at) / COMBO_POP_MS))
		var ink: Color = C_ACCENT if run.stats.combo >= 100 else C_PANEL if skin.kind_of("drum") == "builtin" else C_PAPER
		draw_set_transform(Vector2(cx, LANE_Y + 9), 0.0, Vector2(pop, pop))
		if skin.kind_of("drum") != "builtin":  # skin drums vary: outlined so it reads on any face
			draw_string_outline(font, Vector2(-wide / 2.0, 0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 6, Color(0.1, 0.05, 0.1))
		draw_string(font, Vector2(-wide / 2.0, 0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ink)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if skin.kind_of("drum") == "builtin" and _cjk:  # "combo", under the number as on the cabinet
			var cw := _cjk.get_string_size("コンボ", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			draw_string(_cjk, Vector2(cx - cw / 2.0, LANE_Y + 27), "コンボ", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(C_PANEL, 0.75))

	_mark("draw drum")
	if run:
		if Settings.get_v("fx_explosion") and run.judge and skin.kind_of("explosion") != "argon":
			Look.burst(self, LANE_Y, run.judge, Time.get_ticks_msec())
		_mark("draw burst")
		_draw_balloons(now)
		_draw_flying(W)
		_mark("draw flying")
		_draw_judgement()  # last: over the hit note flying up out of the judge circle
	else:
		_text("Space or ` to start · %s · Esc back" % Settings.keys_text(), Vector2(JUDGE_X + 80, LANE_Y + 7), 20, C_MIST)
	if Time.get_ticks_msec() - _marked_at < 900:
		_text("stutter marked (F9)", Vector2(W - 24, 30), 16, C_ACCENT, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_roll(n: Dictionary, x1: float, x2: float, now: float, W: float, beat: int) -> void:
	if now > n.end or x1 > W:
		return
	if n.kind == "balloon" and (now >= n.t or n.has("popped_at")):
		return  # at the judge mark it's drawn on top by _draw_balloons
	if skin.roll(self, maxf(x1, JUDGE_X), x2, LANE_Y, n.kind, beat):
		if n.kind == "balloon" and now >= n.t:
			_text(str(maxi(0, n.count - n.hits)), Vector2(JUDGE_X, LANE_Y + 7), 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var r := (BIG_R if n.kind == "bigroll" else NOTE_R)
	var col := C_BALLOON if n.kind == "balloon" else C_ROLL
	var x := maxf(x1, JUDGE_X)
	if n.kind != "balloon":
		draw_rect(Rect2(x, LANE_Y - r, maxf(0, x2 - x), r * 2), col)
		draw_circle(Vector2(x2, LANE_Y), r, col, true, -1, true)
	draw_circle(Vector2(x, LANE_Y), r, col, true, -1, true)
	if n.kind == "balloon" and now >= n.t:
		_text(str(maxi(0, n.count - n.hits)), Vector2(x, LANE_Y + 7), 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)


## Balloons, as in Taiko: once at the judge mark one sits there with the don hits still needed,
## swelling as it's hit (with a little bounce per hit) and a ring counting down its time; at
## its count it bursts and is gone; if time runs out it shrinks away.
func _draw_balloons(now: float) -> void:
	var t := Time.get_ticks_msec()
	for n in run.rolls:
		if n.kind != "balloon" or now < n.t:
			continue
		var c := Vector2(JUDGE_X, LANE_Y)
		if n.has("popped_at"):
			var p: float = (t - n.popped_at) / 450.0
			if p >= 1.0:
				continue
			var col := C_BALLOON
			col.a = 1.0 - p
			var r := NOTE_R * 1.7
			draw_arc(c, r + 60.0 * (1.0 - (1.0 - p) ** 3), 0, TAU, 48, col, 8.0 * (1.0 - p) + 1.0, true)
			for k in 10:  # pieces flying off
				var a := TAU * k / 10.0 + 0.3
				var d := r + 90.0 * (1.0 - (1.0 - p) ** 2)
				draw_circle(c + Vector2(cos(a), sin(a)) * d, 7.0 * (1.0 - p), col, true, -1, true)
			continue
		var over: float = now - n.end
		if over > 0.35:
			continue
		var fill: float = float(n.hits) / maxf(1.0, n.count)
		var bounce: float = 0.14 * maxf(0.0, 1.0 - (t - n.get("hit_at", -100000)) / 140.0)
		var sc: float = (1.0 + 0.7 * fill + bounce) * (1.0 - clampf(over / 0.35, 0.0, 1.0))
		if sc <= 0.01:
			continue
		if not skin.note(self, c, "balloon", 0, sc):
			draw_circle(c, NOTE_R * sc, C_BALLOON, true, -1, true)
			draw_arc(c, NOTE_R * sc, 0, TAU, 48, Color(0.05, 0.06, 0.09), 3, true)
		var left: float = clampf((n.end - now) / maxf(0.01, n.end - n.t), 0.0, 1.0)  # time left
		draw_arc(c, NOTE_R * sc + 10.0, -PI / 2.0, -PI / 2.0 + TAU * left, 48, Color(C_PAPER, 0.85), 4, true)
		var label := str(maxi(0, n.count - n.hits))
		var fs := 30 + int(10.0 * fill)
		var at := c + Vector2(-font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / 2.0, fs * 0.35)
		draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color(0.1, 0.03, 0.08))
		draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


func _gauge_rect(W: float) -> Rect2:
	var gy := LANE_Y - LANE_H / 2.0 - 52
	return Rect2(JUDGE_X, gy, minf(620.0, W - JUDGE_X - 90), 16)


## Hit notes fly from the judge mark to the right end of the gauge, in an arc (x steady,
## height a parabola), and the gauge end flashes as each one lands.
func _draw_flying(W: float) -> void:
	var t := Time.get_ticks_msec()
	var g := _gauge_rect(W)
	var end := Vector2(g.end.x, g.position.y + g.size.y / 2.0)
	var start := Vector2(JUDGE_X, LANE_Y)
	var keep := []
	for f in run.flying:
		var p: float = (t - f.at) / FLY_MS
		if p >= 1.0:
			run.landed = t
			continue
		keep.append(f)
		if not Settings.get_v("fx_fly"):
			continue
		var pos := start.lerp(end, p) - Vector2(0, FLY_ARC * 4.0 * p * (1.0 - p))
		var pop: float = 1.0 + 0.18 * (1.0 - _ease_out(p / 0.22))  # leaves the mark a little large
		var sc: float = (0.55 if f.kind == "roll" else 1.0) * pop * lerpf(1.0, 0.6, p)
		var k: String = "roll" if f.kind == "roll" else f.kind.to_upper() if f.big else f.kind
		if skin.note(self, pos, k, 0, sc):
			continue
		var r: float = (BIG_R if f.big else NOTE_R) * sc
		var col: Color = C_ROLL if f.kind == "roll" else C_DON if f.kind == "d" else C_KA
		draw_circle(pos, r, col, true, -1, true)
		draw_arc(pos, r, 0, TAU, 32, Color(0.05, 0.06, 0.09), 2.5, true)
	run.flying = keep
	var since: float = t - run.landed
	if since < 180.0 and Settings.get_v("fx_rings"):
		var col := C_ACCENT
		col.a = 1.0 - since / 180.0
		draw_circle(end, 14.0 + since / 18.0, col, true, -1, true)


func _draw_judgement() -> void:
	var j = run.judge
	var t := Time.get_ticks_msec()
	if not j:
		return
	if not skin.judge(self, font, JUDGE_X, LANE_Y, j, t) and t - j.at < JUDGE_MS and Settings.get_v("fx_judge"):
		Look.judge(self, LANE_Y, j, t, font, _cjk)  # argon draws its own (GREAT / OK / MISS)
	if j.slip and t - j.at < 350:
		_text("same hand", Vector2(JUDGE_X, LANE_Y + LANE_H / 2.0 + 56), 15, Color("#ff5a5a"), HORIZONTAL_ALIGNMENT_CENTER)
	var bf = run.branch_flash
	if bf and t - bf.at < 1400:
		var c: Color = {"N": Color("#c9d1e0"), "E": Color("#7cc4ff"), "M": Color("#e09bff")}[bf.b]
		c.a = minf(1.0, (1400 - (t - bf.at)) / 400.0)
		_text("%s branch" % BRANCH_NAME[bf.b], Vector2(JUDGE_X + 60, LANE_Y - LANE_H / 2.0 - 12), 20, c)


## The cabinet's judgement: it lands large and settles at once, then drifts up and fades.
## The built-in skin writes 良 / 可 / 不可, as the cabinet does; the words are the fallback
## when no CJK face is installed.
## The lane lights up around the judge mark for a moment after a hit. Three stacked rects
## give it a soft edge without a texture or a shader.
func _hit_glow(top: float) -> void:
	var age := Time.get_ticks_msec() - _flash_at
	if age >= HIT_FLASH_MS or run.judge == null or run.judge.grade == "bad":
		return
	var k: float = 1.0 - float(age) / HIT_FLASH_MS
	var big: float = 1.8 if run.judge.big else 1.0
	for i in 3:
		var w := 170.0 - i * 45.0
		var col := _flash_col
		col.a = 0.05 * k * big * (i + 1)
		draw_rect(Rect2(JUDGE_X - w / 2.0, top, w, LANE_H), col)


## The backdrop and the title slab (layer _back): redrawn when _layer_sigs() says they changed.
func _draw_back() -> void:
	var t0 := Time.get_ticks_usec()
	ink = _back
	var W := get_viewport_rect().size.x
	var H := 720.0 if preview else get_viewport_rect().size.y  # the preview shows a strip of a 1280x720 screen
	if not (preview and preview_bare):
		Hud.backdrop(self, W, H)
	if not course.is_empty() and not preview:  # the maker's preview is the lane alone: no title slab
		Hud.header(self, W)
	ink = self
	_layer_us += Time.get_ticks_usec() - t0


## Score, gauge, panels and the song bar (layer _hud_layer): redrawn on a hit, else at most
## HUD_HZ times a second for its count-ups, fades and the song bar's playhead.
func _draw_hud_layer() -> void:
	if run == null or course.is_empty() or preview:  # the preview is the lane alone
		return
	var t0 := Time.get_ticks_usec()
	ink = _hud_layer
	var now := chart_now()
	var cur = null
	for b in run.bars:  # bars() near now; the last one started is the current measure
		if b.t <= now:
			cur = b
	Hud.hud(self, get_viewport_rect().size.x, cur, str(run.branch))
	ink = self
	_layer_us += Time.get_ticks_usec() - t0


## Queue the layers that changed (once a drawn frame): the backdrop on a new song, cover, size or
## run options; the HUD on any judged hit or count change, else at most HUD_HZ times a second.
func _update_layers() -> void:
	var back_sig := str([get_viewport_rect().size, preview, cover, song.get("title", ""), song.get("sub", ""),
		course.get("level", ""), _course_key(), autoplay, Palette.PRINT_INK,
		[run.speed, run.from, run.to, run.layout] if run else null])
	if back_sig != _back_sig:
		_back_sig = back_sig
		_back.queue_redraw()
	var hud_sig := str([run.stats, run.branch, run.marks.size(), run.ticks.size(), best_score, get_viewport_rect().size]) if run else ""
	var t := Time.get_ticks_msec()
	if hud_sig != _hud_sig or (run and t - _hud_at >= 1000 / HUD_HZ):
		_hud_sig = hud_sig
		_hud_at = t
		_hud_layer.queue_redraw()


func _course_key() -> String:
	return str(course.get("name", "")) + "|" + str(course.get("course", ""))


## lines for the stats overlay (F3) while a run is going
func stats_lines() -> Array:
	if not visible or not run:
		return []
	return [
		"sound delay %.1f ms (driver reports %.1f)" % [SongClock.latency() * 1000.0, AudioServer.get_output_latency() * 1000.0],
		"clock vs mixer %+.1f ms (slew %+.1f, glitches %d)" % [clock.err_ms, clock.drift_ms, clock.rejected],
		"offset %d ms" % int(Settings.get_v("offset_ms")),
	]
