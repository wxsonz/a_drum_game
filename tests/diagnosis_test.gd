extends SceneTree
## Diagnosis: planted problems must be found, and noise must not be.
##   godot --headless --path . --audio-driver Dummy --script res://tests/diagnosis_test.gd

var _fails := 0
var _rng := RandomNumberGenerator.new()


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1


## rows from a chart string ("." = a rest of one step), all pressed GOOD with alternating hands.
## step_ms between steps; `hit` (optional) can change a note: (i, shape-position info) -> [grade, key, dt]
func _rows(chart: String, step_ms := 100.0, bpm := 150.0) -> Array:
	var out: Array = []
	var hand := "R"
	var t := 1000.0
	var m := 1
	for i in chart.length():
		var c := chart[i]
		if c != ".":
			out.append([roundi(t), c, m, 1 if out.is_empty() else 0, c.to_lower() + hand, "g", 3.0, 0, bpm])
			hand = "L" if hand == "R" else "R"
		t += step_ms
		if i % 16 == 15:
			m += 1
	return out


func _miss(row: Array, how := "none", exp_hand := "") -> void:
	row[NoteLog.GRADE] = "b"
	match how:
		"none":
			row[NoteLog.KEY] = ""
			row[NoteLog.DT] = null
		"colour":
			row[NoteLog.KEY] = ("d" if str(row[NoteLog.KIND]).to_lower() == "k" else "k") + (exp_hand if exp_hand != "" else str(row[NoteLog.KEY]).substr(1, 1))
		"late":
			row[NoteLog.DT] = 95.0


func _run(rows: Array, dir := "Song") -> Dictionary:
	return {"head": {"t": 1.0, "dir": dir, "course": "Oni", "speed": 1.0}, "rows": rows}


func _titles(r: Dictionary) -> String:
	return " / ".join(r.findings.map(func(f): return f.title))


func _init() -> void:
	_rng.seed = 7
	# --- bursts: d.KKd.K holds KKd
	var ns := Diagnosis.annotate(_rows("d.kkd.k.........", 100.0, 150.0), 1.0, 0)
	_check(ns[1].shape == "kkd" and ns[2].shape == "kkd" and ns[3].shape == "kkd" and ns[1].pos == 0, "d.KKd.K: the tight notes form the burst KKd (got '%s')" % ns[1].shape)
	_check(ns[1].cls == "1/4", "...spaced 1/4 of a beat at 150 BPM (got '%s')" % ns[1].cls)
	_check(ns[0].shape != "kkd" and ns[4].shape != "kkd", "...and its neighbours aren't in it")
	# --- causes, wrong-colour kinds, knock-ons
	var rows := _rows("ddddkddddkdddd")
	_miss(rows[4], "colour")  # a kat hit as don: the finger stayed on the last colour
	ns = Diagnosis.annotate(rows, 1.0, 0)
	_check(ns[4].wc == "stuck", "wrong colour on a colour change: 'stuck' (got %s)" % ns[4].wc)
	rows = _rows("ddddkddddkdddd")
	_miss(rows[3], "colour")  # a don hit as kat, just before the kat: changed too soon
	ns = Diagnosis.annotate(rows, 1.0, 0)
	_check(ns[3].wc == "ahead", "wrong colour just before a change: 'ahead' (got %s)" % ns[3].wc)
	rows = _rows("dddddddddddddddd")
	_miss(rows[5])
	_miss(rows[6])
	_miss(rows[7])
	_miss(rows[12])
	ns = Diagnosis.annotate(rows, 1.0, 0)
	_check(not ns[5].knock and ns[6].knock and ns[7].knock and not ns[12].knock, "a miss's next notes are knock-ons; a later miss is a new one")
	var slow := _rows("d...............d...............d")
	_miss(slow[0])
	_miss(slow[1])
	ns = Diagnosis.annotate(slow, 1.0, 0)
	_check(not ns[1].knock, "a long gap lets you recover: no knock-on")
	var cl: Array = Diagnosis.analyze([_run(rows)]).clusters
	_check(cl.size() == 2 and cl[0].count == 3 and cl[1].count == 1, "clusters: first miss + knock-ons (%s)" % str(cl.map(func(c): return c.count)))
	# --- a planted pattern among others at the same speed is found; a slower/faster one isn't blamed
	var phrase := "kdddk...ddk...kkd...ddd...kkk...dkd..."
	var chart := ""
	for _i in 60:
		chart += phrase
	rows = _rows(chart, 90.0)
	var a := Diagnosis.annotate(rows, 1.0, 0)
	for i in a.size():
		if a[i].shape == "kdddk" and a[i].pos == 3 and _rng.randf() < 0.45:
			_miss(rows[i], "none")
		elif a[i].b >= 0 and _rng.randf() < 0.01:
			_miss(rows[i], "none")
	var r := Diagnosis.analyze([_run(rows)])
	_check(r.patterns[0].shape == "kdddk", "planted kdddk ranks first (got %s)" % r.patterns[0].shape)
	_check(r.patterns[0].evidence == "strong", "...with strong evidence (z %.1f, seen %d times)" % [r.patterns[0].z, r.patterns[0].occ])
	_check(_titles(r).contains("d d d") or _titles(r).contains("K d d d K"), "...and it's a finding: " + _titles(r))
	var wp: Array = r.patterns[0].pos_k
	_check(wp[3] == wp.max(), "...on its 4th note (%s)" % str(wp))
	_check(r.findings[0].has("place") or _titles(r).contains("K d d d K"), "...with a place to practise")
	# --- speed isn't blamed on the pattern: the same shape, everything worse when fast
	rows = []
	var fast := _rows("ddkddkddkddkddkddkddkddkddkddk...".repeat(30), 50.0)
	var slowrows := _rows("kkdkkdkkdkkdkkdkkdkkdkkdkkdkkd...".repeat(30), 200.0)
	for row in fast:
		if _rng.randf() < 0.15:
			_miss(row)
	for row in slowrows:
		if _rng.randf() < 0.01:
			_miss(row)
	r = Diagnosis.analyze([_run(fast), _run(slowrows)])
	var blamed: Array = r.findings.filter(func(f): return f.has("pattern"))
	_check(blamed.is_empty(), "misses that follow speed don't get blamed on a pattern (%s)" % _titles(r))
	_check(_titles(r).contains("Speed wall"), "...they're a speed wall: " + _titles(r))
	# --- the 7-9 mistake: one bad band with easier faster ones is no wall
	rows = []
	for spec in [[200.0, 0.01], [130.0, 0.08], [90.0, 0.01], [75.0, 0.01]]:
		var part := _rows("dddddddddddddddd....".repeat(60), spec[0])
		for row in part:
			if _rng.randf() < spec[1]:
				_miss(row)
		rows.append(_run(part))
	r = Diagnosis.analyze(rows)
	_check(not _titles(r).contains("Speed wall"), "a bump with easier speeds above it is no wall (%s)" % _titles(r))
	# --- noise finds nothing about patterns, over several seeds
	var false_alarms := 0
	for seed_i in 8:
		_rng.seed = 100 + seed_i
		rows = _rows(chart, 90.0)
		for row in rows:
			if _rng.randf() < 0.03:
				_miss(row)
		r = Diagnosis.analyze([_run(rows)])
		false_alarms += r.findings.filter(func(f): return f.has("pattern")).size()
	_check(false_alarms == 0, "pure noise: no pattern findings in 8 tries (%d)" % false_alarms)
	# --- layouts with one colour per hand: nothing about hands
	rows = _rows("ddddkddddkdddd")
	for i in rows.size():  # kkdd: the colour decides the hand
		rows[i][NoteLog.KEY] = str(rows[i][NoteLog.KIND]).to_lower() + ("L" if str(rows[i][NoteLog.KIND]).to_lower() == "k" else "R")
	_miss(rows[4], "colour", "R")
	ns = Diagnosis.annotate(rows, 1.0, 0, false)
	var slips := 0
	for n in ns:
		slips += 1 if n.slip else 0
	_check(slips == 0 and ns[3].exp == "", "kkdd: same hand twice is no slip, and no hand is 'due'")
	_check(ns[4].cause == "colour", "kkdd: a wrong colour is just that (got %s)" % ns[4].cause)
	ns = Diagnosis.annotate(_rows("ddddkddddkdddd"), 1.0, 0, true)
	_check(ns[3].exp != "", "kddk: a hand is due")
	r = Diagnosis.analyze([{"head": {"t": 1.0, "dir": "S", "course": "Oni", "speed": 1.0, "layout": "kkdd"}, "rows": rows}])
	_check(not r.alt and r.checked == 0, "analysis of a kkdd run checks no alternation")
	_check(r.fingers.Lk.k == 1 and r.fingers.Rk.n == 0 and r.fingers.Ld.n == 0, "kkdd: a kat hit as don is charged to the kat finger, the left hand")
	# --- too little data: nothing claimed
	r = Diagnosis.analyze([_run(_rows("dddddddd"))])
	_check(r.findings.is_empty(), "a few notes: no findings")
	r = Diagnosis.analyze([])
	_check(r.notes == 0 and r.findings.is_empty(), "no runs at all: no crash")
	# --- the note files
	var head := {"t": 123.456, "dir": "X", "course": "Oni", "level": "7", "speed": 1.0, "from": 1, "to": 0, "forfeit": false}
	_check(NoteLog.save(head, _rows("dkdk")), "notes save")
	_check(NoteLog.has_run(123.456) and NoteLog.rows(123.456).size() == 4, "...and read back")
	_check(NoteLog.heads().any(func(h): return float(h.t) == 123.456), "...and are listed")
	DirAccess.remove_absolute(NoteLog._path(123.456))
	print("FAILED %d" % _fails if _fails else "all passed")
	quit(1 if _fails else 0)
