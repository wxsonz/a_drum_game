class_name TkcEdit
extends RefCounted
## The maker's edits on a TkcDoc, each one step of an undo / redo history. Every command
## answers "" (done) or the reason it was refused; a refused command changes nothing. The doc
## is valid after every command (TkcOps checks each change).
##
##   var ed := TkcEdit.new(doc)
##   ed.add_note(TkcPos.make(1, 0), 0)         # a don at 1:0
##   ed.brush(TkcPos.make(2, 0), 4, "d . k .")  # cells 1/4 of a beat apart from 2:0
##   ed.undo()  ed.redo()
##
## `begin_group(name)` .. `end_group()` makes the commands between one step (a brush dragged
## over the canvas is one undo, not fifty).

var doc: TkcDoc
var _undo: Array = []  ## steps: {name, fwd: [changes], inv: [changes that undo them, in order]}
var _redo: Array = []
var _open = null  ## the step being gathered by begin_group, or null


func _init(d: TkcDoc) -> void:
	doc = d


# ---------- the history ----------

func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo_name() -> String:
	return "" if _undo.is_empty() else _undo[_undo.size() - 1].name


func redo_name() -> String:
	return "" if _redo.is_empty() else _redo[_redo.size() - 1].name


func undo() -> String:
	end_group()
	if _undo.is_empty():
		return "nothing to undo"
	var step: Dictionary = _undo.pop_back()
	for op in step.inv:
		var r := TkcOps.apply(doc, op)
		if r.why != "":
			push_error("TkcEdit: undo of '%s' refused: %s" % [step.name, r.why])
			return r.why
	_redo.append(step)
	return ""


func redo() -> String:
	end_group()
	if _redo.is_empty():
		return "nothing to redo"
	var step: Dictionary = _redo.pop_back()
	for op in step.fwd:
		var r := TkcOps.apply(doc, op)
		if r.why != "":
			push_error("TkcEdit: redo of '%s' refused: %s" % [step.name, r.why])
			return r.why
	_undo.append(step)
	return ""


func clear_history() -> void:
	_undo.clear()
	_redo.clear()
	_open = null


func begin_group(step_name: String) -> void:
	end_group()
	_open = {"name": step_name, "fwd": [], "inv": []}


func end_group() -> void:
	if _open == null:
		return
	var step: Dictionary = _open
	_open = null
	if not step.fwd.is_empty():
		_undo.append(step)
		_redo.clear()


## Applies the changes in order as one step. If one is refused the ones before it are taken
## back and the reason is returned.
func run(step_name: String, ops: Array) -> String:
	var invs: Array = []
	for op in ops:
		var r := TkcOps.apply(doc, op)
		if r.why != "":
			invs.reverse()
			for inv in invs:
				var back := TkcOps.apply(doc, inv)
				if back.why != "":
					push_error("TkcEdit: rollback refused: " + back.why)
			return r.why
		invs.append(r.inv)
	if invs.is_empty():
		return ""
	invs.reverse()
	if _open != null:
		_open.fwd.append_array(ops)
		invs.append_array(_open.inv)
		_open.inv = invs
		return ""
	_undo.append({"name": step_name, "fwd": ops.duplicate(), "inv": invs})
	_redo.clear()
	return ""


# ---------- notes ----------

## The explicit note at a position, or null.
func note_at(pos: Vector4i) -> Variant:
	var i := TkcPos.lower_bound(doc.notes, "pos", pos)
	if i < doc.notes.size() and TkcPos.cmp(doc.notes[i].pos, pos) == 0:
		return doc.notes[i]
	return null


## A note at `pos`: kind 0..3 a hit (d k D K), 4 a roll and 5 a big roll (to `end`), 6 a
## balloon of `hits` hits (to `end`). Something already there is refused unless `replace`.
func add_note(pos: Vector4i, kind: int, end := TkcPos.NONE, hits := 0, replace := false) -> String:
	if not replace and note_at(pos) != null:
		return "there is already a note at %s" % TkcPos.text(pos)
	return run("add note", [{"k": "note", "pos": pos, "note": TkcDoc.note(pos, kind, end, hits)}])


func remove_note(pos: Vector4i) -> String:
	return run("remove note", [{"k": "note", "pos": pos, "note": null}])


func remove_notes(positions: Array) -> String:
	var ops: Array = []
	for p in positions:
		ops.append({"k": "note", "pos": p, "note": null})
	return run("remove notes", ops)


## Cells as typed: blanks and `|` (which only help the eye) dropped.
static func clean_cells(s: String) -> String:
	return s.replace(" ", "").replace("\t", "").replace("|", "")


## The brush: the cells (d k D K, . a rest; blanks and | are ignored) at 1/snap of a beat
## apart, the first at `pos`. Nothing is placed unless every note fits. A note already at a
## spot is refused unless `replace`.
func brush(pos: Vector4i, snap: int, cells: String, replace := false) -> String:
	cells = clean_cells(cells)
	if not snap in TkcPos.SNAPS:
		return "a snap is 1/N of a beat with N one of 1 2 3 4 6 8 12 16"
	var beats := doc.beats_table()
	var ops: Array = []
	for i in cells.length():
		var c := cells[i]
		if c == ".":
			continue
		var kind := TkcDoc.CELLS.find(c)
		if kind < 0 or kind > 3:
			return "a cell is d k D K or . (a rest), not '%s'" % c
		var q := TkcPos.add(pos, i, snap, beats)
		if TkcPos.is_none(q):
			return "the brush runs past bar %d" % (TkcPos.BAR_CAP - 1)
		if not replace and note_at(q) != null:
			return "there is already a note at %s" % TkcPos.text(q)
		ops.append({"k": "note", "pos": q, "note": TkcDoc.note(q, kind)})
	if ops.is_empty():
		return "the brush has no notes"
	return run("brush", ops)


# ---------- timing ----------

func set_tempo(pos: Vector4i, bpm: float) -> String:
	return run("set tempo", [{"k": "tempo", "pos": pos, "v": bpm}])


func remove_tempo(pos: Vector4i) -> String:
	return run("remove tempo", [{"k": "tempo", "pos": pos, "v": null}])


func set_scroll(pos: Vector4i, x: float) -> String:
	return run("set scroll", [{"k": "scroll", "pos": pos, "v": x}])


func remove_scroll(pos: Vector4i) -> String:
	return run("remove scroll", [{"k": "scroll", "pos": pos, "v": null}])


## From bar `bar` on, num beats of 1/den. Refused when a position would fall past the end of
## its bar, or a pattern's notes would collide.
func set_meter(bar: int, num: int, den: int) -> String:
	return run("set meter", [{"k": "meter", "bar": bar, "v": Vector2i(num, den)}])


func remove_meter(bar: int) -> String:
	return run("remove meter", [{"k": "meter", "bar": bar, "v": null}])


func set_gogo(from: Vector4i, to: Vector4i) -> String:
	return run("set gogo", [{"k": "gogo", "from": from, "to": to}])


func remove_gogo(from: Vector4i) -> String:
	return run("remove gogo", [{"k": "gogo", "from": from, "to": null}])


func set_barline(bar: int, on: bool) -> String:
	return run("set barline", [{"k": "barline", "bar": bar, "on": on}])


func remove_barline(bar: int) -> String:
	return run("remove barline", [{"k": "barline", "bar": bar, "on": null}])


# ---------- structure ----------

## A section of bars from..to (a section already starting at `from` is replaced).
func set_section(label: String, from: int, to: int) -> String:
	return run("set section", [{"k": "section", "from": from, "v": {"label": label, "to": to}}])


func remove_section(from: int) -> String:
	return run("remove section", [{"k": "section", "from": from, "v": null}])


## Defines a pattern (cells as for the brush), or changes it (its uses follow; refused if a use
## would no longer fit).
func define_pattern(pname: String, grid: int, cells: String) -> String:
	if pname == "":
		return "a pattern needs a name"
	return run("define pattern", [{"k": "pattern", "name": pname, "v": {"grid": grid, "cells": clean_cells(cells)}}])


func remove_pattern(pname: String) -> String:
	return run("remove pattern", [{"k": "pattern", "name": pname, "v": null}])


func rename_pattern(old: String, new: String) -> String:
	if new == "":
		return "a pattern needs a name"
	return run("rename pattern", [{"k": "rename", "old": old, "new": new}])


## The pattern placed at each position (linked: changing the pattern changes them all).
func use_pattern(pname: String, positions: Array) -> String:
	var ops: Array = []
	for p in positions:
		ops.append({"k": "use", "name": pname, "pos": p, "on": true})
	return run("use pattern", ops)


func unuse_pattern(pname: String, positions: Array) -> String:
	var ops: Array = []
	for p in positions:
		ops.append({"k": "use", "name": pname, "pos": p, "on": false})
	return run("unuse pattern", ops)


# ---------- copy and paste ----------

## What a bar range holds, to paste later: the written notes and the pattern uses that start
## in bars from..to (a roll may end after bar `to`). Not an edit.
func copy_bars(from: int, to: int) -> Dictionary:
	var clip := {"from": from, "to": to, "notes": [], "uses": []}
	for n in doc.notes:
		if n.pos.x >= from and n.pos.x <= to:
			clip.notes.append(n.duplicate())
	for p in doc.patterns:
		for at in p.uses:
			if at.x >= from and at.x <= to:
				clip.uses.append({"name": p.name, "pos": at})
	return clip


## The clip pasted with its first bar at `at_bar`. Nothing is pasted unless all of it fits;
## what is in the way is refused, unless `replace`: then the notes and uses that start in the
## bars it covers are cleared first.
func paste_bars(clip: Dictionary, at_bar: int, replace := false) -> String:
	var shift: int = at_bar - clip.from
	var span: int = clip.to - clip.from + 1
	var ops: Array = []
	if at_bar < 1 or at_bar + span - 1 >= TkcPos.BAR_CAP:
		return "the bars would run past bar %d" % (TkcPos.BAR_CAP - 1)
	if replace:
		for n in doc.notes:
			if n.pos.x >= at_bar and n.pos.x < at_bar + span:
				ops.append({"k": "note", "pos": n.pos, "note": null})
		for p in doc.patterns:
			for at in p.uses:
				if at.x >= at_bar and at.x < at_bar + span:
					ops.append({"k": "use", "name": p.name, "pos": at, "on": false})
	for n in clip.notes:
		var q := Vector4i(n.pos.x + shift, n.pos.y, n.pos.z, n.pos.w)
		var e: Vector4i = n.end
		if n.kind >= 4:
			e = Vector4i(e.x + shift, e.y, e.z, e.w)
		if q.x >= TkcPos.BAR_CAP or e.x >= TkcPos.BAR_CAP:
			return "the roll at %s would run past bar %d" % [TkcPos.text(n.pos), TkcPos.BAR_CAP - 1]
		ops.append({"k": "note", "pos": q, "note": TkcDoc.note(q, n.kind, e, n.hits)})
	for u in clip.uses:
		ops.append({"k": "use", "name": u.name, "pos": Vector4i(u.pos.x + shift, u.pos.y, u.pos.z, u.pos.w), "on": true})
	if ops.is_empty():
		return "nothing to paste"
	if not replace:  # a spot taken is refused with its position, not by the change's wording
		for op in ops:
			if op.k == "note" and note_at(op.pos) != null:
				return "there is already a note at %s" % TkcPos.text(op.pos)
	return run("paste bars", ops)


# ---------- copy and paste of single notes ----------

## beats from bar 1 to the start of each bar, exact (bar b starts at `pre[b]`)
func _bar_beats() -> PackedInt64Array:
	var beats := doc.beats_table()
	var pre := PackedInt64Array()
	pre.resize(TkcPos.BAR_CAP + 1)
	for b in range(1, TkcPos.BAR_CAP):
		pre[b + 1] = pre[b] + beats[b]
	return pre


## a position as exact beats from bar 1: Vector2i(num, den)
static func _beats_at(pre: PackedInt64Array, p: Vector4i) -> Vector2i:
	return Vector2i(int((pre[p.x] + p.y) * p.w + p.z), p.w)


## a - b in beats (a not before b), in lowest terms
static func _beats_between(a: Vector2i, b: Vector2i) -> Vector2i:
	var n := a.x * b.y - b.x * a.y
	var d := a.y * b.y
	if n == 0:
		return Vector2i(0, 1)
	var g := TkcPos.gcd(n, d)
	return Vector2i(n / g, d / g)


## The written notes at `positions` as a clip to paste anywhere: [{off, kind, end_off, hits}], in
## time order; `off` is how many beats after the first note it starts (a Vector2i fraction) and
## `end_off` the same for a roll's end. Not an edit.
func copy_notes(positions: Array) -> Array:
	var pre := _bar_beats()
	var got: Array = []
	for p in positions:
		var i := TkcPos.lower_bound(doc.notes, "pos", p)
		if i < doc.notes.size() and TkcPos.cmp(doc.notes[i].pos, p) == 0:
			got.append(doc.notes[i])
	TkcPos.sort_by(got, "pos")
	var clip: Array = []
	if got.is_empty():
		return clip
	var first := _beats_at(pre, got[0].pos)
	for n in got:
		var e := Vector2i(0, 1)
		if n.kind >= 4:
			e = _beats_between(_beats_at(pre, n.end), first)
		clip.append({"off": _beats_between(_beats_at(pre, n.pos), first), "kind": n.kind, "end_off": e, "hits": n.hits})
	return clip


## The clip with its first note at `at` (one step). Nothing is pasted unless every note fits.
func paste_notes(clip: Array, at: Vector4i) -> String:
	if clip.is_empty():
		return "nothing to paste: copy some notes first"
	var beats := doc.beats_table()
	var ops: Array = []
	for c in clip:
		var q := TkcPos.add(at, c.off.x, c.off.y, beats)
		if TkcPos.is_none(q):
			return "the notes would run past bar %d" % (TkcPos.BAR_CAP - 1)
		var e := TkcPos.NONE
		if c.kind >= 4:
			e = TkcPos.add(at, c.end_off.x, c.end_off.y, beats)
			if TkcPos.is_none(e):
				return "the roll would run past bar %d" % (TkcPos.BAR_CAP - 1)
		ops.append({"k": "note", "pos": q, "note": TkcDoc.note(q, c.kind, e, c.hits)})
	for op in ops:  # a spot taken is refused with its position, not by the change's wording
		if note_at(op.pos) != null:
			return "there is already a note at %s" % TkcPos.text(op.pos)
	return run("paste notes", ops)


# ---------- the header ----------

func set_header(key: String, value: Variant) -> String:
	return run("set " + key, [{"k": "header", "key": key, "v": value}])


## The x- lines, [[key, value], ...].
func set_extras(list: Array) -> String:
	return run("set x- lines", [{"k": "extras", "v": list}])
