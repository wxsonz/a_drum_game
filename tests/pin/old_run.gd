extends Node
## tests/pin/old_run.gd: what the OLD play rules (scripts/player.gd) give for a replay, as a dump
## in the core's format (tools/CONTRACT.md B2-B4; game/FIELDS.md, view.has_result and view.result.*).
##   XDG_DATA_HOME=<empty dir> godot --headless --path . res://tests/pin/old_run.tscn -- <replay.txt>
## (a scene, not --script: the autoloads (Settings) don't exist for a --script run. Godot prints its banner first, and _finish prints the run's log row; the dump starts at the
## line "tick N". Give it an empty XDG_DATA_HOME: a run that ends writes history and the note log
## under user://, and settings are read from there; tests/pin/make_run_pins.sh does this.)
##
## The replay is the core's (B2): "build", "seed", "chart PATH" (relative to the replay's folder),
## then "<tick> CMD_START <course> <from> <to> <speed> <offset_ms> <extra_lead_s> <alternate>
## <autoplay>", "<tick> CMD_STOP", "<tick> CMD_TIME <audio_s>", "<tick> CMD_HIT <don|ka> <L|R|-> <audio_s>".
## One Player._process step per tick (250 UPS, 4 ms); the commands of a tick go in before it.
##
## Where this stands in for the engine (the same list goes in the REPORT of pin-run-01):
##  - the song clock: StepClock replaces SongClock; now() is the last CMD_TIME's audio_s (CMD_START
##    sets it to start_audio_s), never wall time, and no audio is played.
##  - key reading: Player._input turns a key press into _hit(colour, hand, t) with
##    t = heard + chart.offset - offset_ms / 1000 * speed. Here _hit is called with the same formula,
##    heard = the CMD_HIT's audio_s. (_input itself needs a viewport, the drum players and a keymap.)
##  - run.alt: Player.start takes it from Settings.layout(); the replay's `alternate` replaces it.
##  - Player.autoplay: set from the replay's `autoplay` (the old code reads --autoplay in _ready).
##  - mean_s and sd_s: _finish computes them inline and only keeps them rounded to 0.1 ms in its
##    record, so the same two formulas are repeated here over run.errs.
##  - rows: NoteLog.rows_from rounds (ms, 0.1 ms), so the rows are built here from run.hits, unrounded.
##  - Wall time (Time.get_ticks_msec / usec, unix time) in player.gd: only the pads, flying notes and
##    flashes (drawing), the report events (off: no-report), the record's "t" and the autoplay mash
##    of balloons (b.auto_at, 70 ms of wall time, CONVERT-6 bug 1: the pins have none).

const OldPlayer := preload("res://scripts/player.gd")
const OldTja := preload("res://scripts/tja.gd")
const OldClock := preload("res://scripts/song_clock.gd")
const OldHistory := preload("res://scripts/history.gd")

const KIND := {"d": 0, "k": 1, "D": 2, "K": 3}
const COLOR := {"d": 1, "k": 2}
const HAND := {"L": 1, "R": 2}
const GRADE := {"good": 1, "ok": 2, "bad": 3}
const BRANCH := {"N": 1, "E": 2, "M": 3}
const MEASURE_CAP := 1024  # FIELDS.md: arrays by measure m hold 1..1023

var _rec := {}  ## the record _finish emits


## the song clock of a replay: it says what the last command said
class StepClock extends OldClock:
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
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("usage: old_run.gd -- <replay.txt>")
		get_tree().quit(2)
		return
	var replay := _read_replay(args[0])
	if replay.is_empty():
		get_tree().quit(2)
		return
	var chart_path: String = args[0].get_base_dir().path_join(replay.chart)
	if not FileAccess.file_exists(chart_path):
		printerr("old_run.gd: no such chart: ", chart_path)
		get_tree().quit(2)
		return
	Settings.args["no-report"] = true  # no debug report files
	OldHistory.file = "user://pin_history.jsonl"
	var chart: Dictionary = OldTja.parse(OldTja.read_file(chart_path))

	var player = OldPlayer.new()
	var clock := StepClock.new()
	player.clock = clock
	player.finished.connect(func(rec, _info): _rec = rec)
	var offset_ms := 0
	var speed := 1.0
	var started_at := -1
	var last: int = replay.last
	var cmds: Array = replay.cmds
	var next := 0
	for tick in last + 1:
		var stopped := false
		while next < cmds.size() and cmds[next].tick == tick:
			var c: Dictionary = cmds[next]
			next += 1
			var a: Array = c.args
			match c.type:
				"CMD_START":
					if player.run != null:
						continue  # a second start is ignored (run B6)
					player.setup({}, chart, a[0], null)
					player.autoplay = int(a[7]) != 0
					speed = float(a[3])
					offset_ms = int(a[4])
					player.start({"from": int(a[1]), "to": int(a[2]), "speed": speed, "lead": 2.0 + float(a[5])})
					player.run.alt = int(a[6]) != 0
					started_at = tick
				"CMD_TIME":
					if player.run != null and tick != started_at:
						clock.at = float(a[0])
				"CMD_HIT":
					if player.run != null and player.results == null and not stopped:
						var t: float = float(a[2]) + chart.offset - float(offset_ms) / 1000.0 * speed
						player._hit("d" if a[0] == "don" else "k", "" if a[1] == "-" else a[1], t)
				"CMD_STOP":
					if player.run != null and player.results == null:
						player._finish(true)
					stopped = true
		player._process(0.004)

	var out := PackedStringArray(["tick %d" % (last + 1)])
	if player.results == null:
		out.append("view.has_result 0")
	else:
		out.append("view.has_result 1")
		_result(player, out)
	print("\n".join(out))
	player.song_player.free()  # nothing parents them: free them, or Godot warns of leaks at exit
	player.free()
	get_tree().quit(0)


## lines: tick CMD args... ; returns {chart, last, cmds}
func _read_replay(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		printerr("old_run.gd: no such file: ", path)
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
			var tick := int(w[0])
			if tick < last:
				printerr("old_run.gd: ticks go backwards: ", line)
				return {}
			last = tick
			cmds.append({"tick": tick, "type": w[1], "args": Array(w.slice(2))})
		else:
			printerr("old_run.gd: bad replay line: ", line)
			return {}
	return {"chart": chart, "last": last, "cmds": cmds}


func _d(x: float) -> String:
	if is_inf(x):
		return "inf" if x > 0.0 else "-inf"
	# var_to_str is the shortest text that reads back the same double, except for a double that
	# is exactly a float32: that it writes in float32's short form (-2^-51 -> -4.440892e-16, a
	# different double). Those print as their exact decimal expansion instead.
	if x != 0.0 and x == PackedFloat32Array([x])[0]:
		return String.num(x, 40)
	return var_to_str(x)


## the arrays print in FIELDS.md order, a row at a time (B3, B4)
func _result(p, out: PackedStringArray) -> void:
	var r = p.run
	var s = r.stats
	var rec: Dictionary = _rec
	var sum: Dictionary = p.summary()
	# the same two formulas as in Player._finish, unrounded
	var mean := 0.0
	var sd := 0.0
	if r.errs.size():
		for e in r.errs:
			mean += e
		mean /= r.errs.size()
		for e in r.errs:
			sd += (e - mean) ** 2
		sd = sqrt(sd / r.errs.size())

	out.append("view.result.good %d" % s.good)
	out.append("view.result.ok %d" % s.ok)
	out.append("view.result.bad %d" % s.bad)
	out.append("view.result.total %d" % r.total)
	out.append("view.result.points %d" % sum.score)
	out.append("view.result.gauge_shown %s" % _d(sum.gauge))
	out.append("view.result.max_combo %d" % s.max_combo)
	out.append("view.result.drum %d" % s.drum)
	out.append("view.result.slips %d" % s.slips)
	out.append("view.result.checked %d" % s.checked)
	out.append("view.result.hits %d" % r.errs.size())
	out.append("view.result.mean_s %s" % _d(mean))
	out.append("view.result.sd_s %s" % _d(sd))
	var hist: Array = rec.hist
	for i in hist.size():
		out.append("view.result.hist[%d] %d" % [i, hist[i]])
	out.append("view.result.cleared %d" % (1 if rec.cleared else 0))
	out.append("view.result.forfeit %d" % (1 if rec.forfeit else 0))
	out.append("view.result.clear_pct %s" % _d(float(rec.clear)))
	out.append("view.result.partial %d" % (1 if rec.partial else 0))
	var m_total: int = rec.m_total
	out.append("view.result.m_total %d" % m_total)
	var bm: Dictionary = rec.bm  # measure -> [good, ok, bad, slips]
	for name in ["m_good", "m_ok", "m_bad", "m_slip"]:
		var col := ["m_good", "m_ok", "m_bad", "m_slip"].find(name)
		for m in range(1, mini(m_total, MEASURE_CAP - 1) + 1):
			out.append("view.result.%s[%d] %d" % [name, m, int(bm[str(m)][col]) if bm.has(str(m)) else 0])
	var groups: int = p.course.branches.size()
	for g in groups:
		out.append("view.result.route[%d] %d" % [g, BRANCH[r.route[g]]])
	out.append("view.result.group_count %d" % groups)

	var rows: Array = []
	for n in r.hits:
		if n.judged != "":
			rows.append(n)
	var members := [
		["t_s", func(n): return _d(n.t)],
		["dt_s", func(n): return _d(n.dt) if n.get("key", "") != "" else "0.0"],
		["bpm", func(n): return _d(n.bpm)],
		["measure", func(n): return str(n.m)],
		["ghost", func(n): return str(n.get("ghost", 0))],
		["kind", func(n): return str(KIND[n.kind])],
		["free", func(n): return "1" if n.free else "0"],
		["pressed", func(n): return "1" if n.get("key", "") != "" else "0"],
		["color", func(n): return str(COLOR[n.key[0]]) if n.get("key", "") != "" else "0"],
		["hand", func(n): return str(HAND[n.key[1]]) if n.get("key", "").length() > 1 else "0"],
		["grade", func(n): return str(GRADE[n.judged])],
	]
	for mem in members:
		for i in rows.size():
			out.append("view.result.rows[%d].%s %s" % [i, mem[0], mem[1].call(rows[i])])
	out.append("view.result.row_count %d" % rows.size())
