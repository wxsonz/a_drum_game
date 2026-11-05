class_name TkcToTja
extends RefCounted
## Writes .tkc charts as a TJA file (game/CHART_FORMAT.md section 8): one `.tkc` is one COURSE
## block, several `.tkc` of one song are one `.tja` with a block per kind.
##
##   var r := TkcToTja.song([doc_a, doc_b])      # {ok, text, why, warnings}
##   TkcToTja.save([doc], "/lib/Song/my Oni.tja")   # "" or why not
##
## Exact: every bar is written on the smallest grid that holds its notes and its timing lines
## (tempo, scroll, gogo, barline), so the core's times from the `.tja` are the `.tkc`'s times.
## An eased `scroll` (4b) cannot travel as a curve: it is written as the `#SCROLL` every note
## and every bar start inside the span flies at (the model's own speeds, shortest round-trip
## digits), so the core plays the same per-note speeds.
## The things a TJA cannot say are refused, not lost: a note exactly at a roll's or balloon's
## end (one cell holds one token), a bar that needs more than 65536 cells, a title with `//`.
## What is after the last bar (a `scroll` or `tempo` line with no note there) is not written:
## the reader makes no measure for it, so it would change nothing but the measure count.

const MAX_CELLS := 65536  ## a measure the core reads (core/chart: a measure's token cap)
const CHARS := ["1", "2", "3", "4", "5", "6", "7"]  ## kind -> TJA note character
const END_CHAR := "8"  ## ends a roll or a balloon


## The whole `.tja`: a header and one COURSE block per doc, in the order given.
static func song(docs: Array) -> Dictionary:
	if docs.is_empty():
		return _no("no chart to write")
	var first: TkcDoc = docs[0]
	var why := first.validate()
	if why != "":
		return _no(why)
	var kinds := {}
	var blocks := PackedStringArray()
	var warnings: Array = []
	for d in docs:
		var doc: TkcDoc = d
		if doc != first:
			why = doc.validate()
			if why != "":
				return _no(why)
			why = _same_song(first, doc)
			if why != "":
				return _no(why)
		if kinds.has(doc.kind):
			return _no("two charts of kind %s: %s, %s" % [doc.kind, kinds[doc.kind], doc.name])
		kinds[doc.kind] = doc.name
		var b := _block(doc, warnings)
		if b.failed:
			return _no(b.why)
		blocks.append(b.text)
	var head := _header(first, warnings)
	return {"ok": true, "text": head + "\n" + "\n".join(blocks), "why": "", "warnings": warnings}


## One `.tkc` as a `.tja` of its own (a header and its one COURSE block).
static func text(d: TkcDoc) -> Dictionary:
	return song([d])


## Writes `docs` as one `.tja` at `path`. "" or why not.
static func save(docs: Array, path: String) -> String:
	var r := song(docs)
	if not r.ok:
		return r.why
	return _write(path, r.text)


## Writes one `.tkc` as a `.tja` at `path`. "" or why not.
static func save_one(d: TkcDoc, path: String) -> String:
	return save([d], path)


static func _write(path: String, text: String) -> String:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "cannot write %s (error %d)" % [path, FileAccess.get_open_error()]
	f.store_string(text)
	f.close()
	return ""


static func _no(why: String) -> Dictionary:
	return {"ok": false, "text": "", "why": why, "warnings": []}


# ---------- the header ----------

static func _header(d: TkcDoc, warnings: Array) -> String:
	var out := PackedStringArray()
	out.append("// " + d.title + " (made by the taiko chart maker)")
	out.append("TITLE:" + d.title)
	if d.artist != null and d.artist != "":
		out.append("SUBTITLE:--" + d.artist)
	out.append("WAVE:" + d.audio.get_file())
	out.append("BPM:" + TkcDoc.fmt_decimal(d.tempos[0].bpm))
	out.append("OFFSET:" + _sec(_offset_s(d)))
	if d.preview != null and d.rate > 0:
		out.append("DEMOSTART:" + _sec(float(d.preview) / float(d.rate)))
	return "\n".join(out)


## The two docs name the same song: a `.tja` has one audio, one offset and one title.
static func _same_song(a: TkcDoc, b: TkcDoc) -> String:
	for key in ["title", "artist", "audio", "audio_sha256", "rate", "offset"]:
		if a.get(key) == b.get(key):
			continue
		return "%s and %s are not one song: their %s differs" % [a.name, b.name, key.replace("_", "-")]
	return ""


# ---------- one COURSE block ----------

static func _block(d: TkcDoc, warnings: Array) -> Dictionary:
	for key in [d.title, d.artist, d.name, d.audio, d.creator]:
		if key is String and (key as String).contains("//"):
			return {"failed": true, "text": "", "why": "%s contains //, which a TJA line cuts" % key}
	if d.audio.contains("/") or d.audio.contains("\\"):
		warnings.append("%s: the audio %s is written as %s (a TJA names a file beside it)" %
			[d.name, d.audio, d.audio.get_file()])
	var last := d.last_bar()
	var notes := d.expanded()
	var ev := _events(d, notes, last, warnings)
	var out := PackedStringArray()
	out.append("COURSE:" + str(TkcDoc.KINDS.find(d.kind)))
	out.append("LEVEL:" + str(d.level))
	var balloons: Array = []
	for n in notes:
		if n.kind == TkcCheck.KIND_BALLOON:
			balloons.append(str(n.hits))
	if not balloons.is_empty():
		out.append("BALLOON:" + ",".join(balloons))
	out.append("#START")
	for bar in range(1, last + 1):
		var b := _bar(d, bar, notes, ev, warnings)
		if b.failed:
			return b
		out.append(b.text)
	out.append("#END")
	return {"failed": false, "text": "\n".join(out), "why": ""}


## The timing lines by bar: bar -> [{pos, text}] (a tempo at 1:0 is the header's BPM).
## An eased `scroll` (CHART_FORMAT 4b) is written as the steps the reader can hold: the line
## itself, then a `#SCROLL` at every bar start and every note inside its span, each the speed
## the model gives that position (`TkcDoc.scroll_at`, the arithmetic `compile` plays).
static func _events(d: TkcDoc, notes: Array, last: int, warnings: Array) -> Dictionary:
	var ev := {}
	var late := 0
	for i in range(1, d.tempos.size()):
		late += _event(ev, d.tempos[i].pos, "#BPMCHANGE " + TkcDoc.fmt_decimal(d.tempos[i].bpm), last)
	for m in d.meters:
		late += _event(ev, Vector4i(m.bar, 0, 0, 1), "#MEASURE %d/%d" % [m.num, m.den], last)
	for i in d.scrolls.size():
		var s: Dictionary = d.scrolls[i]
		late += _event(ev, s.pos, "#SCROLL " + TkcDoc.fmt_decimal(s.x), last)
		if not s.has("curve") or i + 1 >= d.scrolls.size():
			continue  ## no later line: not a span (TkcCheck refuses it at read time)
		var nxt: Vector4i = d.scrolls[i + 1].pos
		var b: int = s.pos.x + 1  ## the bar starts after the span's first line
		while b <= last and TkcPos.cmp(Vector4i(b, 0, 0, 1), nxt) < 0:
			late += _event(ev, Vector4i(b, 0, 0, 1),
				"#SCROLL " + _speed_text(d.scroll_at(Vector4i(b, 0, 0, 1))), last)
			b += 1
		for n in notes:
			var p: Vector4i = n.pos
			if TkcPos.cmp(p, s.pos) <= 0 or TkcPos.cmp(p, nxt) >= 0:
				continue
			if p.y == 0 and p.z == 0:
				continue  ## a bar start: the bar's own #SCROLL above carries it
			var x := d.scroll_at(p)
			if x == s.x:
				continue  ## the span's first line already holds this speed
			late += _event(ev, p, "#SCROLL " + _speed_text(x), last)
	for g in d.gogos:
		late += _event(ev, g.from, "#GOGOSTART", last)
		late += _event(ev, g.to, "#GOGOEND", last)
	var on := true
	var next := 0
	for bar in range(1, last + 1):
		var moved := false
		while next < d.barlines.size() and d.barlines[next].pos.x <= bar:
			if d.barlines[next].on != on:
				on = d.barlines[next].on
				moved = true
			next += 1
		if moved:
			_event(ev, Vector4i(bar, 0, 0, 1), "#BARLINEON" if on else "#BARLINEOFF", last)
	if late > 0:
		warnings.append("%s: %d timing lines after bar %d are not written" % [d.name, late, last])
	return ev


static func _event(ev: Dictionary, pos: Vector4i, text: String, last: int) -> int:
	if pos.x > last:
		return 1
	if not ev.has(pos.x):
		ev[pos.x] = []
	ev[pos.x].append({"pos": pos, "text": text})
	return 0


## One bar's text: its cells, with each timing line on its own line at its cell.
static func _bar(d: TkcDoc, bar: int, notes: Array, ev: Dictionary, warnings: Array) -> Dictionary:
	var num := d.beats_in(bar)
	var cells := {}  ## "beat+num/den" -> {ch: String, cmds: PackedStringArray}
	for n in notes:
		if n.pos.x == bar:
			var a := _slot(cells, n.pos)
			if a.ch != "":
				return _bad("bar %d: %s is a note and the end of a roll; a TJA cell holds one "
					% [bar, TkcPos.text(n.pos)] + "note")
			a.ch = CHARS[n.kind]
		if n.kind >= TkcCheck.KIND_ROLL and n.end.x == bar:
			var s := _slot(cells, n.end)
			if s.ch != "":
				return _bad("bar %d: %s is the end of a roll and a note; a TJA cell holds one "
					% [bar, TkcPos.text(n.end)] + "note")
			s.ch = END_CHAR
	if ev.has(bar):
		for e in ev[bar]:
			_slot(cells, e.pos).cmds.append(e.text)
	var cells_per_beat := 1
	for key in cells:
		cells_per_beat = _lcm(cells_per_beat, int(cells[key].den))
	var n_cells := num * cells_per_beat
	if n_cells > MAX_CELLS:
		return _bad("bar %d needs %d cells (a measure holds %d)" % [bar, n_cells, MAX_CELLS])
	var chars := PackedStringArray()
	chars.resize(n_cells)
	chars.fill("0")
	var at := {}
	for key in cells:
		var c: Dictionary = cells[key]
		var i: int = c.beat * cells_per_beat + c.num * cells_per_beat / c.den
		if c.ch != "":
			if chars[i] != "0":
				return _bad("bar %d: two notes share a cell at %s" % [bar, key])
			chars[i] = c.ch
		if c.cmds.size() > 0:
			if not at.has(i):
				at[i] = PackedStringArray()
			at[i].append_array(c.cmds)
	var out := PackedStringArray()
	var line := ""
	for i in n_cells:
		if at.has(i):
			if line != "":
				out.append(line)
				line = ""
			for t in at[i]:
				out.append(t)
			at.erase(i)
		line += chars[i]
	out.append(line + ",")
	return {"failed": false, "text": "\n".join(out), "why": ""}


## The cell at a position: its character, its timing lines, and its beat fraction.
static func _slot(cells: Dictionary, pos: Vector4i) -> Dictionary:
	var key := "%d+%d/%d" % [pos.y, pos.z, pos.w]
	if not cells.has(key):
		cells[key] = {"ch": "", "cmds": PackedStringArray(), "beat": pos.y, "num": pos.z, "den": pos.w}
	return cells[key]


static func _bad(why: String) -> Dictionary:
	return {"failed": true, "text": "", "why": why}


## A speed the core's exact decimal reader takes back bit for bit: the double's decimal
## expansion to 25 places (at every speed the file allows that is 17 significant digits
## and more), its trailing zeros gone. The model's own arithmetic decides the bits; the
## digits only have to carry them exactly.
static func _speed_text(x: float) -> String:
	var s := "%.25f" % x
	if s.contains("."):
		s = s.rstrip("0")
		if s.ends_with("."):
			s += "0"
	return s


static func _lcm(a: int, b: int) -> int:
	var x := a
	var y := b
	while y != 0:
		var t := x % y
		x = y
		y = t
	return a / maxi(x, 1) * b


## Bar 1 in the audio, in seconds: the core's .tkc `offset_s`, in its order of arithmetic.
static func _offset_s(d: TkcDoc) -> float:
	return 0.0 - float(d.offset) / float(d.rate)


## A time in seconds as a TJA OFFSET / DEMOSTART reads it: plain decimal, 9 places at most.
static func _sec(x: float) -> String:
	var s := "%.9f" % x
	if s.contains("."):
		s = s.rstrip("0").rstrip(".")
	if s == "-0" or s == "":
		s = "0"
	return s
