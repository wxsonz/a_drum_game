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
		"swap_runs":
			return _swap_runs(d, op)
		"copy_bars":
			return _copy_bars(d, op)
		"replace_slice":
			return _replace_slice(d, op)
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


static func _note_end_why(d: TkcDoc, p: Vector4i, kind: int, end: Vector4i) -> String:
	if d.audio_samples != null and d.rate > 0:
		var dur := float(d.audio_samples) / float(d.rate)
		if d.time_of(p) > dur:
			return "the note at %s is after the audio's end" % TkcPos.text(p)
		if kind >= 4 and d.time_of(end) > dur:
			return "the roll at %s ends after the audio's end" % TkcPos.text(p)
	if d.end_bar != null:
		if p.x > d.end_bar:
			return "the note at %s is after the end at bar %d" % [TkcPos.text(p), d.end_bar]
		if kind >= 4 and end.x > d.end_bar:
			return "the roll at %s ends after the end at bar %d" % [TkcPos.text(p), d.end_bar]
	return ""


## Why `n` cannot be the explicit note at its position, or "". `replacing`: a note is there
## already (index i of the sorted notes) and `n` takes its place.
static func note_why(d: TkcDoc, n: Dictionary, replacing: bool, i: int) -> String:
	var why := d._note_shape_why(n)
	if why != "":
		return why
	why = _note_end_why(d, n.pos, n.kind, n.end)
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
	var was_samples = d.audio_samples
	var bar = op.bar
	if bar == null:
		if was == null and was_samples == null:
			return _no("the chart has no end line")
	elif not bar is int or bar < 1 or bar >= TkcPos.BAR_CAP:
		return _no("the end is a bar from 1 to %d" % (TkcPos.BAR_CAP - 1))
	if bar != null:
		for n in d.notes:
			if n.pos.x > bar:
				return _no("the note at %s is after bar %d" % [TkcPos.text(n.pos), bar])
			if n.kind >= 4 and n.end.x > bar:
				return _no("the roll at %s ends after bar %d" % [TkcPos.text(n.pos), bar])
		d._ensure_xp()
		for n in d._xp:
			if n.pos.x > bar:
				return _no("pattern %s used at %s has a note at %s after bar %d" % [
					n.src, TkcPos.text(n.at), TkcPos.text(n.pos), bar])
			if n.kind >= 4 and n.end.x > bar:
				return _no("pattern %s used at %s has a roll ending at %s after bar %d" % [
					n.src, TkcPos.text(n.at), TkcPos.text(n.end), bar])
	d.end_bar = bar
	d.audio_samples = op.get("samples", null)
	d._touch(false)
	return _ok({"k": "end", "bar": was, "samples": was_samples})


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
	if why == "" and d.audio_samples != null and d.rate > 0:
		var dur := float(d.audio_samples) / float(d.rate)
		for n in d.notes:
			if d.time_of(n.pos) > dur:
				why = "changing meter shifts the note at %s after the audio's end" % TkcPos.text(n.pos)
				break
			if n.kind >= 4 and d.time_of(n.end) > dur:
				why = "changing meter shifts the roll at %s after the audio's end" % TkcPos.text(n.pos)
				break
		if why == "":
			d._ensure_xp()
			for n in d._xp:
				if d.time_of(n.pos) > dur:
					why = "changing meter shifts pattern note at %s after the audio's end" % TkcPos.text(n.pos)
					break
				if n.kind >= 4 and d.time_of(n.end) > dur:
					why = "changing meter shifts pattern roll at %s after the audio's end" % TkcPos.text(n.pos)
					break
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
	for n in temp:
		var why_end := _note_end_why(d, n.pos, n.kind, n.end)
		if why_end != "":
			return _no("pattern %s used at %s: %s" % [op.name, TkcPos.text(at), why_end])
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


# ---------- slices, swap_runs and copy_bars (SECTIONS mode) ----------

static func _slice_state(d: TkcDoc, from_bar: int, to_bar: int) -> Dictionary:
	var state := {
		"from": from_bar,
		"to": to_bar,
		"meters": d.meters.duplicate(true),
		"notes": [],
		"uses": {},
		"scrolls": [],
		"gogos": [],
		"barlines": [],
		"sections": [],
	}
	for n in d.notes:
		if n.pos.x >= from_bar and n.pos.x <= to_bar:
			state.notes.append(n.duplicate())
	for p in d.patterns:
		var u_list: Array = []
		for at in p.uses:
			if at.x >= from_bar and at.x <= to_bar:
				u_list.append(at)
		if not u_list.is_empty():
			state.uses[p.name] = u_list
	for s in d.scrolls:
		if s.pos.x >= from_bar and s.pos.x <= to_bar:
			state.scrolls.append(s.duplicate(true))
	for g in d.gogos:
		var gf: int = g.from.x
		var gt: int = g.to.x if (g.to.y > 0 or g.to.z > 0) else g.to.x - 1
		if gf >= from_bar and gt <= to_bar:
			state.gogos.append(g.duplicate())
	for b in d.barlines:
		if b.pos.x >= from_bar and b.pos.x <= to_bar:
			state.barlines.append(b.duplicate())
	for sec in d.sections:
		if sec.from >= from_bar and sec.from <= to_bar:
			state.sections.append(sec.duplicate())
	return state


static func _apply_slice_state(d: TkcDoc, state: Dictionary) -> void:
	var from_bar: int = state.from
	var to_bar: int = state.to
	d.meters = (state.meters as Array).duplicate(true)
	var i := 0
	while i < d.notes.size():
		if d.notes[i].pos.x >= from_bar and d.notes[i].pos.x <= to_bar:
			d.notes.remove_at(i)
		else:
			i += 1
	for p in d.patterns:
		var k := 0
		while k < p.uses.size():
			if p.uses[k].x >= from_bar and p.uses[k].x <= to_bar:
				p.uses.remove_at(k)
			else:
				k += 1
	var j := 0
	while j < d.scrolls.size():
		if d.scrolls[j].pos.x >= from_bar and d.scrolls[j].pos.x <= to_bar:
			d.scrolls.remove_at(j)
		else:
			j += 1
	var m := 0
	while m < d.gogos.size():
		var gf: int = d.gogos[m].from.x
		var gt: int = d.gogos[m].to.x if (d.gogos[m].to.y > 0 or d.gogos[m].to.z > 0) else d.gogos[m].to.x - 1
		if gf >= from_bar and gt <= to_bar:
			d.gogos.remove_at(m)
		else:
			m += 1
	var l := 0
	while l < d.barlines.size():
		if d.barlines[l].pos.x >= from_bar and d.barlines[l].pos.x <= to_bar:
			d.barlines.remove_at(l)
		else:
			l += 1
	var s_idx := 0
	while s_idx < d.sections.size():
		if d.sections[s_idx].from >= from_bar and d.sections[s_idx].from <= to_bar:
			d.sections.remove_at(s_idx)
		else:
			s_idx += 1

	for n in state.notes:
		d.notes.append(n.duplicate())
	TkcPos.sort_by(d.notes, "pos")
	for pname in state.uses:
		var p = d.pattern_named(pname)
		if p != null:
			for at in state.uses[pname]:
				p.uses.append(at)
			p.uses.sort_custom(func(a, b): return TkcPos.cmp(a, b) < 0)
	for s in state.scrolls:
		d.scrolls.append(s.duplicate(true))
	TkcPos.sort_by(d.scrolls, "pos")
	for g in state.gogos:
		d.gogos.append(g.duplicate())
	TkcPos.sort_by(d.gogos, "from")
	for b in state.barlines:
		d.barlines.append(b.duplicate())
	TkcPos.sort_by(d.barlines, "pos")
	for sec in state.sections:
		d.sections.append(sec.duplicate())
	d.sections.sort_custom(func(a, b): return a.from < b.from)
	d._beats = PackedInt32Array()
	d._xp_ok = false
	d._touch()


static func _replace_slice(d: TkcDoc, op: Dictionary) -> Dictionary:
	var from_bar: int = op.from
	var to_bar: int = op.to
	var cur := _slice_state(d, from_bar, to_bar)
	_apply_slice_state(d, op.state)
	return _ok({"k": "replace_slice", "from": from_bar, "to": to_bar, "state": cur})


static func _swap_runs(d: TkcDoc, op: Dictionary) -> Dictionary:
	var a1: int = op.a1
	var a2: int = op.a2
	var b1: int = op.b1
	var b2: int = op.b2
	if a1 > b1:
		var t1 := a1; var t2 := a2
		a1 = b1; a2 = b2
		b1 = t1; b2 = t2
	if a1 == b1 and a2 == b2:
		return _ok({"k": "swap_runs", "a1": a1, "a2": a2, "b1": b1, "b2": b2})
	if a1 < 1 or a2 < a1 or a2 >= TkcPos.BAR_CAP or b1 < 1 or b2 < b1 or b2 >= TkcPos.BAR_CAP:
		return _no("bars run from 1 to %d" % (TkcPos.BAR_CAP - 1))
	if a2 >= b1:
		return _no("the bar runs overlap: bars %d-%d and %d-%d" % [a1, a2, b1, b2])
	if d.end_bar != null and b2 > d.end_bar:
		return _no("bars run past the end at bar %d" % d.end_bar)

	var n_a := a2 - a1 + 1
	var n_b := b2 - b1 + 1
	var n_c := b1 - a2 - 1
	var c1 := a2 + 1
	var c2 := b1 - 1

	var crosses := func(f: int, t: int, r1: int, r2: int) -> bool:
		return maxi(f, r1) <= mini(t, r2) and (f < r1 or t > r2)

	for n in d.notes:
		if n.kind >= 4:
			var nf: int = n.pos.x
			var nt: int = n.end.x
			if crosses.call(nf, nt, a1, a2):
				return _no("the roll at %s ends in bar %d, outside the moved bars (%d-%d)" % [
					TkcPos.text(n.pos), n.end.x, a1, a2])
			if crosses.call(nf, nt, b1, b2):
				return _no("the roll at %s ends in bar %d, outside the moved bars (%d-%d)" % [
					TkcPos.text(n.pos), n.end.x, b1, b2])
			if n_a != n_b and n_c > 0 and crosses.call(nf, nt, c1, c2):
				return _no("the roll at %s ends in bar %d, outside the moved bars" % [TkcPos.text(n.pos), n.end.x])

	var err := TkcCheck.Err.new()
	err.lines = false
	var beats := d.beats_table()
	for p in d.patterns:
		for at in p.uses:
			var temp: Array = []
			TkcCheck.expand_use(p, at, beats, temp, 0, err)
			var max_b: int = at.x
			for en in temp:
				var ex: int = en.end.x if en.kind >= 4 else en.pos.x
				max_b = maxi(max_b, maxi(en.pos.x, ex))
			if crosses.call(at.x, max_b, a1, a2):
				return _no("pattern %s (used at %s) spills past bar %d: cannot move across its boundary" % [
					p.name, TkcPos.text(at), a2])
			if crosses.call(at.x, max_b, b1, b2):
				return _no("pattern %s (used at %s) spills past bar %d: cannot move across its boundary" % [
					p.name, TkcPos.text(at), b2])
			if n_a != n_b and n_c > 0 and crosses.call(at.x, max_b, c1, c2):
				return _no("pattern %s (used at %s) spills past bar %d: cannot move across its boundary" % [
					p.name, TkcPos.text(at), c2])

	for i in d.scrolls.size():
		var s: Dictionary = d.scrolls[i]
		if s.has("curve") and i + 1 < d.scrolls.size():
			var p1: int = s.pos.x
			var p2: int = d.scrolls[i + 1].pos.x
			var cross_a: bool = crosses.call(p1, p2, a1, a2)
			var cross_b: bool = crosses.call(p1, p2, b1, b2)
			var cross_c: bool = n_a != n_b and n_c > 0 and crosses.call(p1, p2, c1, c2)
			if cross_a or cross_b or cross_c:
				return _no("the eased scroll at %s runs to %s across the edge of the moved bars: make it a step, or move both keys" % [
					TkcPos.text(s.pos), TkcPos.text(d.scrolls[i + 1].pos)])



	var map_bar := func(k: int) -> int:
		if k >= a1 and k <= a2:
			return a1 + n_b + n_c + (k - a1)
		elif k >= c1 and k <= c2:
			return a1 + n_b + (k - c1)
		elif k >= b1 and k <= b2:
			return a1 + (k - b1)
		return k

	var src_bar := func(k_prime: int) -> int:
		if k_prime >= a1 and k_prime < a1 + n_b:
			return b1 + (k_prime - a1)
		elif k_prime >= a1 + n_b and k_prime < a1 + n_b + n_c:
			return c1 + (k_prime - (a1 + n_b))
		elif k_prime >= a1 + n_b + n_c and k_prime <= b2:
			return a1 + (k_prime - (a1 + n_b + n_c))
		return k_prime

	var old_m := {}
	for bar in range(a1, b2 + 2):
		if bar < TkcPos.BAR_CAP:
			old_m[bar] = d.meter_at(bar)
	for t in d.tempos:
		if t.pos.x >= a1 and t.pos.x <= b2:
			var s_b: int = src_bar.call(t.pos.x)
			var nm: Vector2i = old_m[s_b]
			if t.pos.y >= nm.x:
				return _no("tempo at %s would be past the end of bar %d (%d beats)" % [
					TkcPos.text(t.pos), t.pos.x, nm.x])

	var saved := _slice_state(d, a1, b2)

	var new_m := {}
	for bar in range(a1, b2 + 1):
		var s_b: int = src_bar.call(bar)
		new_m[bar] = old_m[s_b]
	if b2 + 1 < TkcPos.BAR_CAP:
		new_m[b2 + 1] = old_m[b2 + 1]

	var mi := 0
	while mi < d.meters.size():
		if d.meters[mi].bar >= a1 and d.meters[mi].bar <= mini(b2 + 1, TkcPos.BAR_CAP - 1):
			d.meters.remove_at(mi)
		else:
			mi += 1

	var prev_meter := Vector2i(4, 4)
	if a1 > 1:
		prev_meter = d.meter_at(a1 - 1)
	for bar in range(a1, b2 + 1):
		var cur_m: Vector2i = new_m[bar]
		if cur_m != prev_meter:
			d.meters.append({"bar": bar, "num": cur_m.x, "den": cur_m.y})
			prev_meter = cur_m
	if b2 + 1 < TkcPos.BAR_CAP:
		var cur_m: Vector2i = new_m[b2 + 1]
		if cur_m != prev_meter:
			d.meters.append({"bar": b2 + 1, "num": cur_m.x, "den": cur_m.y})

	d.meters.sort_custom(func(x, y): return x.bar < y.bar)

	for n in d.notes:
		if n.pos.x >= a1 and n.pos.x <= b2:
			var dest_x: int = map_bar.call(n.pos.x)
			var shift: int = dest_x - n.pos.x
			n.pos = Vector4i(dest_x, n.pos.y, n.pos.z, n.pos.w)
			if n.kind >= 4:
				n.end = Vector4i(n.end.x + shift, n.end.y, n.end.z, n.end.w)
	TkcPos.sort_by(d.notes, "pos")

	for p in d.patterns:
		for ui in p.uses.size():
			if p.uses[ui].x >= a1 and p.uses[ui].x <= b2:
				p.uses[ui] = Vector4i(map_bar.call(p.uses[ui].x), p.uses[ui].y, p.uses[ui].z, p.uses[ui].w)
		p.uses.sort_custom(func(x, y): return TkcPos.cmp(x, y) < 0)

	for s in d.scrolls:
		if s.pos.x >= a1 and s.pos.x <= b2:
			s.pos = Vector4i(map_bar.call(s.pos.x), s.pos.y, s.pos.z, s.pos.w)
	TkcPos.sort_by(d.scrolls, "pos")

	for b in d.barlines:
		if b.pos.x >= a1 and b.pos.x <= b2:
			b.pos = Vector4i(map_bar.call(b.pos.x), 0, 0, 1)
	TkcPos.sort_by(d.barlines, "pos")



	d._beats = PackedInt32Array()
	d._xp_ok = false
	d._touch()
	var why := d.structure_why()
	if why == "" and d.audio_samples != null and d.rate > 0:
		var dur := float(d.audio_samples) / float(d.rate)
		for n in d.notes:
			if d.time_of(n.pos) > dur:
				why = "the note at %s is after the audio's end" % TkcPos.text(n.pos)
				break
			if n.kind >= 4 and d.time_of(n.end) > dur:
				why = "the roll at %s ends after the audio's end" % TkcPos.text(n.pos)
				break
	if why != "":
		_apply_slice_state(d, saved)
		return _no(why)

	return _ok({"k": "replace_slice", "from": a1, "to": b2, "state": saved})


static func _copy_bars(d: TkcDoc, op: Dictionary) -> Dictionary:
	var from_bar: int = op.src_from
	var to_bar: int = op.src_to
	var dst: int = op.dst
	var src_slice: Dictionary = op.src_slice
	var span := to_bar - from_bar + 1
	var dst_end := dst + span - 1
	var shift := dst - from_bar

	if dst < 1 or dst_end >= TkcPos.BAR_CAP:
		return _no("bars run from 1 to %d" % (TkcPos.BAR_CAP - 1))
	if d.end_bar != null and dst_end > d.end_bar:
		return _no("the bars would run past the end at bar %d" % d.end_bar)

	var dst_slice := _slice_state(d, dst, dst_end)

	# Read source meters
	var src_m := {}
	for b in range(from_bar, to_bar + 1):
		var m := Vector2i(4, 4)
		for e in src_slice.meters:
			if e.bar > b:
				break
			m = Vector2i(e.num, e.den)
		src_m[b] = m

	var old_after_dst := d.meter_at(dst_end + 1) if dst_end + 1 < TkcPos.BAR_CAP else Vector2i(4, 4)

	# Remove destination items
	var i := 0
	while i < d.notes.size():
		if d.notes[i].pos.x >= dst and d.notes[i].pos.x <= dst_end:
			d.notes.remove_at(i)
		else:
			i += 1
	for p in d.patterns:
		var k := 0
		while k < p.uses.size():
			if p.uses[k].x >= dst and p.uses[k].x <= dst_end:
				p.uses.remove_at(k)
			else:
				k += 1
	var j := 0
	while j < d.scrolls.size():
		if d.scrolls[j].pos.x >= dst and d.scrolls[j].pos.x <= dst_end:
			d.scrolls.remove_at(j)
		else:
			j += 1
	var m_idx := 0
	while m_idx < d.gogos.size():
		var gf: int = d.gogos[m_idx].from.x
		var gt: int = d.gogos[m_idx].to.x if (d.gogos[m_idx].to.y > 0 or d.gogos[m_idx].to.z > 0) else d.gogos[m_idx].to.x - 1
		if gf >= dst and gt <= dst_end:
			d.gogos.remove_at(m_idx)
		else:
			m_idx += 1
	var l := 0
	while l < d.barlines.size():
		if d.barlines[l].pos.x >= dst and d.barlines[l].pos.x <= dst_end:
			d.barlines.remove_at(l)
		else:
			l += 1
	var s_idx := 0
	while s_idx < d.sections.size():
		if d.sections[s_idx].from >= dst and d.sections[s_idx].from <= dst_end:
			d.sections.remove_at(s_idx)
		else:
			s_idx += 1

	# Update meters for [dst, dst_end]
	var mi := 0
	while mi < d.meters.size():
		if d.meters[mi].bar >= dst and d.meters[mi].bar <= mini(dst_end + 1, TkcPos.BAR_CAP - 1):
			d.meters.remove_at(mi)
		else:
			mi += 1

	var prev_m := d.meter_at(dst - 1) if dst > 1 else Vector2i(4, 4)
	for bar in range(dst, dst_end + 1):
		var s_bar := from_bar + (bar - dst)
		var cur_m: Vector2i = src_m[s_bar]
		if cur_m != prev_m:
			d.meters.append({"bar": bar, "num": cur_m.x, "den": cur_m.y})
			prev_m = cur_m
	if dst_end + 1 < TkcPos.BAR_CAP:
		if old_after_dst != prev_m:
			d.meters.append({"bar": dst_end + 1, "num": old_after_dst.x, "den": old_after_dst.y})

	d.meters.sort_custom(func(x, y): return x.bar < y.bar)

	# Insert shifted items from src_slice
	for n in src_slice.notes:
		var q := Vector4i(n.pos.x + shift, n.pos.y, n.pos.z, n.pos.w)
		var e := Vector4i(n.end.x + shift, n.end.y, n.end.z, n.end.w) if n.kind >= 4 else TkcPos.NONE
		d.notes.append(TkcDoc.note(q, n.kind, e, n.hits))
	TkcPos.sort_by(d.notes, "pos")

	for pname in src_slice.uses:
		var p = d.pattern_named(pname)
		if p != null:
			for at in src_slice.uses[pname]:
				p.uses.append(Vector4i(at.x + shift, at.y, at.z, at.w))
			p.uses.sort_custom(func(x, y): return TkcPos.cmp(x, y) < 0)

	for s in src_slice.scrolls:
		var item: Dictionary = s.duplicate(true)
		item.pos = Vector4i(s.pos.x + shift, s.pos.y, s.pos.z, s.pos.w)
		d.scrolls.append(item)
	TkcPos.sort_by(d.scrolls, "pos")

	for b in src_slice.barlines:
		d.barlines.append({"pos": Vector4i(b.pos.x + shift, 0, 0, 1), "on": b.on})
	TkcPos.sort_by(d.barlines, "pos")

	for g in src_slice.gogos:
		var n_from := Vector4i(g.from.x + shift, g.from.y, g.from.z, g.from.w)
		var n_to := Vector4i(g.to.x + shift, g.to.y, g.to.z, g.to.w)
		var overlaps := false
		for ex in d.gogos:
			if TkcPos.cmp(ex.to, n_from) > 0 and TkcPos.cmp(ex.from, n_to) < 0:
				overlaps = true
				break
		if not overlaps:
			d.gogos.append({"from": n_from, "to": n_to})
	TkcPos.sort_by(d.gogos, "from")

	for sec in src_slice.sections:
		var n_from: int = sec.from + shift
		var n_to: int = sec.to + shift
		var overlaps := false
		for ex in d.sections:
			if ex.to >= n_from and ex.from <= n_to:
				overlaps = true
				break
		if not overlaps:
			d.sections.append({"label": sec.label, "from": n_from, "to": n_to})
	d.sections.sort_custom(func(x, y): return x.from < y.from)

	d._beats = PackedInt32Array()
	d._xp_ok = false
	d._touch()

	var why := d.structure_why()
	if why == "" and d.audio_samples != null and d.rate > 0:
		var dur := float(d.audio_samples) / float(d.rate)
		for n in d.notes:
			if d.time_of(n.pos) > dur:
				why = "the note at %s is after the audio's end" % TkcPos.text(n.pos)
				break
			if n.kind >= 4 and d.time_of(n.end) > dur:
				why = "the roll at %s ends after the audio's end" % TkcPos.text(n.pos)
				break
	if why != "":
		_apply_slice_state(d, dst_slice)
		return _no(why)

	return _ok({"k": "replace_slice", "from": dst, "to": dst_end, "state": dst_slice})
