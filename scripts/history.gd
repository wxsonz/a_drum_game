class_name History
## Every finished run, saved to user://history.jsonl (one JSON object per line, appended as a
## run ends, so a crash never loses earlier runs). The progress screen (progress.gd) reads it.
##
## A run record:
##   t (unix s), dir, title, course ("Ura" not "Edit"), level, speed, from, to (0 = end),
##   partial (a range or speed other than 1 was used), forfeit (left early), cleared,
##   good ok bad, total (notes in the run), score, gauge, max_combo,
##   slips checked (alternation), hits mean_ms sd_ms (GOOD/OK hit timing; + = late), offset_ms,
##   layout (key layout; none = kddk), m_total (measures in the chart), bm (measure -> [good, ok, bad, slips]; runs saved before
##   this existed have neither)

const DEFAULT_FILE := "user://history.jsonl"
const DEFAULT_LAYOUT := "kddk"  ## runs from before layouts existed were played like this
const LAYOUTS := ["kddk", "dkkd", "kdkd", "dkdk", "kkdd", "ddkk"]
const MIN_JUDGED := 10  ## a run that ended before this many notes was judged isn't worth keeping

static var file := DEFAULT_FILE  ## tests point this elsewhere
static var version := 0  ## goes up with every saved run (screens that cache a summary check it)
static var _cache: Array = []
static var _loaded := false


## All saved runs, oldest first.
static func all() -> Array:
	if not _loaded:
		_loaded = true
		_cache = []
		if FileAccess.file_exists(file):
			var f := FileAccess.open(file, FileAccess.READ)
			while f and not f.eof_reached():
				var line := f.get_line().strip_edges()
				if line == "":
					continue
				var v = JSON.parse_string(line)
				if v is Dictionary and v.has("t") and v.has("good"):
					_cache.append(v)
	return _cache


## Save a run. Returns false when it was too short to keep.
static func record(rec: Dictionary) -> bool:
	if int(rec.good) + int(rec.ok) + int(rec.bad) < MIN_JUDGED:
		return false
	all()  # make sure the file's earlier lines are cached before this one joins them
	_cache.append(rec)
	version += 1
	var f := FileAccess.open(file, FileAccess.READ_WRITE if FileAccess.file_exists(file) else FileAccess.WRITE)
	if f == null:
		push_error("could not save %s (error %d)" % [file, FileAccess.get_open_error()])
		return false
	f.seek_end()
	f.store_line(JSON.stringify(rec))
	f.close()
	return true


## The name a run's course is shown under: a .tkc chart's header name (G-006), else the course.
## Its `course` stays the key ("tkc:<id>" for a chart), so a renamed file keeps its runs.
static func display_course(r: Dictionary) -> String:
	return str(r.get("name", r.get("course", "")))


## The same conditions as `rec`: this song and course, whole song, normal speed. "Best" and
## "previous" only mean something between runs like that.
static func comparable(a: Dictionary, b: Dictionary) -> bool:
	return layout_of(a) == layout_of(b) and a.dir == b.dir and a.course == b.course and not a.forfeit and not b.forfeit \
		and a.get("from", 1) == b.get("from", 1) and a.get("to", 0) == b.get("to", 0) \
		and is_equal_approx(float(a.get("speed", 1.0)), float(b.get("speed", 1.0)))


## the key layout a run was played on
static func layout_of(r: Dictionary) -> String:
	return str(r.get("layout", DEFAULT_LAYOUT))


## Both colours on each hand: hands can alternate, and same-hand slips mean something. kkdd and
## ddkk have one colour per hand, so the colour decides the hand and slips aren't a thing.
static func is_alternating(layout: String) -> bool:
	return layout.length() == 4 and layout[0] != layout[1]


## the layouts with saved runs, plus `also`, in the usual order
static func layouts_used(also := "") -> Array:
	var seen := {also: true}
	for r in all():
		seen[layout_of(r)] = true
	return LAYOUTS.filter(func(l): return seen.has(l))


## Best score among earlier runs under the same conditions as `rec` (-1 when there are none).
static func best_before(rec: Dictionary) -> int:
	var best := -1
	for r in all():
		if r != rec and float(r.t) <= float(rec.t) and comparable(r, rec):
			best = maxi(best, int(r.score))
	return best


# ---------- numbers drawn from a record ----------

static func judged(r: Dictionary) -> int:
	return maxi(1, int(r.good) + int(r.ok) + int(r.bad))


## % of notes hit GOOD
static func accuracy(r: Dictionary) -> float:
	return 100.0 * int(r.good) / judged(r)


## % of notes hit GOOD or OK (not missed or BAD)
static func hit_rate(r: Dictionary) -> float:
	return 100.0 * (int(r.good) + int(r.ok)) / judged(r)


## % of alternation-checked notes played with the right hand; NAN when none were checked
static func alternation(r: Dictionary) -> float:
	var checked := int(r.get("checked", 0))
	if checked <= 0:
		return NAN
	return 100.0 * (checked - int(r.get("slips", 0))) / checked


## Longest combo as a % of the notes in the run
static func streak(r: Dictionary) -> float:
	return 100.0 * int(r.get("max_combo", 0)) / maxi(1, int(r.get("total", judged(r))))


## Timing spread (ms, lower = steadier), NAN without enough hits
static func spread(r: Dictionary) -> float:
	return float(r.sd_ms) if int(r.get("hits", 0)) >= MIN_JUDGED else NAN


## Timing bias (ms, + late), NAN without enough hits
static func bias(r: Dictionary) -> float:
	return float(r.mean_ms) if int(r.get("hits", 0)) >= MIN_JUDGED else NAN


# ---------- where in the song ----------

const MAX_BUCKETS := 120
const GOOD := 0  ## indexes into a bucket's four counts
const OK := 1
const BAD := 2
const SLIP := 3


static func has_measures(r: Dictionary) -> bool:
	return r.get("bm") is Dictionary and not r.bm.is_empty() and int(r.get("m_total", 0)) > 0


## the bucket (0..buckets-1) holding measure m of a chart with `total` measures: each bucket is an
## equal share of the song, so charts of any length line up from start to end
static func bucket_of(m: int, total: int, buckets: int) -> int:
	return clampi((m - 1) * buckets / maxi(1, total), 0, buckets - 1)


## The run's counts per bucket, flat: [good, ok, bad, slips] for bucket 0, then bucket 1...
## (all zeros for a run without measure data).
static func cells(r: Dictionary, buckets: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(buckets * 4)
	if not has_measures(r):
		return out
	var total := int(r.m_total)
	for k in r.bm:
		var c: Array = r.bm[k]
		var b := bucket_of(int(k), total, buckets)
		for i in 4:
			out[b * 4 + i] += int(c[i])
	return out


## Every run's cells added up, and how many runs played notes in each bucket:
## {"cells": flat counts, "runs": runs per bucket, "used": runs that had measure data}
static func spots(runs: Array, buckets: int) -> Dictionary:
	var sum := PackedInt32Array()
	sum.resize(buckets * 4)
	var played := PackedInt32Array()
	played.resize(buckets)
	var used := 0
	for r in runs:
		if not has_measures(r):
			continue
		used += 1
		var c := cells(r, buckets)
		for b in buckets:
			var notes := c[b * 4] + c[b * 4 + 1] + c[b * 4 + 2]
			if notes > 0:
				played[b] += 1
			for i in 4:
				sum[b * 4 + i] += c[b * 4 + i]
	return {"cells": sum, "runs": played, "used": used}


## notes judged in bucket b of a flat cells array
static func notes_in(c: PackedInt32Array, b: int) -> int:
	return c[b * 4] + c[b * 4 + 1] + c[b * 4 + 2]


## a bucket's rate (0..1) of one measure kind: "bad", "notgood" (OK + BAD) or "slip"; NAN with no notes
static func rate_in(c: PackedInt32Array, b: int, kind: int) -> float:
	var n := notes_in(c, b)
	if n <= 0:
		return NAN
	match kind:
		0: return float(c[b * 4 + BAD]) / n
		1: return float(c[b * 4 + OK] + c[b * 4 + BAD]) / n
	return float(c[b * 4 + SLIP]) / n


## how many of kind (0 BAD, 1 OK + BAD, 2 slips) happened in bucket b
static func events_in(c: PackedInt32Array, b: int, kind: int) -> int:
	match kind:
		0: return c[b * 4 + BAD]
		1: return c[b * 4 + OK] + c[b * 4 + BAD]
	return c[b * 4 + SLIP]


## The passages (a bucket and the neighbours nearly as bad) where `kind` goes wrong most, worst
## first, at most `count`: [{"b0", "b1", "rate", "events", "notes", "runs", "trend", "trend_se"}].
## Needs a spot to have been played in 3 runs and 8 notes (or fewer runs if that's all there is).
## trend = rate in the newer half of the runs minus the older half (negative = improving), NAN
## when there are too few runs to say; trend_se = its standard error (a change under about twice
## that is just luck of the draw).
static func worst(runs: Array, buckets: int, kind: int, count: int) -> Array:
	var data: Array = runs.filter(func(r): return has_measures(r))
	var agg := spots(data, buckets)
	var c: PackedInt32Array = agg.cells
	var min_runs := mini(3, int(agg.used))
	var eligible := func(b: int) -> bool: return agg.runs[b] >= min_runs and notes_in(c, b) >= 8
	var cand: Array = []
	for b in buckets:
		if eligible.call(b) and events_in(c, b, kind) > 0:
			cand.append(b)
	cand.sort_custom(func(a, b):
		var ra := rate_in(c, a, kind)
		var rb := rate_in(c, b, kind)
		return ra > rb or (ra == rb and notes_in(c, a) > notes_in(c, b)))
	var taken := PackedByteArray()
	taken.resize(buckets)
	var half := data.size() / 2
	var per_run: Array = data.map(func(r): return cells(r, buckets))
	var out: Array = []
	for b in cand:
		if out.size() >= count:
			break
		if taken[b]:
			continue
		var peak := rate_in(c, b, kind)
		var b0: int = b
		var b1: int = b
		while b0 > 0 and not taken[b0 - 1] and eligible.call(b0 - 1) and rate_in(c, b0 - 1, kind) >= peak * 0.5:
			b0 -= 1
		while b1 < buckets - 1 and not taken[b1 + 1] and eligible.call(b1 + 1) and rate_in(c, b1 + 1, kind) >= peak * 0.5:
			b1 += 1
		var ev := 0
		var notes := 0
		var seen := 0
		for i in range(b0, b1 + 1):
			ev += events_in(c, i, kind)
			notes += notes_in(c, i)
			seen = maxi(seen, agg.runs[i])
		var trend := NAN
		var se := 0.0
		if half >= 2:
			var old_ev := 0
			var old_n := 0
			var new_ev := 0
			var new_n := 0
			for j in data.size():
				for i in range(b0, b1 + 1):
					if j < half:
						old_ev += events_in(per_run[j], i, kind)
						old_n += notes_in(per_run[j], i)
					else:
						new_ev += events_in(per_run[j], i, kind)
						new_n += notes_in(per_run[j], i)
			if old_n >= 5 and new_n >= 5:
				var p_old := float(old_ev) / old_n
				var p_new := float(new_ev) / new_n
				trend = p_new - p_old
				se = sqrt(p_old * (1.0 - p_old) / old_n + p_new * (1.0 - p_new) / new_n)
		out.append({"b0": b0, "b1": b1, "rate": float(ev) / maxi(1, notes), "events": ev, "notes": notes, "runs": seen, "trend": trend, "trend_se": se})
		for i in range(maxi(0, b0 - 2), mini(buckets, b1 + 3)):
			taken[i] = 1
	return out


# ---------- clear lamps and a chart's summary ----------

const LAMP_NONE := 0  ## never played
const LAMP_PRACTICED := 1  ## only partial runs (a range or another speed) or ones left early
const LAMP_FAILED := 2  ## played the whole song at normal speed, gauge short of the clear line
const LAMP_CLEARED := 3
const LAMP_FULL_COMBO := 4  ## cleared without a single BAD
const LAMP_PERFECT := 5  ## every note GOOD
const LAMP_NAMES := ["NOT PLAYED", "PRACTICED", "NOT CLEARED", "CLEARED", "FULL COMBO", "ALL GOOD"]


## the lamp one whole-song run earns
static func lamp_of(r: Dictionary) -> int:
	if int(r.bad) == 0 and int(r.ok) == 0:
		return LAMP_PERFECT
	if int(r.bad) == 0:
		return LAMP_FULL_COMBO
	return LAMP_CLEARED if r.get("cleared", false) else LAMP_FAILED


## Every chart you've played, keyed "dir|course": {runs, lamp, best (score), acc (best % GOOD),
## last (unix time), recent (the last 24 runs' % GOOD, oldest first)}. Only whole-song runs at
## normal speed that weren't left early count for the lamp, best and acc ("real" runs); the
## sparkline uses them too, or every run when there are none. Scores are per layout: only `layout` counts.
static func chart_stats(layout := DEFAULT_LAYOUT) -> Dictionary:
	var out := {}
	for r in all():
		if layout_of(r) != layout:
			continue
		var k := "%s|%s" % [r.dir, r.course]
		var e: Dictionary = out.get_or_add(k, {"runs": 0, "lamp": LAMP_NONE, "best": 0, "acc": 0.0, "last": 0.0, "recent": [], "_any": []})
		e.runs += 1
		e.last = maxf(e.last, float(r.t))
		var real: bool = not r.get("partial", false) and not r.get("forfeit", false)
		if not r.get("forfeit", false):
			e._any.append(accuracy(r))
		if real:
			e.lamp = maxi(e.lamp, lamp_of(r))
			e.best = maxi(e.best, int(r.score))
			e.acc = maxf(e.acc, accuracy(r))
			e.recent.append(accuracy(r))
		else:
			e.lamp = maxi(e.lamp, LAMP_PRACTICED)
	for k in out:
		var e: Dictionary = out[k]
		var pick: Array = e.recent if not e.recent.is_empty() else e._any
		e.recent = pick.slice(maxi(0, pick.size() - 24))
		e.erase("_any")
	_tkc_file_keys(out)
	return out


## A .tkc chart's runs are keyed by the chart's `id` (a renamed or moved file keeps them), but
## the song list looks a chart up by its file name (Browser._hist_key: "dir|tkc:<file>"). Add each
## such chart's entry under the file its id lives in today, so its lamp and runs strip are the
## same before and after a rename. One entry, two keys.
static func _tkc_file_keys(out: Dictionary) -> void:
	var extra := {}
	for k in out.keys():
		var at := str(k).rfind("|")
		if at < 0 or not str(k).substr(at + 1).begins_with("tkc:"):
			continue
		var dir := str(k).left(at)
		var file := _chart_file(dir, str(k).substr(at + 5))
		if file == "":
			continue  # the file is gone: the runs are still there under the chart's id
		var key := "%s|tkc:%s" % [dir, file]
		if key != str(k):
			extra[key] = out[k]
	for k in extra:
		out[k] = extra[k]


## The file in the song folder `dir` whose chart carries `id`, or "" (the folder's charts are
## read by Library, which caches them by path and mtime). Settings is reached through the tree:
## a --script test compiles this file before the autoloads are registered.
static func _chart_file(dir: String, id: String) -> String:
	if id.length() != 32:
		return ""
	var root := _library_root()
	if root == "":
		return ""
	var folder := root.path_join(dir)
	if not DirAccess.dir_exists_absolute(folder):
		return ""
	for f in DirAccess.get_files_at(folder):
		var path := folder.path_join(f)
		if not Library._is_chart(path):
			continue  # only a chart's first line says it is one (the audio is not read)
		if str(Library.read_header(path).get("id", "")) == id:
			return f
	return ""


static func _library_root() -> String:
	var loop := Engine.get_main_loop()
	if loop == null or not loop is SceneTree:
		return ""
	var tree := loop as SceneTree
	if tree.root == null:
		return ""
	var settings := tree.root.get_node_or_null("Settings")
	return str(settings.library) if settings != null else ""


# ---------- one run, as the results page shows it ----------

const HIST_RANGE := 0.08  ## s each side of zero in a run's timing histogram
const HIST_BINS := 40


## hit times (s, + = late) -> counts in HIST_BINS equal bins from -HIST_RANGE to +HIST_RANGE
static func timing_hist(errs: Array) -> Array:
	var bins: Array = []
	bins.resize(HIST_BINS)
	bins.fill(0)
	for dt in errs:
		var b := int((float(dt) + HIST_RANGE) / (2.0 * HIST_RANGE) * HIST_BINS)
		if b >= 0 and b < HIST_BINS:
			bins[b] += 1
	return bins


## the line to paste into a chart's progress.md
static func log_row(r: Dictionary) -> String:
	var section := ""
	if int(r.get("to", 0)) > 0 or int(r.get("from", 1)) > 1:
		section = "m%d–%s, " % [int(r.get("from", 1)), str(int(r.to)) if int(r.get("to", 0)) > 0 else "end"]
	var speed := float(r.get("speed", 1.0))
	var date := Time.get_datetime_dict_from_unix_time(int(float(r.t)) + int(Time.get_time_zone_from_system().bias) * 60)
	return "| %04d-%02d-%02d | %s ★%s | %d | %d | %d | %d | game, %s%s×, %d slips%s |" % [
		date.year, date.month, date.day, display_course(r), r.level, int(r.good), int(r.ok), int(r.bad), int(r.get("max_combo", 0)),
		section, str(int(speed)) if speed == int(speed) else str(speed), int(r.get("slips", 0)), (", clear" if r.get("cleared", false) else "") + (", " + layout_of(r) if layout_of(r) != DEFAULT_LAYOUT else "")]


## the measures where the run went worst, [{m, good, ok, bad, slip, score}], worst first
static func worst_measures(r: Dictionary, count: int) -> Array:
	var out: Array = []
	if not r.get("bm") is Dictionary:
		return out
	for k in r.bm:
		var c: Array = r.bm[k]
		var score := int(c[2]) * 3 + int(c[1]) + int(c[3]) * 2
		if score > 0:
			out.append({"m": int(k), "good": int(c[0]), "ok": int(c[1]), "bad": int(c[2]), "slip": int(c[3]), "score": score})
	out.sort_custom(func(a, b): return a.score > b.score or (a.score == b.score and a.m < b.m))
	return out.slice(0, count)
