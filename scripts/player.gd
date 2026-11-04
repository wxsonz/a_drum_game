class_name Player
extends Node2D
## The lane: plays one course, judges the drum keys (Settings.keymap), draws it all, shows results.
## Port of taiko_sim/src/game.js. Drawn in the 1280x720 viewport with taiko-web's arcade
## geometry: notes 70/106, lane 130, left panel 332, judge mark at 413, 250 per beat at
## scroll 1 (about 3.5 beats ahead of the judge mark).

signal exited  ## Esc from results / idle: back to the song list
signal finished(rec: Dictionary, info: Dictionary)  ## the run is over: its record, and {saved, report, row, autoplay, entry}; the run page shows it

var _keymap := {}  ## physical key -> [colour, hand], from the settings when a run starts
## the four parts of the drum, by key: outer left, inner left, inner right, outer right (as skins name them)
const PADS := ["Lk", "Ld", "Rd", "Rk"]
const WIN := {"good": 0.025, "ok": 0.075, "bad": 0.108}  # real seconds
const LEAD := 2.0  # chart seconds before the start measure
const CLEAR := {"Easy": 60, "Normal": 70, "Hard": 70, "Oni": 80, "Edit": 80}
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
var report: DebugReport  ## this run's debug report (written when the run ends)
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


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and run and not results:
		_finish(true)  # still write the debug report


func _exit_tree() -> void:
	DebugReport.wait_all()


func setup(entry: Dictionary, parsed: Dictionary, course_name: String, audio: AudioStream) -> void:
	song = entry
	chart = parsed
	stream = audio
	song_player.stream = audio
	course = chart.courses[0]
	for c in chart.courses:
		if c.name == course_name or (course_name == "Ura" and c.name == "Edit"):
			course = c


# ---------- run ----------

## opts: from (measure), to (measure, 0 = end), speed
func start(opts := {}) -> void:
	stop()
	_keymap = Settings.keymap()
	var from: int = maxi(1, opts.get("from", 1))
	var to: int = opts.get("to", 0)
	var speed: float = opts.get("speed", 1.0)
	var m_from = course.measures[0]
	for m in course.measures:
		if m.m >= from:
			m_from = m
			break
	var end_t: float = course.end + 1.0
	if to > 0:
		for m in course.measures:
			if m.m > to:
				end_t = m.t
				break
	var base: float = m_from.t - float(opts.get("lead", LEAD))  # chart time at the start
	run = {
		"from": from, "to": to, "speed": speed, "end_t": end_t,
		"route": course.branches.map(func(_g): return "N"),
		"pending": course.branches.duplicate(),
		"notes": [], "copies": {}, "total": 1,
		"stats": {"good": 0, "ok": 0, "bad": 0, "combo": 0, "max_combo": 0, "slips": 0, "checked": 0, "drum": 0, "gauge": 0.0},
		"clear": CLEAR.get(course.base if course.base != "" else course.name, 80),
		"by_measure": {}, "last_hand": "", "judge": null, "pads": {}, "branch_flash": null, "errs": [],
		"flying": [], "landed": -100000,
		"layout": Settings.layout(), "alt": History.is_alternating(Settings.layout()),  ## alt: hands can alternate, so hand labels and slips apply
		"flip": {},  ## stretch (n.seg) -> true when its labels are swapped to the hand actually used
		"ticks": [],  ## the latest hits for the timing bar: [msec, dt (s, + = late), grade]
		"marks": [],  ## where in the song it went wrong: [chart time, 0 = BAD / 1 = same hand]
		"density": [], "span": [0.0, 1.0],  ## notes per second across the part being played, for the progress ribbon
	}
	results = null
	_lay_notes()
	Hud.prepare(self)
	_score_shown = 0.0
	_gauge_shown = 0.0
	_prev_gauge = 0.0
	_combo_at = -100000
	_flash_at = -100000
	_clear_at = -100000
	report = null if Settings.args.has("no-report") else DebugReport.new()  # --no-report: test runs leave your reports alone
	if report: report.begin({
		"song": "%s (%s)" % [song.get("title", chart.title), song.get("dir", "")],
		"course": "%s ★%s" % [course.name, course.level], "skin": skin.name,
		"practice": "m%d–%s at %s×" % [from, str(to) if to > 0 else "end", _num(speed)], "_speed": speed,
		"offset / scroll": "%d ms / %s" % [int(Settings.get_v("offset_ms")), Settings.get_v("scroll")],
		"autoplay": autoplay,
	})
	_last_draw = 0
	if Settings.args.has("timing-log"):  # lets outside tools line their samples up with the report
		print("run start ticks_usec %d unix %.6f" % [Time.get_ticks_usec(), Time.get_unix_time_from_system()])
	clock.start(song_player, base - chart.offset, speed)


func stop() -> void:
	if _song_fade:
		_song_fade.kill()
		_song_fade = null
	song_player.volume_db = 0.0
	clock.stop()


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
	return clock.now() + chart.offset


## (Re)build run.notes along the current branch route, keeping notes already judged.
func _lay_notes() -> void:
	var r = run
	var notes := Tja.path(course, func(g): return r.route[g.i])
	r.notes = []
	for o in notes:
		if o.m < r.from or (r.to > 0 and o.m > r.to):
			continue
		if not r.copies.has(o.i):
			var n: Dictionary = o.duplicate()
			n.judged = ""
			n.hits = 0
			r.copies[o.i] = n
		r.notes.append(r.copies[o.i])
	r.notes.sort_custom(func(a, b): return a.t < b.t)
	r.hits = r.notes.filter(func(n): return n.kind in Tja.HIT_KINDS)
	r.rolls = r.notes.filter(func(n): return n.get("end") != null)
	Tja.assign_hands(r.hits, r.rolls, r.speed)
	r.total = maxi(1, r.hits.size())
	r.cursor = 0  # first unjudged hit note
	_advance()


## the hand to show for a note: its stretch's alternation, swapped if the player started (or
## continued after a slip) on the other hand
func _hand_of(n: Dictionary) -> String:
	if run.flip.get(n.seg, false):
		return "R" if n.hand == "L" else "L"
	return n.hand


func _advance() -> void:
	while run.cursor < run.hits.size() and run.hits[run.cursor].judged != "":
		run.cursor += 1


## Branch choice the way the charts expect it: accuracy (p) or drumroll hits (r) over the
## section so far, read one measure before the branch starts.
func _decide(g: Dictionary) -> void:
	var r = run
	var in_sec := func(n): return n.t >= g.sectionT and n.t < g.decideT
	var v := 0.0
	if g.type == "r":
		for n in r.notes:
			if n.get("end") != null and in_sec.call(n):
				v += n.hits
	else:
		var hs: Array = r.notes.filter(func(n): return n.has("hand") and in_sec.call(n))
		for n in hs:
			v += 1.0 if n.judged == "good" else 0.5 if n.judged == "ok" else 0.0
		v = v / hs.size() * 100.0 if hs.size() else 0.0
	var b := "M" if v >= g.y else "E" if v >= g.x else "N"
	if report:
		report.event(Time.get_ticks_usec(), chart_now(), "BRANCH", "%s (%s %.1f; needs %.0f / %.0f)" % [BRANCH_NAME[b], "drumroll hits" if g.type == "r" else "accuracy %", v, g.x, g.y])
	if b != r.route[g.i]:
		r.route[g.i] = b
		var t0 := Time.get_ticks_usec()
		_lay_notes()
		if report:
			report.event(Time.get_ticks_usec(), chart_now(), "BRANCH", "notes re-laid in %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	r.branch_flash = {"b": b, "at": Time.get_ticks_msec()}


func _branch_at(t: float) -> String:
	for g in course.branches:
		if t >= g.t and t < g.endT:
			return run.route[g.i]
	return ""


func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_sec.clear()
	_mark_at = t0
	clock.update(delta)
	_mark("clock")
	if run and not results:
		var now := chart_now()
		if autoplay:
			for b in run.rolls:  # mash don on balloons, about 14 hits a second
				if b.kind == "balloon" and b.t <= now and now <= b.end and Time.get_ticks_msec() - b.get("auto_at", 0) > 70:
					b.auto_at = Time.get_ticks_msec()
					_hit("d", "R", now)
			while run.cursor < run.hits.size() and run.hits[run.cursor].t <= now:
				var n: Dictionary = run.hits[run.cursor]
				_hit(n.kind.to_lower(), n.hand, n.t)
		while run.pending.size() and now >= run.pending[0].decideT + WIN.bad:
			_decide(run.pending.pop_front())
		while run.cursor < run.hits.size() and (now - run.hits[run.cursor].t) / run.speed > WIN.bad:
			_judge(run.hits[run.cursor], "bad", "")
			_advance()
		if now > run.end_t + 0.5:
			_finish()
	_mark("judge")
	if Settings.render_due:
		queue_redraw()
	_animate(delta)
	_proc_us = Time.get_ticks_usec() - t0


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


# ---------- input ----------

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var usec := Time.get_ticks_usec()  # first thing: when the key reached us
	var code: Key = event.physical_keycode
	if _keymap.has(int(code)):
		var key: Array = _keymap[int(code)]
		if not skin.play(key[0]):
			drum_players[key[0]].play()
		if run and not results:
			var t: float = clock.heard(usec) + chart.offset - float(Settings.get_v("offset_ms")) / 1000.0 * run.speed
			if timing_log:
				var unix := Time.get_unix_time_from_system() - (Time.get_ticks_usec() - usec) / 1e6
				print("key %s %.6f %.6f" % [key[0] + key[1], unix, t])
			_hit(key[0], key[1], t, PADS[key[2]])
		get_viewport().set_input_as_handled()
	elif code == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if run and not results:
			_finish(true)
		else:
			stop()
			run = null
			results = null
			exited.emit()
	elif code == KEY_SPACE or _is_restart_key(event):
		get_viewport().set_input_as_handled()
		start({"from": run.from, "to": run.to, "speed": run.speed} if run else {})
	elif code == KEY_F9 and run and not results and report:
		report.mark(usec, clock.heard(usec) + chart.offset)
		_marked_at = Time.get_ticks_msec()


## The ` / ~ key: a second restart, far from the drum keys. Matched by where it is (the key left of 1;
## Godot calls that position QUOTELEFT or, on some setups, SECTION) and by what it types.
static func _is_restart_key(event: InputEventKey) -> bool:
	return event.physical_keycode in [KEY_QUOTELEFT, KEY_SECTION] or event.keycode in [KEY_QUOTELEFT, KEY_ASCIITILDE]


func _hit(color: String, hand: String, t: float, pad := "") -> void:
	var r = run
	r.pads[pad if pad != "" else hand + color] = Time.get_ticks_msec()  # a key lights its own part, whatever colour it plays
	for n in r.rolls:
		if n.t <= t and t <= n.end:
			if n.kind == "balloon":  # don hits only; it pops at its count (see _draw_balloons)
				if color == "d" and n.hits < n.count:
					n.hits += 1
					r.stats.drum += 1
					n.hit_at = Time.get_ticks_msec()
					if n.hits >= n.count:
						n.popped_at = n.hit_at
						if not skin.play("bigd"):
							skin.play("finish")
			else:
				n.hits += 1
				r.stats.drum += 1
				r.flying.append({"kind": "roll", "big": false, "at": Time.get_ticks_msec(), "grade": ""})
			return
	if r.cursor >= r.hits.size():
		return
	var n: Dictionary = r.hits[r.cursor]
	var dt: float = (t - n.t) / r.speed
	if dt < -WIN.bad:  # far too early: ignored, but the diagnose page counts it
		n.ghost = n.get("ghost", 0) + 1
		return
	var grade := "bad" if n.kind.to_lower() != color else "good" if absf(dt) <= WIN.good else "ok" if absf(dt) <= WIN.ok else "bad"
	n.dt = dt
	n.key = color + hand
	r.ticks.append([Time.get_ticks_msec(), dt, grade])
	if r.ticks.size() > 40:
		r.ticks.pop_front()
	if grade != "bad":
		r.errs.append(dt)
	if report:
		report.event(Time.get_ticks_usec(), t, "KEY", "%s%s  %-4s %+.1f ms" % [color, hand, grade.to_upper(), dt * 1000.0])
	_judge(n, grade, hand)
	_advance()


## A slip = the same hand as on the previous note (alternation broken). Not checked on a free
## note (first after a roll, balloon or long break: either hand is fine) or right after a miss
## (no previous hand). Each hit also re-anchors its stretch's R/L labels to the hand used, so
## after a free start or a slip the labels follow how you're actually playing.
func _judge(n: Dictionary, grade: String, hand: String) -> void:
	var s = run.stats
	n.judged = grade
	s[grade] += 1
	var now_ms := Time.get_ticks_msec()
	_combo_at = now_ms  # the combo swells, the lane glows, the gauge bar brightens
	_flash_at = now_ms
	_flash_col = JUDGE_COL[grade]
	if grade == "bad":
		if s.combo >= 20:
			skin.play("combobreak")
		s.combo = 0
	else:
		s.combo += 1
		s.max_combo = maxi(s.max_combo, s.combo)
		skin.combo(s.combo)
		if hand != "" and (n.kind == "D" or n.kind == "K"):
			if not skin.play("bigd" if n.kind == "D" else "bigk"):
				skin.play("finish")
	s.gauge = clampf(s.gauge + {"good": 1.0, "ok": 0.5, "bad": -1.0}[grade] * 100.0 / run.total, 0.0, 100.0)
	var slip := false
	if run.alt and hand != "" and run.last_hand != "" and not n.free:
		s.checked += 1
		if hand == run.last_hand:
			s.slips += 1
			slip = true
	if hand != "":
		run.flip[n.seg] = hand != n.hand
	run.last_hand = hand
	if grade == "bad":
		run.marks.append([n.t, 0])
	elif slip:
		run.marks.append([n.t, 1])
	var bm: Dictionary = run.by_measure.get_or_add(n.m, {"good": 0, "ok": 0, "bad": 0, "slip": 0})
	bm[grade] += 1
	if slip:
		bm.slip += 1
	run.judge = {"grade": grade, "slip": slip, "at": Time.get_ticks_msec(), "big": n.kind == "D" or n.kind == "K", "kind": n.kind}
	if hand != "" and grade != "bad":  # the note jumps off toward the gauge
		run.flying.append({"kind": n.kind.to_lower(), "big": n.kind == "D" or n.kind == "K", "at": Time.get_ticks_msec(), "grade": grade})


func summary() -> Dictionary:
	var s = run.stats
	return {
		"score": roundi((2.0 * s.good + s.ok) / (2.0 * run.total) * 1e6) + s.drum * 100,
		"gauge": snappedf(s.gauge, 0.1),
	}


func _finish(forfeit := false) -> void:
	if forfeit:  # left early: the music stops. A run that played to its end lets the song play on under
		stop()  # the run page, to its own end (then silence), and fades out when you leave the page
	var r = run
	var s = r.stats
	var sum := summary()
	var cleared: bool = not forfeit and sum.gauge >= r.clear
	var name: String = "Ura" if course.name == "Edit" else course.name
	# hit timing: mean (+ = late) and spread of GOOD/OK hits
	var mean := 0.0
	var sd := 0.0
	if r.errs.size():
		for e in r.errs:
			mean += e
		mean /= r.errs.size()
		for e in r.errs:
			sd += (e - mean) ** 2
		sd = sqrt(sd / r.errs.size())
	var bm := {}  # measure -> [good, ok, bad, slips]: where in the song the run went wrong
	for m in r.by_measure:
		var b: Dictionary = r.by_measure[m]
		bm[str(m)] = [b.good, b.ok, b.bad, b.slip]
	var rec := {
		"t": snappedf(Time.get_unix_time_from_system(), 0.001), "dir": song.get("dir", ""),
		"title": song.get("title", chart.get("title", "?")), "course": name, "level": str(course.level),
		"speed": r.speed, "from": r.from, "to": r.to, "partial": r.from > 1 or r.to > 0 or r.speed != 1.0,
		"forfeit": forfeit, "cleared": cleared,
		"good": s.good, "ok": s.ok, "bad": s.bad, "total": r.total, "score": sum.score, "gauge": sum.gauge,
		"max_combo": s.max_combo, "drum": s.drum, "slips": s.slips, "checked": s.checked,
		"hits": r.errs.size(), "mean_ms": snappedf(mean * 1000.0, 0.1), "sd_ms": snappedf(sd * 1000.0, 0.1),
		"offset_ms": int(Settings.get_v("offset_ms")), "layout": r.layout,
		"m_total": int(course.measures[-1].m) if course.measures.size() else 0, "bm": bm,
		"hist": History.timing_hist(r.errs), "route": " ".join(r.route) if course.branches.size() else "", "clear": r.clear,
	}
	var info := {"saved": false, "report": "", "autoplay": autoplay, "entry": song, "row": History.log_row(rec)}
	print(info.row)
	if autoplay:  # autoplay is for tests and demos: not a score to keep
		rec["autoplay"] = true
	else:
		info.saved = History.record(rec)
		if info.saved:
			NoteLog.save({"t": rec.t, "dir": rec.dir, "title": rec.title, "course": name, "level": rec.level, "speed": r.speed, "from": r.from, "to": r.to, "forfeit": forfeit, "layout": r.layout}, NoteLog.rows_from(r.hits))
	results = info  # the run is over; the run page takes it from here
	if report:
		info.report = report.finish("%s%s" % [info.row, " (left early)" if forfeit else ""])
		report = null
		print("debug report: ", info.report)
	finished.emit(rec, info)


func _num(x: float) -> String:
	return str(int(x)) if x == int(x) else str(x)


# ---------- drawing ----------

func _x_at(t: float, n: Dictionary, now: float) -> float:
	return JUDGE_X + (t - now) * (n.bpm / 60.0) * PER_BEAT * float(Settings.get_v("scroll")) * n.scroll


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
		var draw_us := Time.get_ticks_usec() - t0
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
	var H := get_viewport_rect().size.y
	Hud.backdrop(self, W, H)
	if course.is_empty():
		return
	Hud.header(self, W)
	_mark("draw title")
	var now := chart_now() if run else -INF
	_draw_chart = now
	var cur = null
	if run:
		for m in course.measures:
			if m.t <= now:
				cur = m
	var gogo: bool = cur != null and cur.gogo
	var top := LANE_Y - LANE_H / 2.0

	var beat := int(floor((now - cur.t) * cur.bpm / 60.0)) if cur else 0  # skin overlay frame
	if not skin.lane(self, W, LANE_Y, gogo):
		Look.lane(self, W, LANE_Y, gogo)
	if run and Settings.get_v("fx_rings"):
		_hit_glow(top)
	var br := _branch_at(now) if run else ""
	if br == "E" or br == "M":
		draw_rect(Rect2(0, top, W, LANE_H), Color(0.78, 0.31, 1, 0.18) if br == "M" else Color(0.24, 0.59, 1, 0.18))
	if not skin.target(self, JUDGE_X, LANE_Y, gogo):
		Look.target(self, LANE_Y)

	_mark("draw lane")
	if run:
		if run.judge and Settings.get_v("fx_explosion"):
			skin.explosion(self, JUDGE_X, LANE_Y, run.judge, Time.get_ticks_msec())  # under the notes
		for m in course.measures:
			var x := _x_at(m.t, m, now)
			if x > JUDGE_X - 40 and x < W and not skin.barline(self, x, top, LANE_H):
				Look.barline(self, x, LANE_Y)
		var hands: bool = Settings.get_v("hands") and run.alt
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
				if n.free and n.judged == "":  # either hand starts this stretch
					_text("R/L", Vector2(x, LANE_Y + LANE_H / 2.0 + 30), 17, Color(C_MIST, 0.8), HORIZONTAL_ALIGNMENT_CENTER)
				else:
					var h := _hand_of(n)
					_text(h, Vector2(x, LANE_Y + LANE_H / 2.0 + 30), 20, Color("#a8d8ff") if h == "L" else Color("#ffd0a8"), HORIZONTAL_ALIGNMENT_CENTER)

	_mark("draw notes")
	# left panel and drum, over the notes so misses slide under it
	if not skin.bar_left(self, LANE_Y):
		Look.bar_left(self, LANE_Y)
	var pads: Dictionary = run.pads if run else {}
	if not skin.drum(self, LANE_Y, pads, Time.get_ticks_msec()):
		Look.drum(self, LANE_Y, pads, Time.get_ticks_msec(), Settings.get_v("fx_rings"), run.layout if run else Settings.layout())
	if run and run.stats.combo >= 10:  # combo on the drum, as on the cabinet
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
		if Settings.get_v("fx_explosion") and run.judge and skin.kind_of("effects") != "argon":
			Look.burst(self, LANE_Y, run.judge, Time.get_ticks_msec())
		_mark("draw burst")
		_draw_hud(W, cur, br)
		_mark("draw hud")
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


func _draw_hud(W: float, cur, br: String) -> void:
	Hud.hud(self, W, cur, br)


## lines for the stats overlay (F3) while a run is going
func stats_lines() -> Array:
	if not visible or not run:
		return []
	return [
		"audio buffer %.1f ms (driver reports %.1f)" % [SongClock.latency() * 1000.0, AudioServer.get_output_latency() * 1000.0],
		"clock vs mixer %+.1f ms (slew %+.1f, glitches %d)" % [clock.err_ms, clock.drift_ms, clock.rejected],
		"offset %d ms" % int(Settings.get_v("offset_ms")),
	]
