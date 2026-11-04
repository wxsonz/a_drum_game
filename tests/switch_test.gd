extends Node
## QA acceptance test of the switch (CONVERT-7 step 2, game/MIGRATION.md "The switch"):
## scripts/player.gd plays through TaikoCore (engine/godot), with the same numbers as before.
##
## Run (headless; needs `make && make bridge` first; an empty XDG_DATA_HOME is REQUIRED: the runs
## write settings, history and the note log under user://, the test refuses to run on a real one):
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --audio-driver Dummy res://tests/switch_test.tscn
## Prints PASS or FAIL per check, then PASS or FAIL; exit code 1 on any FAIL, 2 if it can't start.
## Add `-- no-old-tests` to skip check 3 (it runs `make old-tests`, a minute or so); `-- only=pin_run_range`
## runs one pin (checks 1 and 2 for that name) and skips check 3.
## (A scene, not --script: the autoloads (Settings, Palette) don't exist for a --script run.)
##
## What it checks:
##  1. Each tests/game/pin_run_*: the replay's inputs go through a Player; then
##     a. its record (the `finished` signal's Dictionary, what main.gd saves) and summary() equal
##        that pin's expected.dump (counts, points, gauge, hist, per-measure, route, flags...);
##     b. the Player wrote a replay log (ENGINE-11) and tools/run on that log gives the same
##        view.result as expected.dump, row by row. This is the "it plays through TaikoCore"
##        check: only a Player that sends its commands to TaikoCore leaves such a log.
##  2. A headless autoplay run of three pin charts (a range, rolls and balloons, a branching song):
##     the record equals tools/run's view.result after replaying the bridge's log.
##  3. `make old-tests` still passes.
##
## Where this stands in for the engine (the same list as tests/pin/old_run.gd, minus what the
## public API now covers):
##  - the song clock: StepClock replaces SongClock (Player.clock is public). now() and heard() give
##    what the test last set: a replay's CMD_TIME, or one tick of song time (autoplay). No audio.
##  - the physics tick: the test calls Player._physics_process(0.004) if the script has one (the
##    switched player), else Player._process(0.004) (the old one): one call per tick, 250 UPS,
##    with the engine's own calls of both turned off.
##  - hits: Player._hit(colour "d"|"k", hand "L"|"R"|"", t) is called like old_run.gd does, t =
##    audio_s + chart.offset - offset_ms / 1000 * speed. Keys can't do it: a replay's hands don't
##    fit any of the six layouts, and a "-" hand is no key. ONE function does it, _press().
##  - Esc (CMD_STOP) is a real InputEventKey sent to Player._input.
##  - the replay's `alternate` is --layout: "kddk" (alternating) or "kkdd" (not), set in
##    Settings.args before start(), as it is for the real game. The offset is Settings offset_ms.
##
## The replay log is looked for in res://logs/ and user://logs/ (ENGINE-11: logs/replay-*.txt):
## the newest replay-*.txt that appeared during a run is that run's log.

const PIN_DIR := "res://tests/game"
const DT := 0.004  # one tick at 250 UPS
const MEASURE_CAP := 1024  # FIELDS.md: arrays by measure m hold 1..1023
const BRANCH := {"N": 1, "E": 2, "M": 3}
const AUTO_CHARTS := ["pin_run_auto", "pin_run_rolls", "pin_run_branch_p"]  # chart folders, autoplay on

var fails := 0
var passes := 0
var _rec := {}  ## the record of the run just ended
var _got_rec := false
var _log_dirs: Array[String] = []
var _made_logs: Array[String] = []  ## logs this test caused and checked OK: removed at the end


## the song clock of a test: it says what the test last said
class StepClock extends SongClock:
	var at := 0.0

	func start(_p: AudioStreamPlayer, from: float, rate := 1.0) -> void:
		speed = rate
		at = from
		running = true

	func stop() -> void:
		running = false

	func heard(_usec: int) -> float:
		return at

	func now() -> float:
		return at

	func update(_delta: float) -> void:
		pass


func _ready() -> void:
	var user := OS.get_user_data_dir()
	if not (user.begins_with("/tmp/") or user.begins_with(OS.get_environment("TMPDIR") + "/")):
		printerr("switch_test: user:// is %s, not an empty XDG_DATA_HOME under /tmp. Run: " % user
			+ "XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --audio-driver Dummy res://tests/switch_test.tscn")
		get_tree().quit(2)
		return
	var root := ProjectSettings.globalize_path("res://").trim_suffix("/")
	if not FileAccess.file_exists(root.path_join("tools/run")):
		printerr("switch_test: tools/run is not built (make)")
		get_tree().quit(2)
		return
	if not ClassDB.class_exists("TaikoCore"):
		printerr("switch_test: TaikoCore is not registered (make bridge)")
		get_tree().quit(2)
		return
	_log_dirs = [root.path_join("logs"), user.path_join("logs")]
	Settings.args["no-report"] = true  # no debug report files
	History.file = "user://switch_history.jsonl"

	var args := OS.get_cmdline_user_args()
	var only := ""
	for a in args:
		if a.begins_with("only="):
			only = a.substr(5)
	for d in _pin_dirs():
		if only == "" or d == only:
			_check_pin_run(d)
	for name in AUTO_CHARTS:
		if only == "" or name == only:
			_check_autoplay(name)
	if only != "" or "no-old-tests" in args:
		print("SKIP  3. make old-tests (no-old-tests / only=)")
	else:
		_check_old_tests(root)

	for f in _made_logs:
		DirAccess.remove_absolute(f)
	print("%d checks passed, %d failed" % [passes, fails])
	print("PASS" if fails == 0 else "FAIL")
	get_tree().quit(1 if fails > 0 else 0)


func _ok(what: String) -> void:
	passes += 1
	print("PASS  ", what)


func _fail(what: String, why: String) -> void:
	fails += 1
	print("FAIL  ", what, ": ", why)


# ---------- 1. the pin runs ----------

func _pin_dirs() -> Array[String]:
	var out: Array[String] = []
	for d in DirAccess.get_directories_at(PIN_DIR):
		if d.begins_with("pin_run_") and FileAccess.file_exists(PIN_DIR.path_join(d).path_join("replay.txt")):
			out.append(d)
	out.sort()
	return out


func _check_pin_run(name: String) -> void:
	var dir := PIN_DIR.path_join(name)
	var what := "1. %s" % name
	var replay := _read_replay(dir.path_join("replay.txt"))
	if replay.is_empty():
		_fail(what, "can't read replay.txt")
		return
	var expected := _read_dump(FileAccess.get_file_as_string(dir.path_join("expected.dump")))
	var chart: Dictionary = Tja.parse(Tja.read_file(dir.path_join(replay.chart)))
	var before := _logs()

	var clock := StepClock.new()
	var player := _new_player(clock)
	var offset_ms := 0
	var speed := 1.0
	var started_at := -1
	var last: int = replay.last
	var cmds: Array = replay.cmds
	var next := 0
	var blocked := ""  ## why the run was not played (the old autoplay would never return)
	for tick in last + 1:
		if blocked != "":
			break
		var stopped := false
		while next < cmds.size() and cmds[next].tick == tick:
			var c: Dictionary = cmds[next]
			next += 1
			var a: Array = c.args
			match c.type:
				"CMD_START":
					if player.run != null:
						continue  # a second start is ignored (run B6)
					Settings.args["layout"] = "kddk" if int(a[6]) != 0 else "kkdd"
					Settings.set_v("offset_ms", int(a[4]))
					player.setup({"tja": ProjectSettings.globalize_path(dir.path_join(replay.chart))}, chart, a[0], null)
					player.autoplay = int(a[7]) != 0
					blocked = _would_hang(player)
					if blocked != "":
						break
					speed = float(a[3])
					offset_ms = int(a[4])
					player.start({"from": int(a[1]), "to": int(a[2]), "speed": speed, "lead": 2.0 + float(a[5])})
					started_at = tick
				"CMD_TIME":
					if player.run != null and tick != started_at:
						clock.at = float(a[0])
				"CMD_HIT":
					if player.run != null and player.results == null and not stopped:
						_press(player, "d" if a[0] == "don" else "k", "" if a[1] == "-" else a[1],
							float(a[2]) + chart.offset - float(offset_ms) / 1000.0 * speed)
				"CMD_STOP":
					if player.run != null and player.results == null:
						_esc(player)
					stopped = true
		_tick(player)
	if blocked != "":
		player.free()
		_fail(what + " a. record = expected.dump", blocked)
		_fail(what + " b. log through tools/run = expected.dump", blocked)
		return
	var rec := _rec
	var got := _got_rec
	var ended: bool = player.results != null
	var summary: Dictionary = player.summary() if player.run != null else {}
	player.free()

	# a. the record and summary() against expected.dump
	var want_result := int(expected.get("view.has_result", "0")) == 1
	var why := PackedStringArray()
	if ended != want_result:
		why.append("run ended: %s, want %s" % [ended, want_result])
	elif want_result:
		if not got:
			why.append("no record from the finished signal")
		else:
			why.append_array(_compare(rec, summary, expected))
	if why.is_empty():
		_ok(what + " a. record = expected.dump")
	else:
		_fail(what + " a. record = expected.dump", "; ".join(why.slice(0, 6)) + (" (+%d more)" % (why.size() - 6) if why.size() > 6 else ""))

	# b. the log the Player wrote, replayed by tools/run
	_check_log(what + " b. log through tools/run = expected.dump", before, last + 1, expected, want_result)


# ---------- 2. autoplay ----------

func _check_autoplay(name: String) -> void:
	var what := "2. autoplay %s" % name
	var dir := PIN_DIR.path_join(name)
	var replay := _read_replay(dir.path_join("replay.txt"))
	if replay.is_empty():
		_fail(what, "can't read replay.txt")
		return
	var start: Dictionary = {}
	for c in replay.cmds:
		if c.type == "CMD_START":
			start = c
			break
	var a: Array = start.args
	var from := int(a[1])
	var to := int(a[2])
	if name != "pin_run_auto":
		from = 1  # the whole course
		to = 0
	var chart: Dictionary = Tja.parse(Tja.read_file(dir.path_join(replay.chart)))
	var before := _logs()

	var clock := StepClock.new()
	var player := _new_player(clock)
	Settings.args["layout"] = "kddk"
	Settings.set_v("offset_ms", 0)
	player.setup({"tja": ProjectSettings.globalize_path(dir.path_join(replay.chart))}, chart, a[0], null)
	player.autoplay = true
	var hang := _would_hang(player)
	if hang != "":
		player.free()
		_fail(what + ": record = tools/run on the log", hang)
		return
	player.start({"from": from, "to": to, "speed": 1.0, "lead": 2.0})
	var ticks := 0
	var limit := int((chart.courses[0].end + 30.0) / DT)
	while player.results == null and ticks < limit:
		clock.at += DT
		_tick(player)
		ticks += 1
	var ended: bool = player.results != null
	var rec := _rec
	var got := _got_rec
	var summary: Dictionary = player.summary()
	player.free()
	if not ended or not got:
		_fail(what, "the run did not end in %d ticks (a record: %s)" % [ticks, got])
		return

	var run_dump := _run_log(before, ticks + 1)
	if run_dump.has("error"):
		_fail(what + ": record = tools/run on the log", run_dump.error)
		return
	var why := _compare(rec, summary, run_dump.dump)
	if why.is_empty():
		_ok(what + ": record = tools/run on the log")
	else:
		_fail(what + ": record = tools/run on the log", "; ".join(why.slice(0, 6)) + (" (+%d more)" % (why.size() - 6) if why.size() > 6 else ""))
	_made_logs.append(run_dump.file)


# ---------- 3. the old tests ----------

func _check_old_tests(root: String) -> void:
	var out := []
	var code := OS.execute("make", ["-C", root, "-s", "old-tests"], out, true)
	if code == 0:
		_ok("3. make old-tests")
	else:
		var text := "\n".join(out).strip_edges()
		_fail("3. make old-tests", "exit %d: %s" % [code, text.substr(maxi(0, text.length() - 300))])


# ---------- the Player under test ----------

## THE RUNAWAY GUARD. The old player's autoplay never leaves one _process call when a hit note lies
## inside a roll's span (MIGRATION.md bug 2): _hit gives the hit to the roll and returns, the cursor
## never moves, and each pass adds to run.flying and run.stats.drum until the OOM killer comes
## (47 GB, twice). No tick limit can stop it: it is one call. So the old path (no _physics_process)
## with autoplay and such a chart is not run: it is a FAIL, with this text. The switched player
## (core autoplay moves on) is always run. Needs player.setup() done; looks at every branch.
func _would_hang(p: Player) -> String:
	if not p.autoplay or _has_physics(p) or p.course.is_empty():
		return ""
	for n in p.course.all:
		if n.get("end") == null:
			continue
		for h in p.course.all:
			if h.kind in Tja.HIT_KINDS and h.get("end") == null and h.t >= n.t and h.t <= n.end:
				return "not run: the old autoplay never returns on a hit note inside a roll (measure %d, MIGRATION bug 2; it grew one process to 47 GB). The old path is still in use" % h.m
	return ""


func _new_player(clock: StepClock) -> Player:
	_rec = {}
	_got_rec = false
	var p := Player.new()
	p.clock = clock
	p.finished.connect(func(rec, _info):
		_rec = rec
		_got_rec = true)
	add_child(p)  # _ready, and a viewport for _input
	p.set_process(false)  # the test calls the tick itself, once per tick
	p.set_physics_process(false)
	return p


## one tick (250 UPS, 4 ms): the physics tick of the switched player, else the old _process
func _tick(p: Player) -> void:
	if _has_physics(p):
		p._physics_process(DT)
	else:
		p._process(DT)


func _has_physics(p: Player) -> bool:
	for m in p.get_script().get_script_method_list():
		if m.name == "_physics_process":
			return true
	return false


## ONE place where a replay's hit enters the Player (see the header)
func _press(p: Player, color: String, hand: String, t: float) -> void:
	p._hit(color, hand, t)


func _esc(p: Player) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_ESCAPE
	ev.pressed = true
	p._input(ev)


# ---------- the replay logs ----------

func _logs() -> Dictionary:  ## path -> modified time of every logs/replay-*.txt now
	var out := {}
	for d in _log_dirs:
		if not DirAccess.dir_exists_absolute(d):
			continue
		for f in DirAccess.get_files_at(d):
			if f.begins_with("replay-") and f.ends_with(".txt"):
				out[d.path_join(f)] = FileAccess.get_modified_time(d.path_join(f))
	return out


## the newest log that is new since `before`: its path, or ""
func _new_log(before: Dictionary) -> String:
	var best := ""
	var best_t := -1
	for f in _logs():
		if before.has(f):
			continue
		var t := FileAccess.get_modified_time(f)
		if t > best_t or (t == best_t and f > best):
			best = f
			best_t = t
	return best


## tools/run over the newest new log: {dump, file} or {error}
func _run_log(before: Dictionary, ticks: int) -> Dictionary:
	var log := _new_log(before)
	if log == "":
		return {"error": "no replay log written (looked for new replay-*.txt in logs/ and user://logs/)"}
	var root := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var out := []
	var code := OS.execute(root.path_join("tools/run"), ["--data", root.path_join("data"), "--replay", log,
		"--ticks", str(ticks), "--dump-at", str(ticks), "--dump-fields", "view.result"], out, true)
	if code != 0:
		return {"error": "tools/run on %s exit %d: %s" % [log, code, "\n".join(out).strip_edges().substr(0, 200)]}
	var dump := _read_dump("\n".join(out))
	if not dump.has("tick"):
		return {"error": "tools/run on %s printed no dump" % log}
	return {"dump": dump, "file": log}


func _check_log(what: String, before: Dictionary, ticks: int, expected: Dictionary, want_result: bool) -> void:
	var r := _run_log(before, ticks)
	if r.has("error"):
		_fail(what, r.error)
		return
	var why := PackedStringArray()
	if want_result and not r.dump.has("view.result.good"):
		why.append("the log's run has no result")
	for k in expected:
		if not k.begins_with("view.result."):
			continue
		if not r.dump.has(k):
			why.append("%s missing, want %s" % [k, expected[k]])
		elif not _same(r.dump[k], expected[k]):
			why.append("%s got %s, want %s" % [k, r.dump[k], expected[k]])
	if why.is_empty():
		_ok(what)
		_made_logs.append(r.file)
	else:
		_fail(what, "; ".join(why.slice(0, 6)) + (" (+%d more)" % (why.size() - 6) if why.size() > 6 else "") + " [" + r.file + "]")


# ---------- dumps and records ----------

func _read_replay(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var chart := "chart.tja"
	var cmds: Array = []
	var last := 0
	for raw in FileAccess.get_file_as_string(path).split("\n"):
		var line := raw.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		var w := line.split(" ", false)
		if w[0] == "chart":
			chart = w[1]
		elif w[0] == "build" or w[0] == "seed":
			continue
		elif w[0].is_valid_int():
			last = int(w[0])
			cmds.append({"tick": last, "type": w[1], "args": Array(w.slice(2))})
		else:
			return {}
	return {"chart": chart, "last": last, "cmds": cmds}


## "name value" lines (the first is "tick N") -> name: value text
func _read_dump(text: String) -> Dictionary:
	var out := {}
	for line in text.split("\n"):
		var i := line.find(" ")
		if i > 0:
			out[line.substr(0, i)] = line.substr(i + 1).strip_edges()
	return out


## equal as text, or as numbers (tools/pin_diff B7)
func _same(a: String, b: String) -> bool:
	if a == b:
		return true
	if not (a.is_valid_float() and b.is_valid_float()):
		return false
	# Godot's float() is not correctly rounded for some 17-digit texts (MIGRATION.md difference 5):
	# tools/pin_diff reads both in C and compares the doubles exactly (B7).
	var dir := OS.get_user_data_dir()
	var fa := dir.path_join("same_a.dump")
	var fb := dir.path_join("same_b.dump")
	var f := FileAccess.open(fa, FileAccess.WRITE)
	f.store_string("v %s\n" % a)
	f.close()
	f = FileAccess.open(fb, FileAccess.WRITE)
	f.store_string("v %s\n" % b)
	f.close()
	var root := ProjectSettings.globalize_path("res://").trim_suffix("/")
	return OS.execute(root.path_join("tools/pin_diff"), [fa, fb], [], true) == 0


func _f(d: Dictionary, k: String) -> float:
	return float(d.get(k, "nan"))


## The record main.gd saves (and summary()) against a dump's view.result: the list of differences.
## The record holds no rows, and mean/sd only to 0.1 ms: those two are compared rounded the way
## Player._finish rounds them.
func _compare(rec: Dictionary, summary: Dictionary, d: Dictionary) -> PackedStringArray:
	var bad := PackedStringArray()
	var p := "view.result."
	var ints := {"good": "good", "ok": "ok", "bad": "bad", "total": "total", "points": "score", "max_combo": "max_combo",
		"drum": "drum", "slips": "slips", "checked": "checked", "hits": "hits", "m_total": "m_total"}
	for k in ints:
		if not rec.has(ints[k]):
			bad.append("record has no %s" % ints[k])
		elif str(int(rec[ints[k]])) != d.get(p + k, "?"):
			bad.append("%s got %s, want %s" % [k, rec[ints[k]], d.get(p + k, "?")])
	for k in ["cleared", "forfeit", "partial"]:
		var want := int(d.get(p + k, "-1"))
		if int(bool(rec.get(k, false))) != want:
			bad.append("%s got %s, want %s" % [k, rec.get(k), want])
	if not is_equal_approx(float(rec.get("gauge", -1.0)), _f(d, p + "gauge_shown")):
		bad.append("gauge got %s, want %s" % [rec.get("gauge"), d.get(p + "gauge_shown")])
	if not is_equal_approx(float(rec.get("clear", -1.0)), _f(d, p + "clear_pct")):
		bad.append("clear got %s, want %s" % [rec.get("clear"), d.get(p + "clear_pct")])
	for k in [["mean_ms", "mean_s"], ["sd_ms", "sd_s"]]:
		var want := snappedf(_f(d, p + k[1]) * 1000.0, 0.1)
		if not is_equal_approx(float(rec.get(k[0], -1.0)), want):
			bad.append("%s got %s, want %s" % [k[0], rec.get(k[0]), want])
	if summary.get("score", -1) != int(d.get(p + "points", "-1")):
		bad.append("summary().score got %s, want %s" % [summary.get("score"), d.get(p + "points")])
	if not is_equal_approx(float(summary.get("gauge", -1.0)), _f(d, p + "gauge_shown")):
		bad.append("summary().gauge got %s, want %s" % [summary.get("gauge"), d.get(p + "gauge_shown")])
	var hist: Array = rec.get("hist", [])
	var hn := 0
	while d.has("%shist[%d]" % [p, hn]):
		hn += 1
	if hist.size() != hn:
		bad.append("hist has %d bins, want %d" % [hist.size(), hn])
	else:
		for i in hn:
			if str(int(hist[i])) != d["%shist[%d]" % [p, i]]:
				bad.append("hist[%d] got %s, want %s" % [i, hist[i], d["%shist[%d]" % [p, i]]])
				break
	var bm: Dictionary = rec.get("bm", {})
	var m_total := int(d.get(p + "m_total", "0"))
	var cols := ["m_good", "m_ok", "m_bad", "m_slip"]
	var shown := false
	for c in 4:
		for m in range(1, mini(m_total, MEASURE_CAP - 1) + 1):
			var got := int(bm[str(m)][c]) if bm.has(str(m)) else 0
			if str(got) != d.get("%s%s[%d]" % [p, cols[c], m], "0"):
				if not shown:
					bad.append("%s[%d] got %d, want %s" % [cols[c], m, got, d.get("%s%s[%d]" % [p, cols[c], m], "0")])
					shown = true
	var route := str(rec.get("route", "")).split(" ", false)
	if str(route.size()) != d.get(p + "group_count", "0"):
		bad.append("route has %d groups, want %s" % [route.size(), d.get(p + "group_count")])
	else:
		for g in route.size():
			if str(BRANCH.get(route[g], 0)) != d.get("%sroute[%d]" % [p, g], "?"):
				bad.append("route[%d] got %s, want %s" % [g, route[g], d.get("%sroute[%d]" % [p, g])])
				break
	return bad
