class_name Tja
extends RefCounted
## TJA chart reader, ported from taiko_sim/src/tja.js. Note times are chart seconds from
## measure 1; audio time = t - offset.
##
## A course: { name, base, level, bpm, balloons, all, notes, hits, measures, branches, end }.
## A note: { t, m, bpm, scroll, gogo, kind ("d" "k" "D" "K" "roll" "bigroll" "balloon"),
## g (branch group, -1 outside), br ("N" "E" "M"), end (rolls), count (balloons) }.

const COURSES := {"0": "Easy", "1": "Normal", "2": "Hard", "3": "Oni", "4": "Edit"}
const HITS := {"1": "d", "2": "k", "3": "D", "4": "K"}
const ALIAS := {"A": "3", "B": "4"}  # newer TJA hand-hit big notes
const HIT_KINDS := ["d", "k", "D", "K"]


## Chart text from a file. Shift-JIS charts aren't valid UTF-8; their notes and commands are
## ASCII, so they're read byte-for-byte (titles come from the catalog instead).
static func read_file(path: String) -> String:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return ""
	var text := bytes.get_string_from_utf8() if _valid_utf8(bytes) else bytes.get_string_from_ascii()
	return text.trim_prefix("﻿")


static func _valid_utf8(b: PackedByteArray) -> bool:
	var i := 0
	var n := b.size()
	while i < n:
		var c := b[i]
		var more := 0 if c < 0x80 else 1 if c >= 0xC2 and c < 0xE0 else 2 if c >= 0xE0 and c < 0xF0 else 3 if c >= 0xF0 and c < 0xF5 else -1
		if more < 0 or i + more >= n:
			return false
		for k in more:
			if b[i + 1 + k] & 0xC0 != 0x80:
				return false
		i += 1 + more
	return true


static func _new_course(name: String, meta: Dictionary) -> Dictionary:
	return {"name": name, "base": "", "level": "?", "balloons": [], "bpm": _num(meta.get("BPM", "120"), 120.0), "lines": []}


static func _num(s, fallback := 0.0) -> float:
	var v := str(s).strip_edges().trim_suffix(",")
	if v == "":
		return fallback
	var x = _read(v)
	if x != null:
		return x
	return v.to_float() if v.is_valid_float() else fallback


## The number a TJA writes, as the core reads it: an optional sign, then a decimal of
## section 6b through TkcNum.parse — Godot's to_float sits an ulp off 50 of the library's
## 9122 distinct BPM/SCROLL numbers (tja-numbers card), and an imported .tkc must read the
## same as the core's own TJA read. null when v is none of those decimals: the caller then
## falls back to what it read before (to_float reads "1e3" and its friends).
static func _read(v: String) -> Variant:
	var neg := v.begins_with("-")
	var body := v.substr(1) if neg or v.begins_with("+") else v
	if body.find(".") < 0 and body.length() <= 15 and body.is_valid_int():
		# an integer of 15 digits is below 2^53, so to_int is exact and float() of it is
		# exact: parse gives that same double, only slower. (TkcNum's reader, ties to even.)
		var n := body.to_int()
		return -float(n) if neg else float(n)
	var x = TkcNum.parse(body)
	if x == null:
		return null
	return -x if neg else x


static func parse(text: String) -> Dictionary:
	var meta := {"BPM": "120", "OFFSET": "0"}
	var courses: Array = []
	var cur = null
	var in_chart := false
	var kv := RegEx.create_from_string("^([A-Z0-9]+):(.*)$")
	for raw in text.split("\n"):
		var line: String = raw
		var cut := line.find("//")
		if cut >= 0:
			line = line.substr(0, cut)
		line = line.strip_edges()
		if line.is_empty():
			continue
		if not in_chart:
			if line.begins_with("#START"):
				# no COURSE: header (course lived in the site's DB), or the P2 half of a STYLE:Double chart
				if cur == null or cur.has("notes"):
					var prev = cur
					cur = _new_course(prev.base if prev else "Oni", meta)
					if prev:
						cur.level = prev.level
						cur.bpm = prev.bpm
						cur.balloons = prev.balloons
					else:
						cur.level = meta.get("LEVEL", "?")
					courses.append(cur)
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
				cur = _new_course(COURSES.get(v, v), meta)
				courses.append(cur)
			elif cur and k == "LEVEL":
				cur.level = v
			elif cur and k == "BALLOON":
				cur.balloons = Array(v.replace(" ", ",").split(",", false)).map(func(x): return int(x))
			elif cur and k == "BPM":
				cur.bpm = _num(v, 120.0)
			else:
				meta[k] = v
			continue
		if line.begins_with("#END"):
			in_chart = false
			_build(cur)
			continue
		cur.lines.append(line)
	return {
		"title": meta.get("TITLE", "?"), "subtitle": str(meta.get("SUBTITLE", "")).trim_prefix("--"),
		"wave": meta.get("WAVE", ""), "offset": _num(meta.get("OFFSET", "0")),
		"demostart": _num(meta.get("DEMOSTART", "0")),
		"courses": courses.filter(func(c): return c.has("notes")),
	}


static func _build(c: Dictionary) -> void:
	var s := {  # running state, in a dictionary so the helper lambdas can change it
		"bpm": c.bpm, "scroll": 1.0, "num": 4.0, "den": 4.0, "gogo": false, "t": 0.0, "m": 1,
		"balloon": 0, "roll": null, "tokens": [],
		# Branching: every branch is laid out from the same start time; notes carry g (group
		# index) and br. Barlines come from whichever branch is written first.
		"grp": null, "branch": "", "sectionT": -INF, "prevSectionT": -INF,
	}
	var notes: Array = []
	var measures: Array = []
	var groups: Array = []

	var apply := func(cmd: String) -> void:
		var parts := cmd.substr(1).split(" ", false)
		var arg: String = parts[1] if parts.size() > 1 else ""
		match parts[0].to_upper():
			"BPMCHANGE": s.bpm = _num(arg, s.bpm)
			"SCROLL":
				var sc := _num(arg, 1.0)
				s.scroll = sc if sc != 0.0 else 1.0
			"MEASURE":
				var nd := arg.split("/")
				if nd.size() == 2:
					s.num = _num(nd[0], 4.0)
					s.den = _num(nd[1], 4.0)
			"GOGOSTART": s.gogo = true
			"GOGOEND": s.gogo = false
			"DELAY": s.t += _num(arg)

	var emit := func(ch: String, at: float) -> void:
		var n := {"t": at, "m": s.m, "bpm": s.bpm, "scroll": s.scroll, "gogo": s.gogo, "g": -1, "br": ""}
		if s.grp and s.branch != "":
			n.g = s.grp.i
			n.br = s.branch
		if HITS.has(ch):
			n.kind = HITS[ch]
			notes.append(n)
		elif ch == "5" or ch == "6":
			n.kind = "roll" if ch == "5" else "bigroll"
			n.end = null
			notes.append(n)
			s.roll = n
		elif ch == "7" or ch == "9":
			n.kind = "balloon"
			n.count = c.balloons[s.balloon] if s.balloon < c.balloons.size() and c.balloons[s.balloon] > 0 else 5
			s.balloon += 1
			n.end = null
			notes.append(n)
			s.roll = n
		elif ch == "8" and s.roll:
			s.roll.end = at
			s.roll = null

	var flush := func() -> void:
		var start: float = s.t
		var n := 0
		for tok in s.tokens:
			if tok is String:
				n += 1
		var bar: bool = s.grp == null or s.branch == s.grp.first
		var first := true
		for tok in s.tokens:
			if not tok is String:
				apply.call(tok.cmd)
				continue
			if first and bar:
				measures.append({"m": s.m, "t": start, "bpm": s.bpm, "scroll": s.scroll, "gogo": s.gogo})
			first = false
			emit.call(tok, s.t)
			s.t += 60.0 / s.bpm * 4.0 * s.num / s.den / n
		if n == 0:
			if bar:
				measures.append({"m": s.m, "t": start, "bpm": s.bpm, "scroll": s.scroll, "gogo": s.gogo})
			s.t += 60.0 / s.bpm * 4.0 * s.num / s.den
		s.tokens = []
		s.m += 1

	var has_notes := func() -> bool:
		return s.tokens.any(func(x): return x is String)
	# commands queued between measures take effect before a branch jump
	var settle := func() -> void:
		if not has_notes.call():
			for x in s.tokens:
				apply.call(x.cmd)
			s.tokens = []
	var note_end := func() -> void:
		if s.grp and s.branch != "":
			s.grp.endT = maxf(s.grp.endT, s.t)
			s.grp.endM = maxi(s.grp.endM, s.m)
	var close_group := func() -> void:
		if s.grp == null:
			return
		note_end.call()
		s.t = s.grp.endT
		s.m = s.grp.endM
		s.grp = null
		s.branch = ""

	for line in c.lines:
		if line.begins_with("#"):
			var parts: PackedStringArray = line.substr(1).split(" ", false)
			var cmd := parts[0].to_upper()
			var rest := "".join(parts.slice(1))
			if cmd == "BRANCHSTART":
				settle.call()
				close_group.call()
				var xy := rest.split(",")
				var prev = measures.back() if measures.size() else null
				var grp := {
					"i": groups.size(), "type": (xy[0] if xy.size() > 0 and xy[0] != "" else "p").to_lower(),
					"x": _num(xy[1]) if xy.size() > 1 else 0.0, "y": _num(xy[2]) if xy.size() > 2 else 0.0,
					"t": s.t, "m": s.m, "endT": s.t, "endM": s.m, "decideT": prev.t if prev else s.t,
					"save": {"bpm": s.bpm, "scroll": s.scroll, "num": s.num, "den": s.den, "gogo": s.gogo},
					"has": [], "first": "",
				}
				# a #SECTION written at the branch point resets counting for the *next* branch
				grp.sectionT = s.sectionT if s.sectionT < grp.decideT else s.prevSectionT
				groups.append(grp)
				s.grp = grp
			elif cmd == "N" or cmd == "E" or cmd == "M":
				if s.grp == null:
					continue
				settle.call()
				note_end.call()
				for k in s.grp.save:
					s[k] = s.grp.save[k]
				s.t = s.grp.t
				s.m = s.grp.m
				s.branch = cmd
				if s.grp.first == "":
					s.grp.first = cmd
				s.grp.has.append(cmd)
			elif cmd == "BRANCHEND":
				settle.call()
				close_group.call()
			elif cmd == "SECTION":
				settle.call()
				s.prevSectionT = s.sectionT
				s.sectionT = s.t
			else:
				s.tokens.append({"cmd": line})
			continue
		for ch in line:
			if ch == ",":
				flush.call()
			elif ch >= "0" and ch <= "9":
				s.tokens.append(ch)
			elif ch >= "A" and ch <= "Z":
				s.tokens.append(ALIAS.get(ch, "0"))
	if has_notes.call():
		flush.call()  # last measure left unterminated
	close_group.call()
	if s.roll:
		s.roll.end = s.t
	for g in groups:
		g.erase("save")
	for i in notes.size():
		notes[i].i = i
	c.all = notes
	c.branches = groups
	c.measures = measures
	c.notes = path(c, func(_g): return "M")  # default view: master
	c.hits = c.notes.filter(func(n): return n.kind in HIT_KINDS)
	assign_hands(c.hits, c.notes.filter(func(n): return n.get("end") != null))
	var end: float = s.t
	for n in notes:
		end = maxf(end, n.end if n.get("end") != null else n.t)
	c.end = end
	c.erase("lines")


## Notes along one route through the branches. pick(group) -> "N" | "E" | "M"; a branch the
## chart doesn't write falls back to the nearest one it does.
static func path(c: Dictionary, pick: Callable) -> Array:
	var order := ["M", "E", "N"]
	var route := []
	for g in c.branches:
		var want: String = pick.call(g)
		var got: String = g.has[0] if g.has.size() else "M"
		if want in g.has:
			got = want
		else:
			for b in order.slice(order.find(want)):
				if b in g.has:
					got = b
					break
		route.append(got)
	return c.all.filter(func(n): return n.g < 0 or n.br == route[n.g])


const BREAK_RESET := 1.5  ## s of real time without notes after which either hand may start


## Full alternate, R L R L ..., in stretches. A stretch starts at a "free" note: the first,
## the first after a drumroll or balloon, or the first after a break of BREAK_RESET seconds
## of real time (so slow practice counts its longer gaps). After a roll or a long rest you
## can't be expected to remember the last hand: a free note takes either hand, and the player
## re-anchors the stretch's labels to the hand actually used. n.seg numbers the stretches.
static func assign_hands(hits: Array, rolls := [], speed := 1.0) -> void:
	var seg := -1
	var k := 0
	var prev = null
	for n in hits:
		var after_roll := prev != null and rolls.any(func(r): return r.t > prev.t and r.t < n.t)
		n.free = prev == null or after_roll or (n.t - prev.t) / speed >= BREAK_RESET
		if n.free:
			seg += 1
			k = 0
		n.hand = "L" if k % 2 else "R"
		n.seg = seg
		k += 1
		prev = n
