class_name Diagnosis
extends RefCounted
## Works out what is really going wrong, from runs saved note by note (NoteLog). No drawing here.
##
## The ideas that keep the answers honest:
##  - A first miss and its knock-ons are different things. Two BADs in a row are usually one mistake,
##    so a note within KNOCK_NOTES of a miss isn't blamed on its own pattern: it isn't "at risk".
##  - Faster is harder, so a pattern is compared with what you miss at the SAME speed: `expected` is
##    what your miss rate per speed band predicts for those very notes. `excess` = misses beyond
##    that = misses you'd save by fixing the pattern, which is what findings are ranked by.
##  - Few notes prove little, so `z` says how far from chance it is, and findings need z >= Z_MIN. For
##    a pattern, notes in one burst aren't independent (one bad burst is several notes), so bursts are
##    what's counted, and it must have been seen MIN_OCC times.
##  - A pattern is a burst: notes at one spacing, bound to the tighter side (d.KKd.K holds the burst
##    KKd). Bursts over MAX_SHAPE notes are streams, looked at through 4-note windows.

const KNOCK_NOTES := 2  ## notes after a miss that are knock-ons
const KNOCK_MS := 700.0  ## ...unless this long a gap lets you recover
const MAX_SHAPE := 8
const Z_MIN := 2.5
const Z_PATTERN := 3.0  ## there are many patterns to test: some look bad by luck
const MIN_NOTES := 300  ## below this, say there isn't enough to go on
const MIN_OCC := 8  ## times a pattern must be seen before it is called a problem
const SPEED_EDGES := [0.0, 3.0, 5.0, 7.0, 9.0, 11.0, 13.0, 15.0, 1000.0]  ## notes a second
const CLASSES := [[0.125, "1/8"], [1.0 / 6.0, "1/6"], [0.25, "1/4"], [1.0 / 3.0, "1/3"], [0.5, "1/2"], [1.0, "1/1"]]
const DEPTHS := [[1, "1"], [2, "2–4"], [5, "5–8"], [9, "9–16"], [17, "17+"]]
const CAUSES := ["none", "colour_hand", "colour_finger", "colour", "early", "late"]
const CAUSE_NAMES := {"none": "No key pressed", "colour_hand": "Wrong colour, wrong hand", "colour_finger": "Wrong colour, right hand", "colour": "Wrong colour", "early": "Right key, too early", "late": "Right key, too late"}


## One run's notes as dictionaries, with everything worked out from their order. run_i: which run.
## alt: the layout lets hands alternate (see History.is_alternating); without it, no hand is "due".
static func annotate(rows: Array, speed: float, run_i: int, alt := true) -> Array:
	var out: Array = []
	speed = maxf(speed, 0.01)
	for row in rows:
		var key: String = str(row[NoteLog.KEY]) if row[NoteLog.KEY] != null else ""
		out.append({"run": run_i, "t": float(row[NoteLog.T]), "kind": str(row[NoteLog.KIND]), "c": str(row[NoteLog.KIND]).to_lower(), "m": int(row[NoteLog.M]),
			"free": int(row[NoteLog.FREE]) == 1, "key": key, "pc": key.left(1), "hand": key.substr(1, 1), "grade": str(row[NoteLog.GRADE]),
			"dt": float(row[NoteLog.DT]) if row[NoteLog.DT] != null else NAN, "ghost": int(row[NoteLog.GHOST]), "bpm": float(row[NoteLog.BPM])})
	var n := out.size()
	for i in n:  # real-time gaps, what the hands feel
		var a: Dictionary = out[i]
		a.gp = (a.t - out[i - 1].t) / speed if i > 0 else INF
		a.gn = (out[i + 1].t - a.t) / speed if i < n - 1 else INF
		a.nps = 1000.0 / minf(a.gp, a.gn) if minf(a.gp, a.gn) < INF else 0.0
		a.band = _band(a.nps)
		a.change = i > 0 and not a.free and out[i - 1].c != a.c
	# hands: what alternation asks for here, and slips (as the player counts them)
	var last := ""
	for a in out:
		a.alt = alt
		a.exp = "" if not alt or a.free or last == "" else ("L" if last == "R" else "R")
		a.slip = alt and a.hand != "" and last != "" and not a.free and a.hand == last
		last = a.hand
	# bursts
	_bursts(out, alt)
	# why each miss happened, and whether it's a knock-on of one just before
	var since_bad := 1000
	var since_slip := 1000
	var last_bad_t := -INF
	for i in n:
		var a: Dictionary = out[i]
		a.cause = _cause(a) if a.grade == "b" else ""
		a.wc = ""
		if a.grade == "b" and a.key != "" and a.pc != a.c:  # which wrong colour: kept the last one, or changed a note early
			a.wc = "stuck" if a.change else "ahead" if i + 1 < n and out[i + 1].c == a.pc else "other"
		a.knock = since_bad < KNOCK_NOTES and (a.t - last_bad_t) / speed < KNOCK_MS
		a.after_slip = since_slip <= KNOCK_NOTES
		if a.grade == "b":
			if not a.knock:
				a.first = true
			since_bad = 0
			last_bad_t = a.t
		else:
			since_bad += 1
		since_slip = 0 if a.slip else since_slip + 1
	return out


static func _band(nps: float) -> int:
	for b in SPEED_EDGES.size() - 1:
		if nps < SPEED_EDGES[b + 1]:
			return b
	return SPEED_EDGES.size() - 2


static func band_name(b: int) -> String:
	if b == 0:
		return "<%d" % int(SPEED_EDGES[1])
	if b == SPEED_EDGES.size() - 2:
		return "%d+" % int(SPEED_EDGES[b])
	return "%d–%d" % [int(SPEED_EDGES[b]), int(SPEED_EDGES[b + 1])]


static func _cause(a: Dictionary) -> String:
	if a.key == "":
		return "none"
	if a.pc != a.c:
		if not a.alt:
			return "colour"
		return "colour_finger" if a.exp == "" or a.hand == a.exp else "colour_hand"
	return "early" if a.dt < 0.0 else "late"


## 1/4 etc. of a beat for a gap, "" when it's no plain division
static func spacing_class(gap_chart_ms: float, bpm: float) -> String:
	var beats := gap_chart_ms * bpm / 60000.0
	for c in CLASSES:
		if absf(beats - c[0]) / c[0] < 0.1:
			return c[1]
	return ""


## Split into bursts: runs of equal gaps, a note going to the tighter of its two sides. Sets
## b (burst id, -1 alone), pos, blen, shape ("ddk"), cls ("1/4"), bhand (hand it starts on).
static func _bursts(notes: Array, alt := true) -> void:
	var n := notes.size()
	var run_of := PackedInt32Array()  # per gap: its run of equal gaps, -1 too wide to bind
	run_of.resize(maxi(0, n - 1))
	var gaps := PackedFloat32Array()
	gaps.resize(maxi(0, n - 1))
	var rid := -1
	for i in n - 1:
		var g: float = notes[i + 1].t - notes[i].t
		gaps[i] = g
		if notes[i + 1].free or g * notes[i].bpm / 60000.0 > 1.05:
			run_of[i] = -1
			continue
		if i == 0 or run_of[i - 1] < 0 or absf(g - gaps[i - 1]) > 0.12 * minf(g, gaps[i - 1]):
			rid += 1
		run_of[i] = rid
	var owner := PackedInt32Array()
	owner.resize(n)
	for i in n:
		var left := run_of[i - 1] if i > 0 else -1
		var right := run_of[i] if i < n - 1 else -1
		if left < 0:
			owner[i] = right
		elif right < 0:
			owner[i] = left
		else:
			owner[i] = left if gaps[i - 1] <= gaps[i] + 0.5 else right
	var i := 0
	var burst := 0
	while i < n:
		var j := i
		if owner[i] >= 0:
			while j + 1 < n and owner[j + 1] == owner[i]:
				j += 1
		if j == i:
			var a: Dictionary = notes[i]
			a.b = -1
			a.pos = 0
			a.blen = 1
			a.shape = ""
			a.cls = ""
			a.bhand = ""
		else:
			var shape := ""
			for k in range(i, j + 1):
				shape += notes[k].c
			var cls := spacing_class(notes[i + 1].t - notes[i].t, notes[i].bpm)
			var start: String = "" if not alt else notes[i].exp if notes[i].exp != "" else notes[i].hand
			for k in range(i, j + 1):
				var a: Dictionary = notes[k]
				a.b = burst
				a.pos = k - i
				a.blen = j - i + 1
				a.shape = shape
				a.cls = cls
				a.bhand = start
			burst += 1
		i = j + 1


static func _acc() -> Dictionary:
	return {"n": 0, "m": 0.0, "s": 0.0}


static func _push(acc: Dictionary, x: float) -> void:
	acc.n += 1
	var d: float = x - acc.m
	acc.m += d / acc.n
	acc.s += d * (x - acc.m)


static func sd(acc: Dictionary) -> float:
	return sqrt(acc.s / acc.n) if acc.n > 1 else 0.0


## z of k events where e were expected out of n
static func z_of(k: float, e: float, n: float) -> float:
	if n <= 0.0 or e <= 0.0:
		return 0.0
	var p := clampf(e / n, 0.0001, 0.9999)
	return (k - e) / sqrt(n * p * (1.0 - p))


static func _is_event(a: Dictionary, kind: String) -> bool:
	return a.grade == "b" if kind == "bad" else a.grade != "g"


## runs: [{head, rows}], oldest first. kind: "bad" (misses) or "notgood" (OK and BAD).
static func analyze(runs: Array, kind := "bad") -> Dictionary:
	var all: Array = []  # notes by run
	var flat: Array = []
	var any_alt := runs.is_empty()
	for ri in runs.size():
		var run_alt := History.is_alternating(str(runs[ri].head.get("layout", History.DEFAULT_LAYOUT)))
		any_alt = any_alt or run_alt
		var run_layout := str(runs[ri].head.get("layout", History.DEFAULT_LAYOUT))
		var ns := annotate(runs[ri].rows, float(runs[ri].head.get("speed", 1.0)), ri, run_alt)
		for a in ns:
			a.dir = str(runs[ri].head.get("dir", ""))
			if not run_alt:  # one colour per hand: a note belongs to the finger of its colour, whatever was pressed
				a.owner_hand = "L" if run_layout[0] == a.c else "R"
		all.append(ns)
		flat.append_array(ns)
	var res := {"alt": any_alt, "kind": kind, "notes": flat.size(), "runs": runs.size(), "bad": 0, "ok": 0, "good": 0, "first": 0, "knock": 0, "slips": 0, "checked": 0, "ghosts": 0,
		"causes": {}, "wc": {"stuck": 0, "ahead": 0, "other": 0, "L": 0, "R": 0}, "bands": [], "slices": {}, "patterns": [], "fingers": {}, "timing": {}, "depth": [], "clusters": [], "by_run": all, "findings": []}
	for c in CAUSES:
		res.causes[c] = 0
	# speed bands first: the yardstick
	var bn := PackedInt32Array()
	var bk := PackedInt32Array()
	bn.resize(SPEED_EDGES.size() - 1)
	bk.resize(SPEED_EDGES.size() - 1)
	var band_t: Array = []
	for b in bn.size():
		band_t.append(_acc())
	for a in flat:
		match a.grade:
			"b": res.bad += 1
			"o": res.ok += 1
			_: res.good += 1
		if a.grade == "b":
			if a.knock:
				res.knock += 1
			else:
				res.first += 1
				res.causes[a.cause] += 1
				if a.wc != "":
					res.wc[a.wc] += 1
					res.wc[a.hand] += 1
		res.ghosts += a.ghost
		if not a.knock:
			bn[a.band] += 1
			if _is_event(a, kind):
				bk[a.band] += 1
		if a.key != "" and a.pc == a.c:
			_push(band_t[a.band], a.dt)
	var total_n := 0
	var total_k := 0
	for b in bn.size():
		total_n += bn[b]
		total_k += bk[b]
	var base := float(total_k) / maxi(1, total_n)
	res.base = base
	var rate_of := PackedFloat32Array()
	rate_of.resize(bn.size())
	for b in bn.size():
		rate_of[b] = float(bk[b]) / bn[b] if bn[b] >= 20 else base
		res.bands.append({"name": band_name(b), "n": bn[b], "k": bk[b], "rate": float(bk[b]) / bn[b] if bn[b] > 0 else 0.0, "t": band_t[b]})
	# slices and patterns
	var sl := {}
	var pats := {}
	var depth: Array = []
	for d in DEPTHS:
		depth.append({"name": d[1], "n": 0, "k": 0, "e": 0.0, "t": _acc()})
	for name in ["Ld", "Lk", "Rd", "Rk"]:
		res.fingers[name] = {"n": 0, "k": 0, "e": 0.0, "t": _acc()}
	var hand_t := {"L": _acc(), "R": _acc()}
	var change_t := {"change": _acc(), "same": _acc()}
	var slip_by := {"change": [0, 0], "same": [0, 0]}
	for a in flat:
		if a.exp != "":
			res.checked += 1
			var sk: String = "change" if a.change else "same"
			slip_by[sk][1] += 1
			if a.slip:
				res.slips += 1
				slip_by[sk][0] += 1
		if a.key != "" and a.pc == a.c:
			_push(hand_t[a.hand], a.dt)
			if not a.free and a.gp < INF:
				_push(change_t["change" if a.change else "same"], a.dt)
			if a.b >= 0:
				_push(_depth_of(depth, a.pos).t, a.dt)
		if a.knock:
			continue
		var ev := _is_event(a, kind)
		var e: float = rate_of[a.band]
		var names: Array = []
		if not a.free and a.gp < INF:
			names.append("change" if a.change else "same")
		if a.free:
			names.append("free")
		if a.after_slip:
			names.append("after_slip")
		if a.b >= 0 and a.blen >= 3:
			names.append("first" if a.pos == 0 else "last" if a.pos == a.blen - 1 else "middle")
			if a.bhand != "":
				names.append("start_" + a.bhand)
		if a.exp != "":
			names.append("hand_" + a.exp)
		for name in names:
			var s: Dictionary = sl.get_or_add(name, {"n": 0, "k": 0, "e": 0.0})
			s.n += 1
			s.e += e
			if ev:
				s.k += 1
		if a.b >= 0:
			var dp: Dictionary = _depth_of(depth, a.pos)
			dp.n += 1
			dp.e += e
			if ev:
				dp.k += 1
		var fh: String = a.get("owner_hand", a.exp if a.exp != "" else a.hand)
		if fh != "":
			var f: Dictionary = res.fingers[fh + a.c]
			f.n += 1
			f.e += e
			if ev:
				f.k += 1
			if a.key != "" and a.pc == a.c:
				_push(f.t, a.dt)
		if a.b >= 0:
			_count_pattern(pats, a, e, ev)
	for k in sl:
		sl[k].z = z_of(sl[k].k, sl[k].e, sl[k].n)
	res.slices = sl
	res.depth = depth
	res.timing = {"hand": hand_t, "change": change_t, "slip_by": slip_by}
	# patterns, ranked by misses beyond what the speed explains
	var list: Array = []
	for key in pats:
		var p: Dictionary = pats[key]
		p.excess = p.k - p.e
		# bursts, not notes, are the samples: how many bursts went wrong, against how many would have
		var seen: int = p.seen.size()
		var per_burst := float(p.n) / maxi(1, seen)
		var chance: float = 1.0 - pow(1.0 - clampf(p.e / p.n, 0.0, 0.999), per_burst)
		p.z = z_of(p.hit.size(), chance * seen, seen)
		p.ratio = p.k / maxf(p.e, 0.01)
		p.evidence = "strong" if p.z >= Z_PATTERN and p.occ >= MIN_OCC and p.k >= 6 else "maybe" if p.z >= 2.0 and p.occ >= MIN_OCC and p.k >= 4 else "thin" if p.excess > 0.0 else "fine"
		if p.occ >= 3:
			list.append(p)
	list.sort_custom(func(a, b): return a.excess > b.excess)
	res.patterns = list
	res.clusters = _clusters(all)
	res.findings = _findings(res)
	return res


static func _depth_of(depth: Array, pos: int) -> Dictionary:
	var i := DEPTHS.size() - 1
	while i > 0 and pos + 1 < DEPTHS[i][0]:
		i -= 1
	return depth[i]


static func _count_pattern(pats: Dictionary, a: Dictionary, e: float, ev: bool) -> void:
	var key := ""
	var shape := ""
	var pos := 0
	var stream := false
	if a.blen <= MAX_SHAPE:
		shape = a.shape
		pos = a.pos
		key = shape + "|" + a.cls
	else:  # a stream: this note and the three before it
		if a.pos < 3:
			return
		shape = a.shape.substr(a.pos - 3, 4)
		pos = 3
		stream = true
		key = "~" + shape + "|" + a.cls
	var p: Dictionary = pats.get_or_add(key, {"key": key, "shape": shape, "cls": a.cls, "stream": stream, "n": 0, "k": 0, "e": 0.0, "occ": 0, "nps": _acc(),
		"pos_n": [], "pos_k": [], "causes": {}, "start": {"L": [0, 0], "R": [0, 0]}, "where": {}, "songs": {}, "seen": {}, "hit": {}})
	if p.pos_n.is_empty():
		for _i in shape.length():
			p.pos_n.append(0)
			p.pos_k.append(0)
	p.n += 1
	p.e += e
	p.pos_n[pos] += 1
	p.songs[a.dir] = true
	var inst: String = "%d|%d|%d" % [a.run, a.b, a.pos if stream else 0]
	p.seen[inst] = true
	if pos == 0 or stream:
		p.occ += 1
		if a.bhand != "":
			p.start[a.bhand][1] += 1
	_push(p.nps, a.nps)
	if ev:
		p.k += 1
		p.pos_k[pos] += 1
		p.hit[inst] = true
		if a.grade == "b":
			p.causes[a.cause] = p.causes.get(a.cause, 0) + 1
		if a.bhand != "":
			p.start[a.bhand][0] += 1
		var w: String = "%d|%d" % [a.run, a.m]
		p.where[w] = p.where.get(w, 0) + 1


## Every first miss with its knock-ons, per run, in the order they happened.
static func _clusters(all: Array) -> Array:
	var out: Array = []
	for ri in all.size():
		var ns: Array = all[ri]
		var i := 0
		while i < ns.size():
			var a: Dictionary = ns[i]
			if a.grade == "b" and not a.knock:
				var j := i + 1
				var count: int = 1
				while j < ns.size() and not (ns[j].grade == "b" and not ns[j].knock) and (ns[j].knock or (j + 1 < ns.size() and ns[j + 1].knock and ns[j + 1].grade == "b")):
					if ns[j].grade == "b":
						count += 1
					j += 1
				out.append({"run": ri, "i": i, "count": count, "cause": a.cause, "m": a.m})
				i = j
			else:
				i += 1
	return out


## where a pattern goes wrong most, to practise: {run, m, misses} or {}
static func worst_place(p: Dictionary) -> Dictionary:
	var best := ""
	for w in p.where:
		if best == "" or p.where[w] > p.where[best]:
			best = w
	if best == "":
		return {}
	var parts: PackedStringArray = best.split("|")
	return {"run": int(parts[0]), "m": int(parts[1]), "misses": p.where[best]}


## pretty form of a shape: "ddk" -> "d d K"
static func shape_text(shape: String) -> String:
	var parts := PackedStringArray()
	for c in shape:
		parts.append("K" if c == "k" else "d")
	return " ".join(parts)


static func _pct(x: float) -> String:
	return "%.0f%%" % (x * 100.0) if x >= 0.1 else "%.1f%%" % (x * 100.0)


# ---------- findings ----------

## Plain-language findings, the one worth most first: {title, why, fix, score, tab, pattern?}.
## Everything here has beaten chance; an empty list means nothing stands out.
static func _findings(r: Dictionary) -> Array:
	var out: Array = []
	var word: String = "miss" if r.kind == "bad" else "non-GOOD hit"
	var words: String = "misses" if r.kind == "bad" else "non-GOOD hits"
	if r.notes < MIN_NOTES:
		return out
	# patterns
	var used := 0
	for p in r.patterns:
		if used >= 3 or p.evidence != "strong" or p.excess < 2.0:
			continue
		used += 1
		var name: String = ("…" if p.stream else "") + shape_text(p.shape) + (" (%s)" % p.cls if p.cls != "" else "")
		var worst_pos := 0
		for i in p.pos_k.size():
			if p.pos_k[i] > p.pos_k[worst_pos]:
				worst_pos = i
		var extra := ""
		if not p.stream and p.pos_k[worst_pos] * 2 >= p.k and p.shape.length() > 1:
			extra = " Mostly note %d of %d." % [worst_pos + 1, p.shape.length()]
		var fix := "Loop it slowly with both starting hands, then raise the speed."
		var sl: Array = p.start.L
		var sr: Array = p.start.R
		if sl[1] >= 8 and sr[1] >= 8:
			var rl: float = float(sl[0]) / sl[1]
			var rrr: float = float(sr[0]) / sr[1]
			if rl >= rrr * 1.7 and sl[0] >= 3:
				fix = "It's worse starting on the left (%s of the time vs %s). Drill that start first." % [_pct(rl), _pct(rrr)]
			elif rrr >= rl * 1.7 and sr[0] >= 3:
				fix = "It's worse starting on the right (%s of the time vs %s). Drill that start first." % [_pct(rrr), _pct(rl)]
		out.append({"title": "%s costs you %.0f extra %s" % [name, p.excess, words if p.excess >= 1.5 else word],
			"why": "%s of these notes go wrong, where %s would at this speed (%d of %d).%s%s" % [_pct(float(p.k) / p.n), _pct(p.e / p.n), p.k, p.n, extra, " Only seen in one song so far." if p.songs.size() == 1 else ""],
			"fix": fix, "score": p.excess, "tab": 0, "pattern": p.key, "place": p})
	if r.kind == "bad" and r.bad > 0:
		# knock-ons
		if r.knock >= 8 and float(r.knock) / r.bad >= 0.25:
			var per: float = float(r.bad) / maxi(1, r.first)
			out.append({"title": "One mistake becomes %.1f" % per, "why": "%d of your %d misses come right after another miss. The hands stop or lose their order, and the next notes go too." % [r.knock, r.bad],
				"fix": "Practise playing through: after a miss, keep alternating and catch the next note. Never stop to fix one.", "score": r.knock * 0.6, "tab": 1})
		# what the first miss is
		var firsts: int = maxi(1, r.first)
		var none_n: int = r.causes.none
		if none_n >= 8 and float(none_n) / firsts >= 0.3:
			out.append({"title": "%s of first misses: no key at all" % _pct(float(none_n) / firsts), "why": "%d times the note went by with no press. That points at losing your place or not keeping up, more than at aim." % none_n,
				"fix": "Drop to about 0.85× so every note gets a press, even a wrong one. A wrong colour keeps your hands in order; a skipped note breaks it.", "score": none_n * 0.5, "tab": 1})
		var col: int = r.causes.colour_hand + r.causes.colour_finger + r.causes.colour
		if col >= 6 and float(col) / firsts >= 0.2:
			var hand_led: bool = r.causes.colour_hand > r.causes.colour_finger
			var w: Dictionary = r.wc
			var why := "%d of %d also used the wrong hand: the colour chose the hand, the old kkdd reflex." % [r.causes.colour_hand, col] if hand_led \
				else "Your hands stayed in order on all but %d of %d: it's the finger choosing the wrong colour, not alternation." % [r.causes.colour_hand, col]
			if not r.alt:
				why = "%d notes got the other colour." % col
			why += " %d kept the previous note's colour, %d changed colour a note too soon." % [w.stuck, w.ahead]
			var side := ""
			if r.alt and w.L >= 6 and w.L >= w.R * 2:
				side = "left"
			elif r.alt and w.R >= 6 and w.R >= w.L * 2:
				side = "right"
			if side != "":
				why += " %d of them were on your left hand, %d on your right." % [w.L, w.R]
			var fix := "Time decides the hand, colour decides the finger. Slow down until each kat is a finger choice on whichever hand is due."
			if not r.alt:
				fix = "Reading is outrunning you here. Slow down until you read each note before it arrives."
			elif not hand_led:
				if w.stuck >= w.ahead * 1.5:
					fix = "The finger is staying on the last colour. Loop alternating dk and kd pairs, then kddk, until the change is on time."
				elif w.ahead >= w.stuck * 1.5:
					fix = "The finger is changing too soon. Read one note at a time: play kdddk slowly and hold the don fingers until the kat arrives."
				else:
					fix = "Slow down until you read each note ahead of time, and keep alternating even when you're unsure."
				if side != "":
					fix += " Start with your %s hand." % side
			out.append({"title": "%s of first misses: wrong colour" % _pct(float(col) / firsts), "why": why, "fix": fix, "score": col * 0.5, "tab": 1})
		var mistimed: int = r.causes.early + r.causes.late
		if mistimed >= 8 and float(mistimed) / firsts >= 0.25:
			var late: bool = r.causes.late >= r.causes.early
			out.append({"title": "%s of first misses: pressed too %s" % [_pct(float(mistimed) / firsts), "late" if late else "early"],
				"why": "The right key, outside the timing window: %d late, %d early." % [r.causes.late, r.causes.early],
				"fix": "You're falling behind the note; look a little further ahead and lighten the stroke." if late else "You're rushing. Tap along with the song without looking at the notes, then bring them back.", "score": mistimed * 0.4, "tab": 2})
	# a speed wall: the first band much worse than everything slower
	var below_n := 0
	var below_k := 0
	for i in r.bands.size():
		var b: Dictionary = r.bands[i]
		if below_n >= 100 and b.n >= 40:
			var rb: float = float(below_k) / below_n
			var above_n := 0
			var above_k := 0
			for j in range(i, r.bands.size()):
				above_n += r.bands[j].n
				above_k += r.bands[j].k
			var e: float = rb * above_n
			var z := z_of(above_k, e, above_n)
			var holds := true  # a wall stays a wall: every faster band with enough notes is worse too
			for j in range(i, r.bands.size()):
				if r.bands[j].n >= 40 and float(r.bands[j].k) / r.bands[j].n < rb * 1.5:
					holds = false
			if holds and above_k >= 8 and z >= Z_MIN + 1.0 and float(b.k) / b.n >= maxf(rb * 1.8, 0.02):
				out.append({"title": "Speed wall at %s notes/s" % b.name, "why": "Below it %s of notes go wrong; from there up, %s (%d of %d)." % [_pct(rb), _pct(float(above_k) / above_n), above_k, above_n],
					"fix": "Practise streams just under this speed, and creep up with practice speed (Ctrl + wheel in the song list).", "score": (above_k - e) * 0.8, "tab": 2})
				break
		below_n += b.n
		below_k += b.k
	# things that hold at the same speed
	var sl_text := {
		"change": ["Colour changes cost you", "Notes right after a colour change go wrong %s of the time, %s at the same speed.", "Loop dk and kd pairs. The hand keeps alternating; only the finger changes."],
		"first": ["Bursts go wrong on their first note", "The first note of a burst goes wrong %s of the time, %s at the same speed.", "You're late getting in. Prepare the hand a beat ahead, and count into bursts."],
		"last": ["Bursts go wrong on their last note", "The last note of a burst goes wrong %s of the time, %s at the same speed.", "You're stopping early or rushing the end. Land the last note, then relax."],
		"free": ["The first note after a rest", "The first note after a break or a roll goes wrong %s of the time, %s at the same speed.", "Use the break to find the next note's colour before it arrives."],
		"after_slip": ["A hand slip makes you miss", "Right after you use the same hand twice, notes go wrong %s of the time, %s at the same speed.", "Slips set off misses here. When one happens, take the next note on whichever hand is free and carry on alternating."],
	}
	for key in sl_text:
		if not r.slices.has(key):
			continue
		var s: Dictionary = r.slices[key]
		if s.z >= Z_MIN and s.k >= 6 and s.k - s.e >= 3.0:
			out.append({"title": sl_text[key][0], "why": sl_text[key][1] % [_pct(float(s.k) / s.n), _pct(s.e / s.n)], "fix": sl_text[key][2], "score": s.k - s.e, "tab": 3})
	# one hand worse than the other
	for pair in [["hand_L", "hand_R", "left"], ["hand_R", "hand_L", "right"]]:
		if r.slices.has(pair[0]) and r.slices.has(pair[1]):
			var a: Dictionary = r.slices[pair[0]]
			var b: Dictionary = r.slices[pair[1]]
			if a.n >= 60 and b.n >= 60:
				var ra: float = float(a.k) / a.n
				var rb: float = float(b.k) / b.n
				var pool: float = float(a.k + b.k) / (a.n + b.n)
				var se: float = sqrt(maxf(pool * (1.0 - pool), 0.0001) * (1.0 / a.n + 1.0 / b.n))
				if (ra - rb) / se >= Z_MIN and a.k >= 6:
					out.append({"title": "Your %s hand misses more" % pair[2], "why": "Notes due on your %s go wrong %s of the time, on your other hand %s." % [pair[2], _pct(ra), _pct(rb)],
						"fix": "Run streams starting on that hand, and check the weak hand isn't dropping out when things get fast.", "score": a.k - rb * a.n, "tab": 3})
	# bursts starting on one hand (odd bursts flip the start)
	for pair in [["start_L", "start_R", "left"], ["start_R", "start_L", "right"]]:
		if r.slices.has(pair[0]) and r.slices.has(pair[1]):
			var a: Dictionary = r.slices[pair[0]]
			var b: Dictionary = r.slices[pair[1]]
			if a.n >= 60 and b.n >= 60:
				var ra: float = float(a.k) / a.n
				var rb: float = float(b.k) / b.n
				var pool: float = float(a.k + b.k) / (a.n + b.n)
				var se: float = sqrt(maxf(pool * (1.0 - pool), 0.0001) * (1.0 / a.n + 1.0 / b.n))
				if (ra - rb) / se >= Z_MIN and a.k >= 6:
					out.append({"title": "Bursts starting on the %s fall apart" % pair[2], "why": "Bursts that begin on your %s go wrong %s of the time, the others %s. Odd-length bursts flip your starting hand, so these keep coming." % [pair[2], _pct(ra), _pct(rb)],
						"fix": "Drill odd bursts (ddk, kdddk) so they begin on your %s." % pair[2], "score": a.k - rb * a.n, "tab": 3})
	# timing: uneven hands, and sliding behind in streams
	var hl: Dictionary = r.timing.hand.L
	var hr: Dictionary = r.timing.hand.R
	if r.alt and hl.n >= 80 and hr.n >= 80:
		var diff: float = hl.m - hr.m
		var se2: float = sqrt(sd(hl) ** 2 / hl.n + sd(hr) ** 2 / hr.n)
		if absf(diff) >= 3.0 and absf(diff) >= 3.0 * se2:
			out.append({"title": "Your hands gallop: %s is %.0f ms later" % ["left" if diff > 0 else "right", absf(diff)],
				"why": "Average hit: left %+.1f ms, right %+.1f ms. Alternating streams come out uneven (long-short) instead of even." % [hl.m, hr.m],
				"fix": "Play one-colour streams slowly and listen for even spacing, before adding kat.", "score": 2.0 + absf(diff) * 0.5, "tab": 3})
	var d0: Dictionary = r.depth[0].t
	var d_deep: Dictionary = r.depth[3].t
	if d0.n >= 40 and d_deep.n >= 60:
		var slide: float = d_deep.m - d0.m
		if slide >= 6.0 and slide >= 3.0 * sqrt(sd(d0) ** 2 / d0.n + sd(d_deep) ** 2 / d_deep.n):
			out.append({"title": "You slide behind in streams", "why": "By notes 9–16 of a stream your hits are %.0f ms later than on its first note (%+.1f vs %+.1f ms)." % [slide, d_deep.m, d0.m],
				"fix": "A tempo problem more than stamina: shorter strokes, and practise streams just under this speed.", "score": 2.0 + slide * 0.3, "tab": 3})
	out.sort_custom(func(a, b): return a.score > b.score)
	return out
