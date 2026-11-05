class_name TkcOps
extends RefCounted
## The doc's primitive changes. `apply(doc, op)` makes one change and answers
## {why, inv}: why "" and `inv`, the change that undoes it; or why with the reason the change
## was refused (the doc is then untouched). A refused change never leaves the doc invalid: a
## valid doc stays valid after every change that is accepted (TkcEdit builds the maker's
## commands, with undo and redo, out of these).
##
## A change is a Dictionary with `k` (what it changes) and:
##   note     pos, note (a TkcDoc.note, or null: remove the note at pos)
##   tempo    pos, v (BPM, or null: remove)
##   scroll   pos, v (X, or null: remove), curve (null: a step; [X1, Y1, X2, Y2]: eased; left out:
##            a line that is there keeps its curve, a new one is a step)
##   gogo     from, to (a position, or null: remove the range starting at from)
##   barline  bar, on (bool, or null: remove the line)
##   end      bar (the `end BAR` line: a bar, or null: remove)
##   meter    bar, v (Vector2i(num, den), or null)
##   section  from, v ({label, to}, or null)          (from, to: bars)
##   pattern  name, v (null: remove; refused while it is used; else the pattern's body: the short
##            form {grid, cells}, or a block {notes} (TkcBlock's notes; `grid` 0), and the answer's
##            `v` is always {grid, cells, notes} in full), at (index; a new pattern only)
##   rename   old, new                                use  name, pos, on (bool)
##   header   key, v (see TkcDoc.header_why; never the id)       extras  v ([[key, value]...])
## Lists stay sorted and every position inside the bars' meters; notes stay apart (no two at
## one position, none inside a roll or balloon, patterns' notes included).

static func apply(d: TkcDoc, op: Dictionary) -> Dictionary:
	match op.k:
		"note":
			return _note(d, op)
		"tempo":
			return _line(d, d.tempos, "bpm", op, "tempo", TkcCheck.TEMPO_CAP)
		"scroll":
			return _scroll(d, op)
		"gogo":
			return _gogo(d, op)
		"barline":
			return _barline(d, op)
		"end":
			return _end(d, op)
		"meter":
			return _meter(d, op)
		"section":
			return _section(d, op)
		"pattern":
			return _pattern(d, op)
		"rename":
			return _rename(d, op)
		"use":
			return _use(d, op)
		"header":
			return _header(d, op)
		"extras":
			return _extras(d, op)
	return _no("unknown change '%s'" % str(op.k))


static func _no(why: String) -> Dictionary:
	return {"why": why}


static func _ok(inv: Dictionary) -> Dictionary:
	return {"why": "", "inv": inv}


# ---------- notes ----------

static func _note(d: TkcDoc, op: Dictionary) -> Dictionary:
	var p: Vector4i = op.pos
	var nn = op.note
	var i := TkcPos.lower_bound(d.notes, "pos", p)
	var have: bool = i < d.notes.size() and TkcPos.cmp(d.notes[i].pos, p) == 0
	var old = d.notes[i] if have else null
	if nn == null:
		if not have:
			return _no(_missing_note(d, p))
		d.notes.remove_at(i)
		d._touch(false)
		return _ok({"k": "note", "pos": p, "note": old})
	if nn.pos != p:
		return _no("the note is not at %s" % TkcPos.text(p))
	var why := note_why(d, nn, have, i)
	if why != "":
		return _no(why)
	var copy: Dictionary = nn.duplicate()
	if have:
		d.notes[i] = copy
	else:
		d.notes.insert(i, copy)
	d._touch(false)
	return _ok({"k": "note", "pos": p, "note": old})


static func _missing_note(d: TkcDoc, p: Vector4i) -> String:
	d._ensure_xp()
	var j := TkcPos.lower_bound(d._xp, "pos", p)
	if j < d._xp.size() and TkcPos.cmp(d._xp[j].pos, p) == 0:
		return "the note at %s comes from pattern %s (used at %s): change the pattern or unuse it" % [
			TkcPos.text(p), d._xp[j].src, TkcPos.text(d._xp[j].at)]
	return "there is no note at %s" % TkcPos.text(p)


## Why `n` cannot be the explicit note at its position, or "". `replacing`: a note is there
## already (index i of the sorted notes) and `n` takes its place.
static func note_why(d: TkcDoc, n: Dictionary, replacing: bool, i: int) -> String:
	var why := d._note_shape_why(n)
	if why != "":
		return why
	d._ensure_xp()
	if d.notes.size() + (0 if replacing else 1) + d._xp.size() > TkcCheck.NOTE_CAP:
		return "the chart has the most notes it may (%d)" % TkcCheck.NOTE_CAP
	var p: Vector4i = n.pos
	why = _spot_why(d, p, i)
	if why != "":
		return why
	if n.kind >= 4:  # a roll or balloon: nothing may start inside it
		var k := i + 1 if replacing else i
		if k < d.notes.size() and TkcPos.cmp(d.notes[k].pos, n.end) < 0:
			return "the roll at %s would cover the note at %s" % [TkcPos.text(p), TkcPos.text(d.notes[k].pos)]
		var j := TkcPos.upper_bound(d._xp, "pos", p)
		if j < d._xp.size() and TkcPos.cmp(d._xp[j].pos, n.end) < 0:
			return "the roll at %s would cover a note of pattern %s at %s" % [
				TkcPos.text(p), d._xp[j].src, TkcPos.text(d._xp[j].pos)]
	return ""


## Whether a note may start at `p`: no pattern note there, not inside a roll. `i` is the
## first explicit index not before p. (An explicit note at p itself is the caller's affair.)
static func _spot_why(d: TkcDoc, p: Vector4i, i: int) -> String:
	var j := TkcPos.lower_bound(d._xp, "pos", p)
	if j < d._xp.size() and TkcPos.cmp(d._xp[j].pos, p) == 0:
		return "pattern %s (used at %s) already has a note at %s" % [
			d._xp[j].src, TkcPos.text(d._xp[j].at), TkcPos.text(p)]
	if j > 0 and d._xp[j - 1].kind >= 4 and TkcPos.cmp(d._xp[j - 1].end, p) > 0:
		return "%s is inside the roll or balloon of pattern %s (used at %s) at %s" % [
			TkcPos.text(p), d._xp[j - 1].src, TkcPos.text(d._xp[j - 1].at), TkcPos.text(d._xp[j - 1].pos)]
	if i > 0:
		var prev: Dictionary = d.notes[i - 1]
		if prev.kind >= 4 and TkcPos.cmp(prev.end, p) > 0:
			return "%s is inside the roll or balloon at %s" % [TkcPos.text(p), TkcPos.text(prev.pos)]
	return ""


# ---------- tempo and scroll ----------

static func _line(d: TkcDoc, list: Array, vkey: String, op: Dictionary, what: String, cap: int) -> Dictionary:
	var p: Vector4i = op.pos
	var v = op.v
	var i := TkcPos.lower_bound(list, "pos", p)
	var have: bool = i < list.size() and TkcPos.cmp(list[i].pos, p) == 0
	if v == null:
		if not have:
			return _no("there is no %s line at %s" % [what, TkcPos.text(p)])
		if what == "tempo" and p == TkcPos.START:
			return _no("the chart needs a tempo at 1:0")
		var old: float = list[i][vkey]
		list.remove_at(i)
		d._touch()
		return _ok({"k": op.k, "pos": p, "v": old})
	var why := d._pos_why(p, what)
	if why == "":
		why = TkcDoc.decimal_why(float(v), what)
	if why != "":
		return _no(why)
	if not have and list.size() >= cap:
		return _no("a chart may have %d %s lines" % [cap, what])
	var item := {"pos": p, vkey: TkcDoc.norm_decimal(float(v))}
	var was = list[i][vkey] if have else null
	if have:
		list[i] = item
	else:
		list.insert(i, item)
	d._touch()
	return _ok({"k": op.k, "pos": p, "v": was})


## A scroll line: its speed and its curve. The last line may not be eased (nothing to run to).
static func _scroll(d: TkcDoc, op: Dictionary) -> Dictionary:
	var p: Vector4i = op.pos
	var list: Array = d.scrolls
	var i := TkcPos.lower_bound(list, "pos", p)
	var have: bool = i < list.size() and TkcPos.cmp(list[i].pos, p) == 0
	var old = list[i].duplicate(true) if have else null
	if op.v == null:
		if not have:
			return _no("there is no scroll line at %s" % TkcPos.text(p))
		list.remove_at(i)
		var why0 := _eased_last_why(d)
		if why0 != "":
			list.insert(i, old)
			return _no(why0)
		d._touch()
		return _ok({"k": "scroll", "pos": p, "v": old.x, "curve": old.get("curve")})
	var why := d._pos_why(p, "scroll")
	if why == "":
		why = TkcDoc.decimal_why(float(op.v), "scroll")
	var curve = op.curve if op.has("curve") else (old.get("curve") if have else null)
	if why == "" and curve != null:
		why = TkcDoc.curve_why(TkcDoc.norm_curve(curve) if curve is Array and curve.size() == 4 else curve)
	if why != "":
		return _no(why)
	if not have and list.size() >= TkcCheck.SCROLL_CAP:
		return _no("a chart may have %d scroll lines" % TkcCheck.SCROLL_CAP)
	var item := {"pos": p, "x": TkcDoc.norm_decimal(float(op.v))}
	if curve != null:
		item.curve = TkcDoc.norm_curve(curve)
	if have:
		list[i] = item
	else:
		list.insert(i, item)
	var why2 := _eased_last_why(d)
	if why2 != "":
		if have:
			list[i] = old
		else:
			list.remove_at(i)
		return _no(why2)
	d._touch()
	return _ok({"k": "scroll", "pos": p, "v": old.x if have else null, "curve": old.get("curve") if have else null})


static func _eased_last_why(d: TkcDoc) -> String:
	if d.scrolls.is_empty() or not d.scrolls[d.scrolls.size() - 1].has("curve"):
		return ""
	return "the eased scroll at %s needs a later scroll line to run to: make it a step, or add a key after it" % \
		TkcPos.text(d.scrolls[d.scrolls.size() - 1].pos)


static func _gogo(d: TkcDoc, op: Dictionary) -> Dictionary:
	var f: Vector4i = op.from
	var i := TkcPos.lower_bound(d.gogos, "from", f)
	var have: bool = i < d.gogos.size() and TkcPos.cmp(d.gogos[i].from, f) == 0
	if op.to == null:
		if not have:
			return _no("there is no gogo starting at %s" % TkcPos.text(f))
		var old: Vector4i = d.gogos[i].to
		d.gogos.remove_at(i)
		d._touch()
		return _ok({"k": "gogo", "from": f, "to": old})
	var t: Vector4i = op.to
	var why := d._pos_why(f, "gogo start")
	if why == "":
		why = d._pos_why(t, "gogo end")
	if why == "" and TkcPos.cmp(t, f) <= 0:
		why = "a gogo must end after it starts"
	if why == "" and i > 0 and TkcPos.cmp(d.gogos[i - 1].to, f) > 0:
		why = "the gogo would overlap the one at %s" % TkcPos.text(d.gogos[i - 1].from)
	var k := i + 1 if have else i
	if why == "" and k < d.gogos.size() and TkcPos.cmp(d.gogos[k].from, t) < 0:
		why = "the gogo would overlap the one at %s" % TkcPos.text(d.gogos[k].from)
	if why == "" and not have and d.gogos.size() >= TkcCheck.GOGO_CAP:
		why = "a chart may have %d gogo lines" % TkcCheck.GOGO_CAP
	if why != "":
		return _no(why)
	var was = d.gogos[i].to if have else null
	var item := {"from": f, "to": t}
	if have:
		d.gogos[i] = item
	else:
		d.gogos.insert(i, item)
	d._touch()
	return _ok({"k": "gogo", "from": f, "to": was})


static func _barline(d: TkcDoc, op: Dictionary) -> Dictionary:
	var bar: int = op.bar
	var p := Vector4i(bar, 0, 0, 1)
	var i := TkcPos.lower_bound(d.barlines, "pos", p)
	var have: bool = i < d.barlines.size() and d.barlines[i].pos == p
	if op.on == null:
		if not have:
			return _no("there is no barline line at bar %d" % bar)
		var old: bool = d.barlines[i].on
		d.barlines.remove_at(i)
		d._touch(false)
		return _ok({"k": "barline", "bar": bar, "on": old})
	if bar < 1 or bar >= TkcPos.BAR_CAP:
		return _no("bars run from 1 to %d" % (TkcPos.BAR_CAP - 1))
	if not have and d.barlines.size() >= TkcCheck.BARLINE_CAP:
		return _no("a chart may have %d barline lines" % TkcCheck.BARLINE_CAP)
	var was = d.barlines[i].on if have else null
	var item := {"pos": p, "on": bool(op.on)}
	if have:
		d.barlines[i] = item
	else:
		d.barlines.insert(i, item)
	d._touch(false)
	return _ok({"k": "barline", "bar": bar, "on": was})


static func _end(d: TkcDoc, op: Dictionary) -> Dictionary:
	var was = d.end_bar
	var bar = op.bar
	if bar == null:
		if was == null:
			return _no("the chart has no end line")
	elif not bar is int or bar < 1 or bar >= TkcPos.BAR_CAP:
		return _no("the end is a bar from 1 to %d" % (TkcPos.BAR_CAP - 1))
	d.end_bar = bar
	d._touch(false)
	return _ok({"k": "end", "bar": was})


# ---------- meters ----------

static func _meter(d: TkcDoc, op: Dictionary) -> Dictionary:
	var bar: int = op.bar
	var v = op.v
	var i := -1
	for k in d.meters.size():
		if d.meters[k].bar >= bar:
			i = k
			break
	var have: bool = i >= 0 and d.meters[i].bar == bar
	if v == null:
		if not have:
			return _no("there is no meter line at bar %d" % bar)
	else:
		if bar < 1 or bar >= TkcPos.BAR_CAP:
			return _no("bars run from 1 to %d" % (TkcPos.BAR_CAP - 1))
		var mv: Vector2i = v
		if mv.x < 1 or mv.y < 1 or mv.x > TkcCheck.METER_MAX or mv.y > TkcCheck.METER_MAX:
			return _no("a meter is NUM/DEN with both from 1 to %d" % TkcCheck.METER_MAX)
		if not have and d.meters.size() >= TkcPos.BAR_CAP - 1:
			return _no("a chart may have %d meter lines" % (TkcPos.BAR_CAP - 1))
	var saved := d.meters.duplicate(true)
	var was = null
	if have:
		was = Vector2i(d.meters[i].num, d.meters[i].den)
	if v == null:
		d.meters.remove_at(i)
	elif have:
		d.meters[i] = {"bar": bar, "num": v.x, "den": v.y}
	else:
		d.meters.insert(d.meters.size() if i < 0 else i, {"bar": bar, "num": v.x, "den": v.y})
	d._beats = PackedInt32Array()
	d._xp_ok = false
	var why := d.structure_why()  # every position, every pattern's cells, against the new bars
	if why != "":
		d.meters = saved
		d._beats = PackedInt32Array()
		d._xp_ok = false
		return _no(why)
	d._touch()
	return _ok({"k": "meter", "bar": bar, "v": was})


# ---------- sections ----------

static func _section(d: TkcDoc, op: Dictionary) -> Dictionary:
	var f: int = op.from
	var i := 0
	while i < d.sections.size() and d.sections[i].from < f:
		i += 1
	var have: bool = i < d.sections.size() and d.sections[i].from == f
	if op.v == null:
		if not have:
			return _no("there is no section starting at bar %d" % f)
		var old: Dictionary = d.sections[i]
		d.sections.remove_at(i)
		d._touch(false)
		return _ok({"k": "section", "from": f, "v": {"label": old.label, "to": old.to}})
	var label: String = op.v.label
	var t: int = op.v.to
	var why := ""
	if label == "" or TkcDoc.word_form(label) == null:
		why = "a section's label is a non-empty word or quoted text"
	elif f < 1 or t < f or t >= TkcPos.BAR_CAP:
		why = "a section is bars from 1 to %d, first before last" % (TkcPos.BAR_CAP - 1)
	elif i > 0 and d.sections[i - 1].to >= f:
		why = "the section would overlap '%s'" % d.sections[i - 1].label
	var k := i + 1 if have else i
	if why == "" and k < d.sections.size() and d.sections[k].from <= t:
		why = "the section would overlap '%s'" % d.sections[k].label
	if why == "" and not have and d.sections.size() >= TkcCheck.SECTION_CAP:
		why = "a chart may have %d sections" % TkcCheck.SECTION_CAP
	if why != "":
		return _no(why)
	var was = null
	if have:
		was = {"label": d.sections[i].label, "to": d.sections[i].to}
	var item := {"label": label, "from": f, "to": t}
	if have:
		d.sections[i] = item
	else:
		d.sections.insert(i, item)
	d._touch(false)
	return _ok({"k": "section", "from": f, "v": was})


# ---------- patterns ----------

static func _cells_why(grid: int, cells: String) -> String:
	if not grid in TkcPos.SNAPS:
		return "a pattern's grid is 1/N with N one of 1 2 3 4 6 8 12 16"
	if cells == "" or not TkcDoc._cells_ok(cells):
		return "a pattern has cells d k D K . (at least one)"
	return ""


static func _cell_total(d: TkcDoc) -> int:
	var n := 0
	for p in d.patterns:
		n += TkcDoc.pattern_lines(p)
	return n


## A pattern body as a change gives it, made whole: {grid, cells, notes}, or {why}.
static func _body(v: Dictionary) -> Dictionary:
	var grid := int(v.get("grid", 0))
	if grid != 0:
		var cells: String = v.get("cells", "")
		var why := _cells_why(grid, cells)
		if why != "":
			return {"why": why}
		return {"grid": grid, "cells": cells, "notes": TkcBlock.from_cells(grid, cells)}
	var notes := TkcBlock.sorted(v.get("notes", []))
	if notes.is_empty():
		return {"why": "a pattern needs at least one note"}
	var why2 := TkcBlock.notes_why(notes)
	if why2 != "":
		return {"why": why2}
	return {"grid": 0, "cells": "", "notes": notes}


static func _lines_of(body: Dictionary) -> int:
	return body.cells.length() if body.grid != 0 else body.notes.size()


static func _body_of(p: Dictionary) -> Dictionary:
	return {"grid": p.grid, "cells": p.cells, "notes": p.notes.duplicate(true)}


static func _pattern(d: TkcDoc, op: Dictionary) -> Dictionary:
	var pname: String = op.name
	var idx := d._pattern_index(pname)
	if op.v == null:
		if idx < 0:
			return _no("no pattern is named '%s'" % pname)
		var p: Dictionary = d.patterns[idx]
		if not p.uses.is_empty():
			return _no("pattern %s is used %d times: unuse it first" % [pname, p.uses.size()])
		d.patterns.remove_at(idx)
		d._touch(false)
		return _ok({"k": "pattern", "name": pname, "v": _body_of(p), "at": idx})
	var body := _body(op.v)
	var why: String = body.get("why", "")
	if why == "" and TkcDoc.word_form(pname) == null:
		why = "the pattern's name cannot be written"
	if why != "":
		return _no(why)
	if idx < 0:
		if d.patterns.size() >= TkcCheck.PATTERN_CAP:
			return _no("a chart may have %d patterns" % TkcCheck.PATTERN_CAP)
		if _cell_total(d) + _lines_of(body) > TkcCheck.CELL_CAP:
			return _no("the patterns may have %d cells and note lines in all" % TkcCheck.CELL_CAP)
		var at := clampi(int(op.get("at", d.patterns.size())), 0, d.patterns.size())
		d.patterns.insert(at, TkcDoc.make_pattern(pname, body.grid, body.cells, body.notes))
		d._touch(false)
		return _ok({"k": "pattern", "name": pname, "v": null})
	var p2: Dictionary = d.patterns[idx]
	if _cell_total(d) - TkcDoc.pattern_lines(p2) + _lines_of(body) > TkcCheck.CELL_CAP:
		return _no("the patterns may have %d cells and note lines in all" % TkcCheck.CELL_CAP)
	var old := _body_of(p2)
	if TkcDoc._same(old, body):
		return _ok({"k": "pattern", "name": pname, "v": old})
	p2.grid = body.grid
	p2.cells = body.cells
	p2.notes = body.notes
	if not p2.uses.is_empty():  # its uses follow: every one of them must still fit
		d._xp_ok = false
		why = d.structure_why()
		if why != "":
			p2.grid = old.grid
			p2.cells = old.cells
			p2.notes = old.notes
			d._xp_ok = false
			return _no("pattern %s would not fit where it is used: %s" % [pname, why])
	d._touch(false)
	return _ok({"k": "pattern", "name": pname, "v": old})


static func _rename(d: TkcDoc, op: Dictionary) -> Dictionary:
	var a: String = op.old
	var b: String = op.new
	var i := d._pattern_index(a)
	if i < 0:
		return _no("no pattern is named '%s'" % a)
	if TkcDoc.word_form(b) == null:
		return _no("the name cannot be written")
	if a != b and d._pattern_index(b) >= 0:
		return _no("a pattern is named '%s' already" % b)
	d.patterns[i].name = b
	d._xp_ok = false
	d._touch(false)
	return _ok({"k": "rename", "old": b, "new": a})


# ---------- uses ----------

static func _use_index(uses: Array, at: Vector4i) -> int:
	var lo := 0
	var hi := uses.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if TkcPos.cmp(uses[mid], at) < 0:
			lo = mid + 1
		else:
			hi = mid
	return lo


static func _use(d: TkcDoc, op: Dictionary) -> Dictionary:
	var pi := d._pattern_index(op.name)
	if pi < 0:
		return _no("no pattern is named '%s'" % op.name)
	var p: Dictionary = d.patterns[pi]
	var at: Vector4i = op.pos
	var k := _use_index(p.uses, at)
	var have: bool = k < p.uses.size() and p.uses[k] == at
	var inv := {"k": "use", "name": op.name, "pos": at, "on": not op.on}
	var temp: Array = []
	var err := TkcCheck.Err.new()
	err.lines = false
	if not op.on:
		if not have:
			return _no("pattern %s is not used at %s" % [op.name, TkcPos.text(at)])
		p.uses.remove_at(k)
		TkcCheck.expand_use(p, at, d.beats_table(), temp, 0, err)
		_forget(d, temp, p.name, at)
		d._touch(false)
		return _ok(inv)
	if have:
		return _no("pattern %s is used at %s already" % [op.name, TkcPos.text(at)])
	var why := d._pos_why(at, "use")
	if why != "":
		return _no(why)
	var total := 0
	for q in d.patterns:
		total += q.uses.size()
	if total >= TkcCheck.USE_CAP:
		return _no("a chart may have %d uses" % TkcCheck.USE_CAP)
	if not TkcCheck.expand_use(p, at, d.beats_table(), temp, 0, err):
		return _no("pattern %s used at %s runs past bar %d" % [op.name, TkcPos.text(at), TkcPos.BAR_CAP - 1]
			if err.text.contains("measures") else err.text)
	d._ensure_xp()
	if d.notes.size() + d._xp.size() + temp.size() > TkcCheck.NOTE_CAP:
		return _no("the chart has the most notes it may (%d)" % TkcCheck.NOTE_CAP)
	why = fit_why(d, temp, "pattern %s used at %s" % [op.name, TkcPos.text(at)])
	if why != "":
		return _no(why)
	p.uses.insert(k, at)
	for n in temp:
		d._xp.insert(TkcPos.upper_bound(d._xp, "pos", n.pos), n)
	d._touch(false)
	return _ok(inv)


## Why the notes `temp` (a use's, each {pos, kind, end, hits}) cannot join the chart's written
## and pattern notes, or "": two on one spot, one inside a roll or balloon, or a roll or balloon
## over a note (a note exactly at a roll's end is fine). `who` starts the message.
static func fit_why(d: TkcDoc, temp: Array, who: String) -> String:
	d._ensure_xp()
	var cand := temp.duplicate()
	TkcPos.sort_by(cand, "pos")
	for i in cand.size():
		var n: Dictionary = cand[i]
		var at := TkcPos.text(n.pos)
		if i > 0:  # against its own notes first
			var m: Dictionary = cand[i - 1]
			if TkcPos.cmp(m.pos, n.pos) == 0:
				return "%s: two of its notes land on %s" % [who, at]
			if m.kind >= 4 and TkcPos.cmp(n.pos, m.end) < 0:
				return "%s: its roll or balloon at %s covers its own note at %s" % [
					who, TkcPos.text(m.pos), at]
		var why := _lands_why(d.notes, n, "the note written at", who)
		if why == "":
			why = _lands_why(d._xp, n, "a note of a pattern at", who)
		if why != "":
			return why
	return ""


## `list` (sorted by pos: the written notes, or the pattern notes) against one note `n`.
static func _lands_why(list: Array, n: Dictionary, what: String, who: String) -> String:
	var at := TkcPos.text(n.pos)
	var i := TkcPos.lower_bound(list, "pos", n.pos)
	if i < list.size() and TkcPos.cmp(list[i].pos, n.pos) == 0:
		return "%s: its note at %s would land on %s %s%s" % [who, at, what, at, _src(list[i])]
	if i > 0 and list[i - 1].kind >= 4 and TkcPos.cmp(list[i - 1].end, n.pos) > 0:
		return "%s: its note at %s would be inside the roll or balloon at %s%s" % [
			who, at, TkcPos.text(list[i - 1].pos), _src(list[i - 1])]
	if n.kind >= 4:
		var j := TkcPos.upper_bound(list, "pos", n.pos)
		if j < list.size() and TkcPos.cmp(list[j].pos, n.end) < 0:
			return "%s: its roll or balloon at %s would cover the note at %s%s" % [
				who, at, TkcPos.text(list[j].pos), _src(list[j])]
	return ""


static func _src(n: Dictionary) -> String:
	return " (pattern %s, used at %s)" % [n.src, TkcPos.text(n.at)] if n.has("src") else ""


## Takes a use's notes out of the pattern notes.
static func _forget(d: TkcDoc, temp: Array, pname: String, at: Vector4i) -> void:
	if not d._xp_ok:
		return
	for n in temp:
		var j := TkcPos.lower_bound(d._xp, "pos", n.pos)
		if j < d._xp.size() and TkcPos.cmp(d._xp[j].pos, n.pos) == 0 and d._xp[j].src == pname \
				and d._xp[j].at == at:
			d._xp.remove_at(j)
		else:
			d._xp_ok = false
			return


# ---------- header ----------

static func _header(d: TkcDoc, op: Dictionary) -> Dictionary:
	var key: String = op.key
	if key == "id":
		return _no("the id is made once and never changed")
	var v = op.v
	var why := TkcDoc.header_why(key, v)
	if why != "":
		return _no(why)
	var old = d.get(key)
	d.set(key, v)
	d._touch(false)
	return _ok({"k": "header", "key": key, "v": old})


static func _extras(d: TkcDoc, op: Dictionary) -> Dictionary:
	for e in op.v:
		var why := TkcDoc.extra_why(e)
		if why != "":
			return _no(why)
	var old := d.extras
	d.extras = (op.v as Array).duplicate(true)
	d._touch(false)
	return _ok({"k": "extras", "v": old})
