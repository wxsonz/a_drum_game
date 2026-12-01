class_name NoteLog
extends RefCounted
## What happened on every single note of a run, for the diagnose page. One file per run in
## user://notes/<time in ms>.json so the history file (read at every start) stays small: the first
## line is the run, the second its notes. A note is an array:
##   [chart ms, kind (d k D K), measure, free 0/1, key ("" none, else colour + hand: dL kR ...),
##    grade (g o b), ms early-/late+ (null with no press), early presses ignored before it, BPM]
## Runs from before this existed are imported once from their debug reports, which list every key
## press: each press points at its note (note time = press time - offset), so the run can be rebuilt
## exactly. A report whose rebuilt counts don't match its own result line is left out.

const DIR := "user://notes"
const SEEN := "user://notes/imported.json"  ## reports already looked at
const T := 0
const KIND := 1
const M := 2
const FREE := 3
const KEY := 4
const GRADE := 5
const DT := 6
const GHOST := 7
const BPM := 8


static func _path(t: float) -> String:
	return DIR.path_join("%d.json" % roundi(t * 1000.0))


static func has_run(t: float) -> bool:
	return FileAccess.file_exists(_path(t))


## rows for the judged notes of a run in the player (r.hits holds the route actually played)
static func rows_from(hits: Array) -> Array:
	var out: Array = []
	for n in hits:
		if n.judged == "":
			continue
		out.append([roundi(n.t * 1000.0), n.kind, n.m, 1 if n.free else 0, n.get("key", ""), n.judged.left(1),
			snappedf(n.dt * 1000.0, 0.1) if n.get("key", "") != "" else null, n.get("ghost", 0), snappedf(n.bpm, 0.01)])
	return out


## head: t dir title course level speed from to forfeit
static func save(head: Dictionary, rows: Array) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	var f := FileAccess.open(_path(float(head.t)), FileAccess.WRITE)
	if f == null:
		push_error("could not save notes (error %d)" % FileAccess.get_open_error())
		return false
	f.store_line(JSON.stringify(head))
	f.store_line(JSON.stringify(rows))
	f.close()
	return true


## every saved run's head, oldest first (only first lines are read)
static func heads() -> Array:
	var out: Array = []
	for name in DirAccess.get_files_at(DIR):
		if name == "imported.json" or not name.ends_with(".json"):
			continue
		var f := FileAccess.open(DIR.path_join(name), FileAccess.READ)
		if f == null:
			continue
		var h = JSON.parse_string(f.get_line())
		if h is Dictionary and h.has("t"):
			out.append(h)
	out.sort_custom(func(a, b): return float(a.t) < float(b.t))
	return out


static func rows(t: float) -> Array:
	var f := FileAccess.open(_path(t), FileAccess.READ)
	if f == null:
		return []
	f.get_line()
	var v = JSON.parse_string(f.get_line())
	return v if v is Array else []


# ---------- import from debug reports ----------

## A song file's path from its library-relative path: main.gd sets Settings.song_path (G-011). This
## file doesn't name the Settings autoload, so tests run with --script (no autoloads) still compile it.
static var song_path := func(rel: String) -> String:
	return ProjectSettings.globalize_path("res://").path_join("../taiko_library").path_join(rel).simplify_path()

## `history`: the saved runs, to give an imported run the same time as its record. Returns how many came in.
static func import_reports(history: Array, report_dir := "") -> int:
	if report_dir == "":
		report_dir = ProjectSettings.globalize_path("res://reports")
	DirAccess.make_dir_recursive_absolute(DIR)
	var seen = {}
	if FileAccess.file_exists(SEEN):
		var v = JSON.parse_string(FileAccess.get_file_as_string(SEEN))
		if v is Dictionary:
			seen = v
	var count := 0
	var names := DirAccess.get_files_at(report_dir)
	for name in names:
		if not name.ends_with(".txt") or seen.has(name):
			continue
		seen[name] = true
		var run := parse_report(report_dir.path_join(name), history)
		if run.is_empty() or has_run(float(run.head.t)):
			continue
		if save(run.head, run.rows):
			count += 1
	var f := FileAccess.open(SEEN, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(seen))
		f.close()
	return count


## a report rebuilt as {head, rows}; {} when it is autoplay, a branching chart, or doesn't add up
static func parse_report(path: String, history: Array) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		return {}
	var field := {}
	var keys: Array = []
	var key_re := RegEx.new()
	key_re.compile("^\\s*(-?[0-9.]+) s\\s+([dk])([LR])\\s+(GOOD|OK|BAD)\\s+([+-][0-9.]+) ms")
	var in_keys := false
	for line in text.split("\n"):
		if line.begins_with("KEYS  ("):
			in_keys = true
			continue
		if in_keys:
			var m := key_re.search(line)
			if m:
				keys.append([float(m.get_string(1)), m.get_string(2), m.get_string(3), m.get_string(4).to_lower().left(1), float(m.get_string(5))])
			continue
		for name in ["song", "course", "practice", "autoplay", "started", "result"]:
			if line.begins_with(name + " "):
				field[name] = line.substr(name.length()).strip_edges()
	if not field.has("song") or not field.has("result") or field.get("autoplay", "true") != "false" or keys.is_empty():
		return {}
	# song: "Title (folder)", and either may hold brackets: the folder is the part that exists
	var dir := ""
	var title := ""
	var song: String = field.song
	var at := song.find(" (")
	while at >= 0:
		var cand := song.substr(at + 2, song.length() - at - 3)
		if DirAccess.dir_exists_absolute(song_path.call(cand)):
			dir = cand
			title = song.left(at)
			break
		at = song.find(" (", at + 1)
	if dir == "":
		return {}
	var tja := ""
	for f in DirAccess.get_files_at(song_path.call(dir)):
		if f.get_extension().to_lower() == "tja":
			tja = song_path.call(dir).path_join(f)
	if tja == "":
		return {}
	var cp: PackedStringArray = str(field.get("course", "")).split(" ★")
	if cp.size() < 2:
		return {}
	var chart := Tja.parse(Tja.read_file(tja))
	var course = null
	for c in chart.courses:
		if c.name == cp[0]:
			course = c
	if course == null or course.branches.size() > 0:  # which branch was played isn't certain
		return {}
	var re := RegEx.new()
	re.compile("^m([0-9]+)–([0-9]+|end) at ([0-9.]+)×")
	var pm := re.search(str(field.get("practice", "")))
	if pm == null:
		return {}
	var from := int(pm.get_string(1))
	var to := 0 if pm.get_string(2) == "end" else int(pm.get_string(2))
	var speed := float(pm.get_string(3))
	var notes: Array = []
	var rolls: Array = []
	for o in Tja.path(course, func(_g): return "N"):
		if o.m < from or (to > 0 and o.m > to):
			continue
		if o.kind in Tja.HIT_KINDS:
			notes.append(o.duplicate())
		elif o.get("end") != null:
			rolls.append(o)
	notes.sort_custom(func(a, b): return a.t < b.t)
	Tja.assign_hands(notes, rolls, speed)
	# each press points at its note
	var j := 0
	var last := -1
	for k in keys:
		var nt: float = k[0] - k[4] / 1000.0 * speed
		var best := -1
		var i := j
		while i < notes.size() and notes[i].t < nt + 0.02:
			if absf(notes[i].t - nt) < 0.006 and not notes[i].has("key"):
				best = i
				break
			i += 1
		if best < 0:
			return {}  # a press with no note: not the chart this run was played on
		var n: Dictionary = notes[best]
		n.key = k[1] + k[2]
		n.judged = {"g": "good", "o": "ok", "b": "bad"}[k[3]]
		n.dt = k[4] / 1000.0
		j = best + 1
		last = maxi(last, best)
	var forfeit: bool = str(field.result).contains("(left early)")
	var counts := {"good": 0, "ok": 0, "bad": 0}
	for i in notes.size():
		var n: Dictionary = notes[i]
		if not n.has("judged"):
			n.judged = "bad" if (not forfeit or i <= last) else ""
		if n.judged != "":
			counts[n.judged] += 1
	var rr := RegEx.new()
	rr.compile("★[^|]*\\| ([0-9]+) \\| ([0-9]+) \\| ([0-9]+) \\|")
	var cm := rr.search(str(field.result))
	if cm == null or int(cm.get_string(1)) != counts.good or int(cm.get_string(2)) != counts.ok:
		return {}
	if not forfeit and int(cm.get_string(3)) != counts.bad:
		return {}
	var name: String = "Ura" if cp[0] == "Edit" else cp[0]
	var started := Time.get_unix_time_from_datetime_string(str(field.get("started", ""))) - int(Time.get_time_zone_from_system().bias) * 60
	# It must be a run in your history (same time, so "this run" finds it). Anything else in the reports
	# folder isn't a run you kept: too short to save, or a test run.
	var t := -1.0
	for h in history:
		if h.dir == dir and h.course == name and int(h.good) == counts.good and int(h.ok) == counts.ok and float(h.t) >= started - 5.0 and float(h.t) <= started + 900.0:
			t = float(h.t)
			break
	if t < 0.0:
		return {}
	var head := {"t": t, "dir": dir, "title": title, "course": name, "level": cp[1], "speed": speed, "from": from, "to": to, "forfeit": forfeit, "imported": true}
	return {"head": head, "rows": rows_from(notes)}
