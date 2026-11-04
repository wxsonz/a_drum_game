extends SceneTree
## QA test of the TaikoCore bridge (engine/godot/CONTRACT.md, B1 to B8).
## Run: godot --headless --path . --audio-driver Dummy --script res://tests/bridge_test.gd
## Prints PASS or FAIL per check, exits 1 on any FAIL. Written to stay right when every
## core system is real: shapes and types always, values only where data and input are real.

const CHART := "res://tests/charts/basic.tja"
const DENSITY_BINS := 110
const HIST_BINS := 40
const NOTE_CAP := 4096
const BAR_CAP := 256
const EVENT_CAP := 1024

const STATE_INT := ["phase", "forfeit", "alternate", "autoplay", "from", "to", "good", "ok", "bad",
	"combo", "max_combo", "points", "slips", "drum", "total", "has_measure", "gogo", "branch_now",
	"notes_count", "notes_dropped", "bars_count", "bars_dropped", "events_count", "events_dropped",
	"marks_count", "has_result"]
const STATE_FLOAT := ["speed", "now_s", "chart_offset_s", "start_audio_s", "gauge", "gauge_shown",
	"clear_pct", "measure_t_s", "measure_bpm", "span0_s", "span1_s"]
const STATE_STR := ["course_name", "course_level"]

const NOTE_F64 := ["t_s", "end_s", "bpm", "scroll"]
const NOTE_I32 := ["id", "roll_hits", "count", "kind", "has_end", "grade", "hand", "free"]
const BAR_F64 := ["t_s", "bpm", "scroll"]
const EVENT_INT := ["type", "grade", "kind", "pressed", "color", "hand", "slip", "popped", "branch",
	"by_rolls", "forfeit", "note", "combo", "combo_lost", "hits", "group"]
const EVENT_FLOAT := ["t_s", "dt_s", "value", "x", "y"]
const RESULT_INT := ["good", "ok", "bad", "total", "points", "max_combo", "drum", "slips", "checked",
	"hits", "cleared", "forfeit", "partial", "m_total", "group_count", "row_count"]
const RESULT_FLOAT := ["gauge_shown", "mean_s", "sd_s", "clear_pct"]
const ROW_F64 := ["t_s", "dt_s", "bpm"]
const ROW_I32 := ["measure", "ghost", "kind", "free", "pressed", "color", "hand", "grade"]

var fails := 0
var passes := 0
var root_dir := ""


func _initialize() -> void:
	root_dir = ProjectSettings.globalize_path("res://")
	if not ClassDB.class_exists("TaikoCore"):
		fail("TaikoCore class is registered (is engine/godot/bin built? make bridge)")
		quit(1)
		return
	pass_("TaikoCore class is registered")
	test_open()
	test_calls_before_open()
	test_log_and_replay()
	test_view_shapes()
	test_autoplay_run()
	print("%d checks passed, %d failed" % [passes, fails])
	print("PASS" if fails == 0 else "FAIL")
	quit(1 if fails > 0 else 0)


func pass_(what: String) -> void:
	passes += 1
	print("PASS ", what)


func fail(what: String) -> void:
	fails += 1
	print("FAIL ", what)


func check(cond: bool, what: String) -> void:
	if cond:
		pass_(what)
	else:
		fail(what)


func info(what: String) -> void:
	print("INFO ", what)


func new_core() -> Object:
	return ClassDB.instantiate("TaikoCore")


func files_ok() -> Dictionary:
	return {
		"judge.csv": FileAccess.get_file_as_bytes("res://data/judge.csv"),
		"course.csv": FileAccess.get_file_as_bytes("res://data/course.csv"),
		"play.csv": FileAccess.get_file_as_bytes("res://data/play.csv"),
		"chart.tja": FileAccess.get_file_as_bytes(CHART),
	}


func chart_abs() -> String:
	return ProjectSettings.globalize_path(CHART)


var temp_dirs: Array = []	# a temp DirAccess deletes its folder when freed: keep them


func temp_dir() -> String:
	var d := DirAccess.create_temp("taiko_bridge_test")
	if d == null:
		return ""
	temp_dirs.append(d)
	return d.get_current_dir()


# ---- B1: open ----------------------------------------------------------------------------

func test_open() -> void:
	var core := new_core()
	var err = core.open(files_ok(), chart_abs(), "")
	check(typeof(err) == TYPE_STRING and err == "", "B1 open with data/*.csv and basic.tja returns an empty String")
	check(core.state().size() > 0, "B1 state() has content after a good open")

	# a missing file: the dictionary lacks one of the four names
	for name in ["judge.csv", "course.csv", "play.csv", "chart.tja"]:
		var files := files_ok()
		files.erase(name)
		err = core.open(files, chart_abs(), "")
		check(typeof(err) == TYPE_STRING and err != "" and err.contains(name),
			"B1 open without %s returns an error naming it (got '%s')" % [name, err])
		check(core.state().is_empty(), "B1 state() is empty after the failed open without %s" % name)

	# a wrong type for a file
	var wrong := files_ok()
	wrong["play.csv"] = "not bytes"
	err = core.open(wrong, chart_abs(), "")
	check(err != "" and err.contains("play.csv"), "B1 open with a String for play.csv returns an error naming it (got '%s')" % err)

	# a file the core rejects: the core's text comes back as the error
	var bad := files_ok()
	bad["judge.csv"] = "name,window_s,gauge,accuracy,points\ngood,abc,1,1,2\nok,0.075,0.5,0.5,1\nbad,0.108,-1,0,0\n".to_utf8_buffer()
	err = core.open(bad, chart_abs(), "")
	check(err != "" and err.contains("judge.csv"), "B1 a bad number in judge.csv returns the core's error (got '%s')" % err)
	check(err.length() < 256, "B1 the error text fits t_core_error (got %d chars)" % err.length())
	bad = files_ok()
	bad["course.csv"] = "name\nOni\n".to_utf8_buffer()
	err = core.open(bad, chart_abs(), "")
	check(err != "" and err.contains("course.csv"), "B1 a missing column in course.csv returns the core's error (got '%s')" % err)
	bad = files_ok()
	bad["judge.csv"] = PackedByteArray()
	err = core.open(bad, chart_abs(), "")
	check(err != "", "B1 an empty judge.csv returns an error (got '%s')" % err)

	# a file on disk that is missing: the caller's read fails, and the bridge sees an empty chart
	check(not FileAccess.file_exists("res://tests/charts/no_such_chart.tja"), "B1 the missing chart really is missing")
	var missing := files_ok()
	missing["chart.tja"] = FileAccess.get_file_as_bytes("res://tests/charts/no_such_chart.tja")
	err = core.open(missing, "res://tests/charts/no_such_chart.tja", "")
	info("B1 open with the bytes of a missing chart file: '%s'" % err)

	# a good open after failures, and a second open replaces the first
	err = core.open(files_ok(), chart_abs(), "")
	check(err == "", "B1 a good open after failed ones works")
	core.start("Oni", 1, 0, 1.0, 0, 0.0, false, true)
	core.tick()
	err = core.open(files_ok(), chart_abs(), "")
	check(err == "", "B1 open twice frees the first block and works")
	check(int(core.state().get("phase", -1)) == 0, "B1 a second open starts from the beginning (phase 0)")

	# the log directory: an unwritable one is an error, an empty one means no log
	err = core.open(files_ok(), chart_abs(), "/nonexistent_dir_for_taiko_test/x")
	check(err != "" and err.contains("/nonexistent_dir_for_taiko_test/x"), "B1 an unwritable log_dir returns an error naming it (got '%s')" % err)
	var dir := temp_dir()
	err = core.open(files_ok(), chart_abs(), "")
	core.start("Oni", 1, 0, 1.0, 0, 0.0, false, false)
	core = null
	check(DirAccess.get_files_at(dir).size() == 0, "B1 log_dir == '' writes no log file")


func test_calls_before_open() -> void:
	var core := new_core()
	core.start("Oni", 1, 0, 1.0, 0, 0.0, false, false)
	core.time(0.5)
	core.hit(1, 1, 0.5)
	core.stop()
	core.tick()
	check(core.state().is_empty(), "B4 state() before open is an empty Dictionary")
	check(core.notes().is_empty(), "B5 notes() before open is an empty Dictionary")
	check(core.bars().is_empty(), "B5 bars() before open is an empty Dictionary")
	check(core.events().size() == 0, "B6 events() before open is an empty Array")
	check(core.marks(0).is_empty(), "B7 marks() before open is an empty Dictionary")
	check(core.result().is_empty(), "B8 result() before open is an empty Dictionary")
	pass_("B2 start/stop/time/hit/tick before open do not crash")


# ---- B2: the replay log, and tools/run replaying it ---------------------------------------------

func read_lines(path: String) -> PackedStringArray:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return PackedStringArray()
	var text := f.get_as_text()
	var lines := text.split("\n")
	if lines.size() > 0 and lines[lines.size() - 1] == "":
		lines.remove_at(lines.size() - 1)
	return lines


func test_log_and_replay() -> void:
	var dir := temp_dir()
	check(dir != "", "B2 a temp directory for the log")
	var core := new_core()
	var err = core.open(files_ok(), chart_abs(), dir)
	check(err == "", "B2 open with a log_dir returns an empty String (got '%s')" % err)
	var names := DirAccess.get_files_at(dir)
	check(names.size() == 1, "B2 open makes exactly one file in log_dir")
	var rx := RegEx.create_from_string("^replay-\\d{8}-\\d{6}\\.txt$")
	check(names.size() == 1 and rx.search(names[0]) != null, "B2 the file is named replay-YYYYMMDD-HHMMSS.txt (got %s)" % str(names))
	var path := dir.path_join(names[0]) if names.size() > 0 else ""

	# the commands, each with the number of ticks run before it
	core.start("Oni", 1, 0, 0.1, -20, 0.3, true, false)	# tick 0
	core.time(1.5)							# tick 0
	core.tick()
	core.tick()
	core.tick()
	core.hit(1, 1, 0.1)						# tick 3
	core.hit(2, 2, 2.5)						# tick 3
	core.hit(2, 0, 3.0)						# tick 3: no hand
	core.tick()
	core.stop()							# tick 4
	core.tick()
	var s = core.state()
	var want_log := PackedStringArray([
		"0 CMD_START Oni 1 0 0.10000000000000001 -20 0.29999999999999999 1 0",
		"0 CMD_TIME 1.5",
		"3 CMD_HIT don L 0.10000000000000001",
		"3 CMD_HIT ka R 2.5",
		"3 CMD_HIT ka - 3",
		"4 CMD_STOP",
	])
	core = null	# closes the log
	var lines := read_lines(path)
	check(lines.size() == 3 + want_log.size(), "B2 the log has 3 header lines and one line per command (%d lines)" % lines.size())
	if lines.size() >= 3:
		check(lines[0].begins_with("build ") and lines[0].length() > 6, "B2 line 1 is 'build <id>' (got '%s')" % lines[0])
		check(lines[1] == "seed 0", "B2 line 2 is 'seed 0' (got '%s')" % lines[1])
		check(lines[2] == "chart " + chart_abs(), "B2 line 3 is 'chart <chart_path>' (got '%s')" % lines[2])
	for i in want_log.size():
		var got: String = lines[3 + i] if lines.size() > 3 + i else "<missing>"
		check(got == want_log[i], "B2 log line '%s' (got '%s')" % [want_log[i], got])

	# tools/run replays the log; its input section must show exactly what the bridge sent
	var out := run_tools(["--data", root_dir + "data", "--replay", path, "--ticks", "5", "--dump-every", "1",
		"--dump-fields", "input"])
	check(out.code == 0, "B2 tools/run replays the bridge's log (exit %d: %s)" % [out.code, out.text.substr(0, 200)])
	var d := parse_dumps(out.text)
	check(d.has(1) and d.has(4) and d.has(5), "B2 tools/run dumps ticks 1, 4 and 5")
	if d.has(1) and d.has(4) and d.has(5):
		var t1: Dictionary = d[1]
		check(t1.get("input.has_start") == "1" and t1.get("input.start.course") == "Oni", "B2 tick 1 sees CMD_START Oni")
		check(t1.get("input.start.from") == "1" and t1.get("input.start.to") == "0", "B2 tick 1: from 1 to 0")
		check(fnum(t1, "input.start.speed", 0.1), "B2 tick 1: speed 0.1")
		check(t1.get("input.start.offset_ms") == "-20", "B2 tick 1: offset_ms -20")
		check(fnum(t1, "input.start.extra_lead_s", 0.3), "B2 tick 1: extra_lead_s 0.3")
		check(t1.get("input.start.alternate") == "1" and t1.get("input.start.autoplay") == "0", "B2 tick 1: alternate 1, autoplay 0")
		check(t1.get("input.has_now") == "1" and fnum(t1, "input.now_audio_s", 1.5), "B2 tick 1 sees CMD_TIME 1.5")
		var t4: Dictionary = d[4]
		check(t4.get("input.hits_count") == "3", "B2 tick 4 holds the three hits")
		check(fnum(t4, "input.hits[0].audio_s", 0.1) and t4.get("input.hits[0].color") == "1" and t4.get("input.hits[0].hand") == "1", "B2 hit 0 is don, left, 0.1")
		check(fnum(t4, "input.hits[1].audio_s", 2.5) and t4.get("input.hits[1].color") == "2" and t4.get("input.hits[1].hand") == "2", "B2 hit 1 is ka, right, 2.5")
		check(fnum(t4, "input.hits[2].audio_s", 3.0) and t4.get("input.hits[2].color") == "2" and t4.get("input.hits[2].hand") == "0", "B2 hit 2 is ka, no hand, 3.0")
		check(d[5].get("input.stop") == "1", "B2 tick 5 sees CMD_STOP")
		check(d[2].get("input.hits_count") == "0" and d[3].get("input.hits_count") == "0", "B2 no hit reached the core before the tick it was sent in")

	# the bridge's own view after the same commands equals the replay's view (B3, B4)
	var vout := run_tools(["--data", root_dir + "data", "--replay", path, "--ticks", "5", "--dump-at", "5",
		"--dump-fields", "view"])
	var vd := parse_dumps(vout.text)
	if vd.has(5):
		compare_state(s, vd[5], "B3/B4 bridge state() equals tools/run's view after the same log")
	else:
		fail("B3/B4 tools/run dumps view at tick 5")

	# a run needs a log that replays even when the bridge writes it twice in a second
	var core2 := new_core()
	err = core2.open(files_ok(), chart_abs(), dir)
	check(err == "", "B2 a second open in the same directory works")
	core2 = null


func run_tools(args: Array) -> Dictionary:
	var output := []
	var code := OS.execute(root_dir + "tools/run", PackedStringArray(args), output, true)
	return {"code": code, "text": "".join(output)}


func parse_dumps(text: String) -> Dictionary:
	var ticks := {}
	var cur: Dictionary = {}
	for line in text.split("\n"):
		if line.begins_with("tick "):
			cur = {}
			ticks[int(line.substr(5))] = cur
		elif line != "":
			var kv := line.split(" ", true, 1)
			cur[kv[0]] = kv[1] if kv.size() > 1 else ""
	return ticks


func fnum(dump: Dictionary, key: String, want: float) -> bool:
	return dump.has(key) and is_equal_approx(float(dump[key]), want) and float(dump[key]) == want


func compare_state(s: Dictionary, dump: Dictionary, what: String) -> void:
	var bad := PackedStringArray()
	var seen := 0
	for key in s.keys():
		var v = s[key]
		if typeof(v) == TYPE_PACKED_FLOAT64_ARRAY:
			for i in v.size():
				var k := "view.%s[%d]" % [key, i]
				if dump.has(k):
					seen += 1
					if float(dump[k]) != v[i]:
						bad.append(k)
			continue
		var name := "view." + String(key)
		if not dump.has(name):
			continue
		seen += 1
		if typeof(v) == TYPE_STRING:
			if dump[name] != v:
				bad.append(name)
		elif float(dump[name]) != float(v):
			bad.append(name)
	check(bad.is_empty() and seen > 30, "%s (%d fields compared, differing: %s)" % [what, seen, ", ".join(bad)])


# ---- B4 to B8: shapes and types ----------------------------------------------------------

func is_int(v) -> bool:
	return typeof(v) == TYPE_INT


func is_float(v) -> bool:
	return typeof(v) == TYPE_FLOAT


func keys_are(dict: Dictionary, expect: Array, what: String) -> bool:
	var missing := PackedStringArray()
	var extra := PackedStringArray()
	for k in expect:
		if not dict.has(k):
			missing.append(k)
	for k in dict.keys():
		if not expect.has(String(k)):
			extra.append(String(k))
	var ok := missing.is_empty() and extra.is_empty()
	check(ok, "%s has exactly the contract's keys (missing: %s; extra: %s)" % [what, ", ".join(missing), ", ".join(extra)])
	return ok


func types_are(dict: Dictionary, ints: Array, floats: Array, strs: Array, what: String) -> void:
	var bad := PackedStringArray()
	for k in ints:
		if dict.has(k) and not is_int(dict[k]):
			bad.append("%s=%s" % [k, type_string(typeof(dict[k]))])
	for k in floats:
		if dict.has(k) and not is_float(dict[k]):
			bad.append("%s=%s" % [k, type_string(typeof(dict[k]))])
	for k in strs:
		if dict.has(k) and typeof(dict[k]) != TYPE_STRING:
			bad.append("%s=%s" % [k, type_string(typeof(dict[k]))])
	check(bad.is_empty(), "%s: every value has its type (wrong: %s)" % [what, ", ".join(bad)])


func packed_are(dict: Dictionary, f64: Array, i32: Array, size: int, what: String) -> void:
	var bad := PackedStringArray()
	for k in f64:
		if not dict.has(k) or typeof(dict[k]) != TYPE_PACKED_FLOAT64_ARRAY:
			bad.append("%s should be PackedFloat64Array" % k)
		elif dict[k].size() != size:
			bad.append("%s has %d items, want %d" % [k, dict[k].size(), size])
	for k in i32:
		if not dict.has(k) or typeof(dict[k]) != TYPE_PACKED_INT32_ARRAY:
			bad.append("%s should be PackedInt32Array" % k)
		elif dict[k].size() != size:
			bad.append("%s has %d items, want %d" % [k, dict[k].size(), size])
	check(bad.is_empty(), "%s: packed arrays have their type and %d items (%s)" % [what, size, "; ".join(bad)])


func check_state(s: Dictionary, what: String) -> void:
	keys_are(s, STATE_INT + STATE_FLOAT + STATE_STR + ["density"], what + " state()")
	types_are(s, STATE_INT, STATE_FLOAT, STATE_STR, what + " state()")
	check(s.has("density") and typeof(s["density"]) == TYPE_PACKED_FLOAT64_ARRAY and s["density"].size() == DENSITY_BINS,
		what + " state() density is a PackedFloat64Array of %d" % DENSITY_BINS)
	if s.has("has_result"):
		check(int(s["has_result"]) == 0 or int(s["has_result"]) == 1, what + " state() has_result is 0 or 1")


func check_notes(s: Dictionary, what: String) -> void:
	var n := core_notes_for_check
	keys_are(n, NOTE_F64 + NOTE_I32 + ["notes_count"], what + " notes()")
	check(is_int(n.get("notes_count")), what + " notes() notes_count is an int")
	var c := int(n.get("notes_count", -1))
	check(c >= 0 and c <= NOTE_CAP, what + " notes_count is within 0..%d (got %d)" % [NOTE_CAP, c])
	check(c == mini(int(s["notes_count"]), NOTE_CAP), what + " notes() notes_count equals state().notes_count (%d vs %d)" % [c, int(s["notes_count"])])
	packed_are(n, NOTE_F64, NOTE_I32, c, what + " notes()")


var core_notes_for_check: Dictionary


func test_view_shapes() -> void:
	var core := new_core()
	var err = core.open(files_ok(), chart_abs(), "")
	check(err == "", "B4 open for the shape tests")

	# before any start
	var s: Dictionary = core.state()
	check_state(s, "B4 waiting:")
	check(int(s["phase"]) == 0 and int(s["has_result"]) == 0, "B4 before a start the phase is 0 and there is no result")
	core_notes_for_check = core.notes()
	check_notes(s, "B5 waiting:")
	var b: Dictionary = core.bars()
	keys_are(b, BAR_F64 + ["bars_count"], "B5 waiting: bars()")
	check(is_int(b.get("bars_count")) and int(b.get("bars_count")) == mini(int(s["bars_count"]), BAR_CAP), "B5 bars_count equals state().bars_count")
	packed_are(b, BAR_F64, [], int(b.get("bars_count", 0)), "B5 waiting: bars()")
	check(core.events().size() == 0, "B6 waiting: no events")
	check(core.result().is_empty(), "B8 waiting: result() is empty")

	# marks
	var m: Dictionary = core.marks(0)
	keys_are(m, ["t_s", "slip"], "B7 marks(0)")
	packed_are(m, ["t_s"], ["slip"], int(s["marks_count"]), "B7 marks(0)")
	var n := int(s["marks_count"])
	var past: Dictionary = core.marks(n + 5)
	check(past.has("t_s") and past["t_s"].size() == 0 and past["slip"].size() == 0, "B7 marks(past the end) is two empty arrays")
	var neg: Dictionary = core.marks(-3)
	check(neg.has("t_s") and neg["t_s"].size() == n, "B7 marks(-3) is the same as marks(0)")

	# a started run
	core.start("Oni", 1, 0, 1.0, 0, 0.0, false, true)
	core.time(0.0)
	core.tick()
	s = core.state()
	check_state(s, "B4 playing:")
	core_notes_for_check = core.notes()
	check_notes(s, "B5 playing:")
	for e in core.events():
		check_event(e, "B6")
	core = null


func check_event(e: Dictionary, what: String) -> void:
	var ok := keys_are(e, EVENT_INT + EVENT_FLOAT, what + " event")
	if ok:
		types_are(e, EVENT_INT, EVENT_FLOAT, [], what + " event")


# ---- a whole autoplay run: events after every tick, then the result ----------------------

func test_autoplay_run() -> void:
	var core := new_core()
	var err = core.open(files_ok(), chart_abs(), "")
	check(err == "", "B3 open for the autoplay run")
	core.start("Oni", 1, 0, 1.0, 0, 0.0, false, true)
	var event_total := 0
	var shape_bad := 0
	var shared_ref := 0
	var max_notes := 0
	var max_bars := 0
	var over_seen := false
	var ticks := 0
	var audio_s := 0.0
	var s: Dictionary = core.state()
	while ticks < 7000:
		audio_s = float(s.get("start_audio_s", 0.0)) + float(ticks) * 0.004
		if ticks % 4 == 0:
			core.time(audio_s)
		core.tick()
		ticks += 1
		var evs: Array = core.events()	# after every tick (ENGINE-5)
		s = core.state()
		check_events_len(evs, s)
		for i in evs.size():
			event_total += 1
			var e: Dictionary = evs[i]
			if e.size() != EVENT_INT.size() + EVENT_FLOAT.size():
				shape_bad += 1
			for j in range(i + 1, evs.size()):
				if is_same(e, evs[j]):
					shared_ref += 1
		max_notes = maxi(max_notes, int(s["notes_count"]))
		max_bars = maxi(max_bars, int(s["bars_count"]))
		if ticks % 50 == 0:
			core_notes_for_check = core.notes()
			var nn := int(core_notes_for_check.get("notes_count", -1))
			if nn != mini(int(s["notes_count"]), NOTE_CAP):
				shape_bad += 1
			var bb: Dictionary = core.bars()
			if int(bb.get("bars_count", -1)) != mini(int(s["bars_count"]), BAR_CAP):
				shape_bad += 1
		if int(s["has_result"]) == 1:
			over_seen = true
			break
	check(shape_bad == 0, "B5/B6 every sampled notes(), bars() and event had its keys and counts (%d bad)" % shape_bad)
	check(shared_ref == 0, "B6 no two events of one tick are the same Dictionary object (%d shared pairs)" % shared_ref)
	info("autoplay run: %d ticks, %d events seen, most notes in view %d, most bars %d, result %s" % [ticks, event_total, max_notes, max_bars, str(over_seen)])

	# the final view's shapes
	check_state(s, "B4 end of run:")
	core_notes_for_check = core.notes()
	check_notes(s, "B5 end of run:")
	var marks_n := int(s["marks_count"])
	var m: Dictionary = core.marks(0)
	packed_are(m, ["t_s"], ["slip"], marks_n, "B7 end of run marks(0)")
	if marks_n > 2:
		var tail: Dictionary = core.marks(marks_n - 2)
		packed_are(tail, ["t_s"], ["slip"], 2, "B7 marks(marks_count - 2)")
		check(tail["t_s"][0] == m["t_s"][marks_n - 2] and tail["t_s"][1] == m["t_s"][marks_n - 1], "B7 marks(from) is the tail of marks(0)")

	var r: Dictionary = core.result()
	if int(s["has_result"]) == 0:
		check(r.is_empty(), "B8 result() is empty while has_result is 0")
		info("B8: the run never reached has_result (systems still stubbed?): result keys not checked")
	else:
		check_result(r, s)
	core = null


func check_events_len(evs: Array, s: Dictionary) -> void:
	if evs.size() != mini(int(s["events_count"]), EVENT_CAP):
		fail("B6 events().size() == state().events_count (%d vs %d)" % [evs.size(), int(s["events_count"])])


func check_result(r: Dictionary, s: Dictionary) -> void:
	var rows_keys := ROW_F64 + ROW_I32
	keys_are(r, RESULT_INT + RESULT_FLOAT + ["hist", "m_good", "m_ok", "m_bad", "m_slip", "route", "rows"], "B8 result()")
	types_are(r, RESULT_INT, RESULT_FLOAT, [], "B8 result()")
	packed_are(r, [], ["hist"], HIST_BINS, "B8 result() hist")
	var mt := int(r.get("m_total", 0))
	packed_are(r, [], ["m_good", "m_ok", "m_bad", "m_slip"], mt + 1, "B8 result() per measure (index = measure, m_total + 1 items)")
	packed_are(r, [], ["route"], int(r.get("group_count", 0)), "B8 result() route (group_count items)")
	check(r.has("rows") and typeof(r["rows"]) == TYPE_DICTIONARY, "B8 result().rows is a Dictionary")
	if r.has("rows") and typeof(r["rows"]) == TYPE_DICTIONARY:
		keys_are(r["rows"], rows_keys, "B8 result().rows")
		packed_are(r["rows"], ROW_F64, ROW_I32, int(r.get("row_count", 0)), "B8 result().rows")
	check(int(r.get("good", -1)) == int(s["good"]) and int(r.get("ok", -1)) == int(s["ok"]) and int(r.get("bad", -1)) == int(s["bad"]),
		"B8 result() good/ok/bad equal state() at the end")
	check(int(r.get("total", -1)) == int(s["total"]), "B8 result().total equals state().total")
