class_name TjaToTkc
extends RefCounted
## Reads a TJA and builds the `.tkc` of one of its courses (game/CHART_FORMAT.md section 8:
## "From TJA: exact"). scripts/tja.gd is the core's TJA reader; this builder lays the chart out
## in *positions* with the same rules (`_build` there: one measure per line's tokens, a cell per
## token, `#BPMCHANGE`, `#MEASURE`, `#SCROLL`, gogo, balloons, branches), so the `.tkc`'s times
## come out the core's times.
##
##   var r := TjaToTkc.from_file("/lib/Song/song.tja", {"course": "oni"})   # {ok, doc, why, warnings}
##   TkcWrite.save(r.doc, "/lib/Song/my Oni.tkc")
##
## A branched chart: `branch` picks the route ("M" Master, "E" Expert, "N" Normal; Master by
## default and, when a group does not write it, the reader's own fallback: M, then E, then N).
## What a `.tkc` cannot hold is reported in `warnings`, never dropped silently: `#DELAY`, a meter
## change inside a measure, a note inside a roll, a roll with no `8`, branches of different
## lengths, a course name the core would name otherwise.

const ORDER := ["M", "E", "N"]
const HITS := {"1": 0, "2": 1, "3": 2, "4": 3}  ## TJA note character -> the doc's kind
const ALIAS := {"A": "3", "B": "4"}
const AUDIO_EXT := ["ogg", "mp3", "wav", "flac"]


## The courses a `.tja` holds, for a chooser: [{name, kind, level, branches}].
static func courses(text: String) -> Array:
	var out: Array = []
	for c in _head(text).courses:
		var branches: Array = []
		for line in c.lines:
			var words := (line as String).substr(1).split(" ", false)
			if (line as String).begins_with("#") and words.size() > 0:
				var b: String = words[0].to_upper()
				if b in ORDER and not b in branches:
					branches.append(b)
		out.append({"name": c.name, "kind": c.kind, "level": c.level, "branches": branches})
	return out


## Reads a `.tja` file and builds the `.tkc` of one course. opts: `course` (a kind `oni`, a
## course name `Oni`, or its number), `branch` (`M` `E` `N`), `audio` (a path to use instead of
## the one its header names), `source` (the name the report calls it).
static func from_file(path: String, opts := {}) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _no("cannot read " + path)
	var o := opts.duplicate()
	o["folder"] = path.get_base_dir()
	if not o.has("source"):
		o["source"] = path.get_file()
	return from_text(Tja.read_file(path), o)


## The same, from the chart's text.
static func from_text(text: String, opts := {}) -> Dictionary:
	var head := _head(text)
	if head.courses.is_empty():
		return _no("the TJA has no course with notes (a #START and an #END)")
	var pick := _pick_course(head.courses, opts)
	if pick < 0:
		var names := PackedStringArray()
		for c in head.courses:
			names.append(c.name)
		return _no("the TJA has %d courses (%s): say which" % [head.courses.size(), ", ".join(names)])
	var c: Dictionary = head.courses[pick]
	var branch := str(opts.get("branch", "M")).to_upper()
	if not branch in ORDER:
		branch = "M"
	var b := _B.new()
	b.pick = branch
	b.bpm = c.bpm
	b.balloons = c.balloons
	b.build(c.lines)
	b.keep()
	var warns := b.warnings()
	var audio := _audio(str(opts.get("folder", "")), str(head.meta.get("WAVE", "")),
		str(opts.get("audio", "")))
	if audio == "":
		return _no("no audio file for this TJA (its WAVE is '%s'): the .tkc needs the audio's SHA-256" %
			str(head.meta.get("WAVE", "")))
	var rate := TkcNew.audio_rate(audio)
	if rate < 1:
		return _no("cannot read the sample rate of %s" % audio)
	# 1. the header
	var d := TkcDoc.new()
	d.id = TkcNew.new_id()
	d.title = _title(head.meta, audio)
	d.artist = _artist(head.meta)
	d.audio = audio.get_file()
	d.audio_sha256 = FileAccess.get_sha256(audio)
	d.rate = rate
	d.offset = int(round(0.0 - Tja._num(head.meta.get("OFFSET", "0"), 0.0) * float(rate)))
	if head.meta.has("DEMOSTART"):
		var ds := Tja._num(head.meta.get("DEMOSTART", "0"), 0.0)
		if ds > 0.0:
			d.preview = int(round(ds * float(rate)))
	d.kind = c.kind
	d.name = c.name
	d.level = _level(c.level, warns)
	d.source = "tja " + str(opts.get("source", ""))
	# 2. the chart, in positions
	for e in b.tempos:
		if e.kept:
			d.tempos.append({"pos": e.pos, "bpm": TkcDoc.norm_decimal(e.bpm)})
	if d.tempos.is_empty() or TkcPos.cmp(d.tempos[0].pos, TkcPos.START) > 0:
		d.tempos.push_front({"pos": TkcPos.START, "bpm": TkcDoc.norm_decimal(c.bpm)})
	for e in b.meters:
		if e.kept:
			d.meters.append({"bar": e.pos.x, "num": e.num, "den": e.den})
	d.meters.sort_custom(func(x, y): return x.bar < y.bar)
	for e in b.scrolls:
		if e.kept:
			d.scrolls.append({"pos": e.pos, "x": TkcDoc.norm_decimal(e.x)})
	for e in b.gogos:
		if e.kept:
			d.gogos.append({"from": e.from, "to": e.to})
	for e in b.barlines:
		if e.kept:
			d.barlines.append({"pos": e.pos, "on": e.on})
	for n in b.notes:
		if n.kept:
			d.notes.append({"pos": n.pos, "kind": n.kind, "end": n.end, "hits": n.hits})
	TkcPos.sort_by(d.tempos, "pos")
	TkcPos.sort_by(d.scrolls, "pos")
	TkcPos.sort_by(d.notes, "pos")
	# 3. the TJA's last bar, when it is past the last note (its outro: CHART_FORMAT 4)
	var last := b.last_bar()
	if last >= TkcPos.BAR_CAP:
		warns.append("the TJA has %d bars; a .tkc has %d" % [last, TkcPos.BAR_CAP - 1])
	elif last > d.last_bar():
		d.end_bar = last
	var open := _open_rolls(d, b.bar, warns)
	if open != "":
		return _no(open)
	var why := _dupes(d.notes)
	if why != "":
		return _no(why)
	why = d.validate()
	if why != "":
		return _no(why)
	var named: String = TkcDoc.KIND_NAMES[TkcDoc.KINDS.find(c.kind)]
	if c.name != named:
		warns.append("the TJA calls the course '%s'; the core will call the .tkc '%s'" % [c.name, named])
	return {"ok": true, "doc": d, "why": "", "warnings": warns, "branches": b.routes()}


# ---------- the TJA's header and courses ----------

static func _head(text: String) -> Dictionary:
	var meta := {"BPM": "120", "OFFSET": "0"}
	var list: Array = []
	var cur = null
	var in_chart := false
	## The reader's balloon list, as the core keeps it: a BALLOON: header fills it (never the
	## course it stands after: the core writes a BALLOON: after #END through to nothing, only
	## to the list), and the course a #START begins takes the list as it stands then (the
	## core's build snapshots r->balloon_count at chart_start). A COURSE: header clears it.
	var pending: Array = []
	var kv := RegEx.create_from_string("^([A-Z0-9]+):(.*)$")
	for raw in text.split("\n"):
		var line: String = raw
		var cut := line.find("//")
		if cut >= 0:
			line = line.substr(0, cut)
		line = line.strip_edges()
		if line == "":
			continue
		if not in_chart:
			if line.begins_with("#START"):
				if cur == null or cur.built:
					var prev = cur
					cur = _new_course(prev.base if prev else "Oni", meta)
					if prev:
						cur.level = prev.level
						cur.bpm = prev.bpm
					else:
						cur.level = str(meta.get("LEVEL", "?"))
					list.append(cur)
				cur.balloons = pending.duplicate()
				if cur.base == "":
					cur.base = cur.name
				var side := line.substr(6).strip_edges().to_upper()
				if side == "P1" or side == "P2":
					cur.name = "%s %s" % [cur.base, side]
				in_chart = true
				continue
			var m := kv.search(line)
			if not m:
				continue
			var k := m.get_string(1)
			var v := m.get_string(2).strip_edges()
			if k == "COURSE":
				var name := str(v)
				pending = []
				cur = _new_course(name, meta)
				list.append(cur)
			elif cur and k == "LEVEL":
				cur.level = v
			elif cur and k == "BALLOON":
				var hits: Array = []
				for x in v.replace(" ", ",").split(",", false):
					hits.append(int(str(x)))
				pending = hits
			elif cur and k == "BPM":
				cur.bpm = Tja._num(v, 120.0)
			else:
				meta[k] = v
			continue
		if line.begins_with("#END"):
			in_chart = false
			cur.built = true
			continue
		cur.lines.append(line)
	var kept: Array = []
	for c in list:
		if c.built:
			kept.append(c)
	return {"meta": meta, "courses": kept}


static func _new_course(name: String, meta: Dictionary) -> Dictionary:
	var kind := _kind_of(name)
	var shown := name
	if shown == "" or shown.begins_with("COURSE"):
		shown = "Oni"
	return {"name": shown, "base": "", "kind": kind, "level": "?", "balloons": [],
		"bpm": Tja._num(meta.get("BPM", "120"), 120.0), "lines": [], "built": false}


static func _kind_of(name: String) -> String:
	var num := {"0": "easy", "1": "normal", "2": "hard", "3": "oni", "4": "ura"}
	if num.has(name):
		return num[name]
	var low := name.to_lower()
	if low.begins_with("easy"):
		return "easy"
	if low.begins_with("normal"):
		return "normal"
	if low.begins_with("hard"):
		return "hard"
	if low.begins_with("edit") or low.begins_with("ura"):
		return "ura"
	return "oni"


static func _pick_course(list: Array, opts: Dictionary) -> int:
	if opts.has("course"):
		var want = opts["course"]
		if want is int:
			return want if want >= 0 and want < list.size() else -1
		var w := str(want).to_lower()
		for i in list.size():
			if w == str(list[i].name).to_lower():
				return i
		for i in list.size():
			if w == str(list[i].kind):
				return i
		return -1
	if list.size() == 1:
		return 0
	for i in list.size():
		if list[i].kind == "oni":
			return i
	return -1


static func _title(meta: Dictionary, audio: String) -> String:
	var t := str(meta.get("TITLE", "")).strip_edges()
	if t == "":
		t = str(meta.get("TITLEJA", "")).strip_edges()
	if t == "" or TkcDoc.text_form(t) == null:
		t = audio.get_base_dir().get_file()
	if t == "" or TkcDoc.text_form(t) == null:
		t = "Untitled"
	return t


static func _artist(meta: Dictionary) -> Variant:
	var a := str(meta.get("SUBTITLE", "")).strip_edges().trim_prefix("--").strip_edges()
	if a == "" or TkcDoc.text_form(a) == null:
		return null
	return a


static func _level(s: String, warns: Array) -> int:
	var v := int(str(s).strip_edges())
	if v < 1 or v > 20:
		warns.append("LEVEL '%s' is not 1 to 20: written as %d" % [s, clampi(v, 1, 20)])
		return clampi(v, 1, 20) if v > 0 else 1
	return v


static func _audio(folder: String, wave: String, override: String) -> String:
	if override != "" and FileAccess.file_exists(override):
		return override
	if folder != "" and wave != "":
		var p := folder.path_join(wave)
		if FileAccess.file_exists(p):
			return p
	if folder == "" or not DirAccess.dir_exists_absolute(folder):
		return ""
	var found := PackedStringArray()
	for f in DirAccess.get_files_at(folder):
		if f.get_extension().to_lower() in AUDIO_EXT:
			found.append(folder.path_join(f))
	if found.size() == 1:
		return found[0]
	if wave != "":
		for p in found:
			if p.get_file().to_lower() == wave.get_file().to_lower():
				return p
	return ""


static func _dupes(notes: Array) -> String:
	for i in range(1, notes.size()):
		if TkcPos.cmp(notes[i - 1].pos, notes[i].pos) == 0:
			return "two notes at %s (one chart cannot hold both)" % TkcPos.text(notes[i].pos)
	return ""


## A roll the reader leaves open: the TJA starts another one before its '8', so the reader
## gives the first no end, and the core never lets a note without an end be hit. A .tkc
## always writes a roll's end, so the ones the route keeps end where the next note stands
## (a note exactly at a roll's or balloon's end is allowed, CHART_FORMAT 6b), or at the
## chart's end when no note follows. The reader keeps the span open instead, so each one is
## reported in `warnings`.
static func _open_rolls(d: TkcDoc, last_bar: int, warns: Array) -> String:
	var tail := Vector4i(last_bar, 0, 0, 1)
	for n in d.notes:
		if n.kind < TkcCheck.KIND_ROLL or n.end != TkcPos.NONE:
			continue
		var to := tail
		for m in d.notes:
			if TkcPos.cmp(m.pos, n.pos) > 0:
				to = m.pos
				break
		n.end = to
		warns.append("a roll at %s has no '8'; the reader leaves it open, and the .tkc ends "
			% TkcPos.text(n.pos) + "it at the next note, %s" % TkcPos.text(n.end))
	return ""


static func _no(why: String) -> Dictionary:
	return {"ok": false, "doc": null, "why": why, "warnings": [], "branches": {}}


# ---------- the builder: TJA lines -> positions ----------

class _B extends RefCounted:
	var bpm := 120.0
	var scroll := 1.0
	var num := 4
	var den := 4
	var gogo := false
	var bar := 1
	var pick := "M"
	var balloons: Array = []
	var balloons_used := 0

	var tokens: Array = []
	var grp = null
	var branch := ""
	var roll = null
	var open_gogo = null

	var notes: Array = []
	var tempos: Array = []
	var scrolls: Array = []
	var meters: Array = []
	var gogos: Array = []
	var bars: Array = []
	var barlines: Array = []
	var groups: Array = []
	var seen := {}
	var warns: Array = []

	func build(lines: Array) -> void:
		for line in lines:
			if (line as String).begins_with("#"):
				_command(line)
				continue
			for ch in line:
				if ch == ",":
					flush()
				elif ch >= "0" and ch <= "9":
					tokens.append(ch)
				elif ch >= "A" and ch <= "Z":
					tokens.append(str(ALIAS.get(ch, "0")))
		if _has_notes():
			flush()
		close_group()
		if roll != null and roll.end == TkcPos.NONE:
			roll.end = Vector4i(bar, 0, 0, 1)
			warns.append("a roll at %s has no '8'; the reader ends it at the chart's end, "
				% TkcPos.text(roll.pos) + "which the .tkc writes as %s" % TkcPos.text(roll.end))
		if open_gogo != null:
			_warn_once("GOGOEND", "a #GOGOSTART has no #GOGOEND: the gogo ends at the chart's end")

	func warnings() -> Array:
		var out := warns.duplicate()
		for e in gogos:
			if e.from.x >= TkcPos.BAR_CAP:
				out.append("a gogo after bar %d is not written" % (TkcPos.BAR_CAP - 1))
		return out

	## The TJA's last bar: the measures it writes, its trailing empty ones too (once the
	## lines are read, `bar` is the number of the measure after the last one).
	func last_bar() -> int:
		return maxi(1, bar - 1)

	func _has_notes() -> bool:
		for t in tokens:
			if t is String:
				return true
		return false

	## A group's index, for what is written inside one of its branches; the reader keeps
	## everything before its first #N/#E/#M on every route (g -1).
	func _g() -> int:
		return grp.i if grp != null and branch != "" else -1

	func _br() -> String:
		return branch if grp != null else ""

	func _command(line: String) -> void:
		var parts := (line as String).substr(1).split(" ", false)
		if parts.is_empty():
			return
		var cmd: String = parts[0].to_upper()
		var rest := "".join(parts.slice(1))
		match cmd:
			"BRANCHSTART":
				settle()
				close_group()
				grp = {"i": groups.size(), "m": bar, "endM": bar, "first": "", "has": [],
					"ends": {}, "save": {"bpm": bpm, "scroll": scroll, "num": num, "den": den,
					"gogo": gogo}}
			"N", "E", "M":
				if grp == null:
					return
				settle()
				note_end()
				for k in grp.save:
					set(k, grp.save[k])
				bar = grp.m
				branch = cmd
				if grp.first == "":
					grp.first = cmd
				grp.has.append(cmd)
			"BRANCHEND":
				settle()
				close_group()
			"SECTION":
				settle()
			_:
				tokens.append({"cmd": line})

	func settle() -> void:
		if _has_notes():
			return
		for t in tokens:
			if not t is String:
				apply(t.cmd, Vector4i(bar, 0, 0, 1))
		tokens = []

	func note_end() -> void:
		if grp != null and branch != "":
			grp.endM = maxi(grp.endM, bar)
			grp.ends[branch] = maxi(int(grp.ends.get(branch, 0)), bar)

	func close_group() -> void:
		if grp == null:
			return
		note_end()
		groups.append(grp)
		bar = grp.endM
		grp = null
		branch = ""

	func flush() -> void:
		var n := 0
		for t in tokens:
			if t is String:
				n += 1
		var i := 0
		var first := true
		for t in tokens:
			if not t is String:
				apply(t.cmd, _cmd_pos(i, n))
				continue
			if first:
				_bar_flag()
				first = false
			emit(t, _pos(i, n))
			i += 1
		if first:
			_bar_flag()
		tokens = []
		bar += 1

	## The gogo flag at this measure's start, for this branch: what the reader records for it.
	func _bar_flag() -> void:
		for b in bars:
			if b.bar == bar and b.g == _g() and b.br == _br():
				b.gogo = gogo
				return
		bars.append({"bar": bar, "gogo": gogo, "g": _g(), "br": _br()})

	## The position of the i-th of n cells: its beat fraction in this bar's meter.
	func _pos(i: int, n: int) -> Vector4i:
		if n <= 0:
			return Vector4i(bar, 0, 0, 1)
		var total := i * num
		return TkcPos.make(bar, total / n, total % n, n)

	func _cmd_pos(i: int, n: int) -> Vector4i:
		if n <= 0:
			return Vector4i(bar, 0, 0, 1)  ## an empty measure: its commands start it
		if i >= n:
			return Vector4i(bar + 1, 0, 0, 1)  ## after its last cell: the next bar's start
		return _pos(i, n)

	func emit(ch: String, pos: Vector4i) -> void:
		if HITS.has(ch):
			_note(pos, int(HITS[ch]), TkcPos.NONE, 0)
		elif ch == "5" or ch == "6":
			roll = _note(pos, TkcCheck.KIND_ROLL if ch == "5" else TkcCheck.KIND_ROLL_BIG,
				TkcPos.NONE, 0)
		elif ch == "7" or ch == "9":
			var hits := 5
			if balloons_used < balloons.size() and int(balloons[balloons_used]) > 0:
				hits = int(balloons[balloons_used])
			balloons_used += 1
			roll = _note(pos, TkcCheck.KIND_BALLOON, TkcPos.NONE, hits)
		elif ch == "8" and roll != null:
			roll.end = pos
			roll = null

	func _note(pos: Vector4i, kind: int, end: Vector4i, hits: int) -> Dictionary:
		var n := {"pos": pos, "kind": kind, "end": end, "hits": hits, "g": _g(), "br": _br(),
			"gogo": gogo, "kept": false}
		notes.append(n)
		return n

	func apply(cmd: String, pos: Vector4i) -> void:
		var parts := (cmd as String).substr(1).split(" ", false)
		if parts.is_empty():
			return
		var name: String = parts[0].to_upper()
		var arg: String = parts[1] if parts.size() > 1 else ""
		match name:
			"BPMCHANGE":
				var v := Tja._num(arg, bpm)
				if v != bpm:
					bpm = v
					_event(tempos, {"pos": pos, "bpm": bpm}, "pos")
			"SCROLL":
				var sc := Tja._num(arg, 1.0)
				var x := sc if sc != 0.0 else 1.0
				if x != scroll:
					scroll = x
					_event(scrolls, {"pos": pos, "x": x}, "pos")
			"MEASURE":
				_meter(arg, pos)
			"GOGOSTART":
				gogo = true
				if open_gogo == null:
					open_gogo = pos
				else:
					_warn_once("GOGOSTART", "a second #GOGOSTART inside a gogo: its range keeps "
						+ "the first start")
			"GOGOEND":
				gogo = false
				if open_gogo == null:
					_warn_once("GOGOEND", "#GOGOEND without #GOGOSTART")
				elif TkcPos.cmp(pos, open_gogo) <= 0:
					_warn_once("GOGOEND", "#GOGOEND at or before its #GOGOSTART")
				open_gogo = null
			"BARLINEOFF":
				_barline(pos, false)
			"BARLINEON":
				_barline(pos, true)
			"DELAY":
				_warn_once("DELAY", "#DELAY adds time a .tkc has no line for: times after it differ")
			_:
				_warn_once(name, "#" + name + " changes nothing in the core's reader; left out")

	func _meter(arg: String, pos: Vector4i) -> void:
		if pos.y != 0 or pos.z != 0:
			_warn_once("MEASURE", "a #MEASURE inside a measure: a .tkc meter starts at a bar, so "
				+ "it is applied from the next bar")
			return
		var nd := arg.split("/")
		if nd.size() != 2:
			_warn_once("MEASURE", "a #MEASURE that is not NUM/DEN is left out")
			return
		var n := Tja._num(nd[0], 4.0)
		var dd := Tja._num(nd[1], 4.0)
		if n < 1.0 or dd < 1.0 or n != floorf(n) or dd != floorf(dd) or n > 1000.0 or dd > 1000.0:
			_warn_once("MEASURE", "a #MEASURE that is not whole beats is left out")
			return
		if int(n) != num or int(dd) != den:
			num = int(n)
			den = int(dd)
			_event(meters, {"pos": Vector4i(pos.x, 0, 0, 1), "num": num, "den": den}, "pos")

	func _barline(pos: Vector4i, on: bool) -> void:
		if pos.y != 0 or pos.z != 0:
			_warn_once("BARLINE", "a barline change inside a measure: .tkc barlines start at a bar")
			return
		for e in barlines:
			if e.pos.x == pos.x:
				e.on = on
				e.g = _g()
				e.br = _br()
				return
		if barlines.size() > 0 and barlines[barlines.size() - 1].on == on:
			return
		barlines.append({"pos": Vector4i(pos.x, 0, 0, 1), "on": on, "g": _g(), "br": _br(),
			"kept": false})

	## Records a timing line; the last one at a position wins (the reader applies them in order).
	func _event(list: Array, e: Dictionary, key: String) -> void:
		e["g"] = _g()
		e["br"] = _br()
		e["kept"] = false
		for i in list.size():
			if TkcPos.cmp(list[i][key], e[key]) == 0:
				list[i] = e
				return
		list.append(e)

	func _warn_once(key: String, what: String) -> void:
		if seen.has(key):
			return
		seen[key] = true
		warns.append(what)

	## Which branch each group took, as scripts/tja.gd's `path` does it.
	## The route's gogo: every measure start and note carries the reader's flag; a run of them
	## is one `gogo A - B` line, from the first true position to the first false one after it.
	func _make_gogos(route: Dictionary) -> void:
		var flags := {}
		for b in bars:
			if b.g >= 0 and b.br != route.get(b.g, ""):
				continue
			if flags.has(b.bar) and b.g < 0:
				continue
			flags[b.bar] = b.gogo
		var pts: Array = []
		for bar in flags:
			pts.append({"pos": Vector4i(bar, 0, 0, 1), "on": flags[bar]})
		for n in notes:
			if n.kept:
				pts.append({"pos": n.pos, "on": n.gogo})
		TkcPos.sort_by(pts, "pos")
		var from := TkcPos.NONE
		var last := 1
		var seen := {}
		for p in pts:
			var key := TkcPos.text(p.pos)
			if seen.has(key):
				continue
			seen[key] = true
			last = maxi(last, p.pos.x)
			if p.on:
				if TkcPos.is_none(from):
					from = p.pos
			elif not TkcPos.is_none(from):
				if TkcPos.cmp(p.pos, from) > 0:
					gogos.append({"from": from, "to": p.pos, "g": -1, "br": "", "kept": true})
				from = TkcPos.NONE
		if not TkcPos.is_none(from):
			var to := Vector4i(last + 1, 0, 0, 1)
			if TkcPos.cmp(to, from) > 0:
				gogos.append({"from": from, "to": to, "g": -1, "br": "", "kept": true})

	func routes() -> Dictionary:
		var route := {}
		for g in groups:
			var got: String = g.has[0] if g.has.size() > 0 else "M"
			if pick in g.has:
				got = pick
			else:
				for b in ORDER.slice(maxi(ORDER.find(pick), 0)):
					if b in g.has:
						got = b
						break
			route[g.i] = got
		return route

	## Keeps the chosen route's notes and lines; names a group whose branches differ in length.
	func keep() -> void:
		var route := routes()
		for n in notes:
			n.kept = n.g < 0 or n.br == route.get(n.g, "")
		for list in [tempos, scrolls, meters, barlines]:
			for e in list:
				e.kept = e.g < 0 or e.br == route.get(e.g, "")
		_make_gogos(route)
		for g in groups:
			var got: String = route.get(g.i, "")
			var reach := int(g.ends.get(got, 0))
			if reach != g.endM and g.has.size() > 1:
				warns.append("branch group %d: '%s' ends %d bars before the longest branch, so the "
					% [g.i + 1, got, g.endM - reach]
					+ "bars after it are laid out from a different measure in the .tkc")
