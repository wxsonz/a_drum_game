class_name MakerHand
extends RefCounted
## What the mouse does to the chart: every action is one TkcEdit command (one undo step) and
## answers "" (done) or the reason it was refused (nothing changed). No drawing, no input in
## here, so a probe can run all of it.
##
##   var h := MakerHand.new(session.edit)
##   h.place(pos, 4, "dkd")              # the brush: cells 1/4 of a beat apart from pos
##   h.add_roll(a, b, big)  h.add_balloon(a, b, hits)  h.erase(note)
##   h.select(a, b)  h.copy()  h.paste(at)  h.delete_selection()
##
## The selection is a range of positions and the written notes that start in it (notes that come
## from a pattern are linked: they are shown, never picked).

var edit: TkcEdit
var doc: TkcDoc
var sel_a := TkcPos.NONE  ## the selected range, from..to (inclusive), NONE for none
var sel_b := TkcPos.NONE
var picked: Array = []  ## positions of the written notes in the range
var clip: Array = []  ## what was copied (TkcEdit.copy_notes)

const HITS_PER_QUARTER := 2.0  ## a balloon's default hits: two a quarter note (one per eighth note)


func _init(e: TkcEdit) -> void:
	edit = e
	doc = e.doc


# ---------- what is in the way ----------

## "" when a note may start at `p`, else why not (a note there, a pattern's note there, or p is
## inside a roll or a balloon)
func why_blocked(p: Vector4i) -> String:
	var i := TkcPos.lower_bound(doc.notes, "pos", p)
	if i < doc.notes.size() and TkcPos.cmp(doc.notes[i].pos, p) == 0:
		return "there is already a note at %s" % TkcPos.text(p)
	var px := doc.pattern_notes()
	var j := TkcPos.lower_bound(px, "pos", p)
	if j < px.size() and TkcPos.cmp(px[j].pos, p) == 0:
		return "pattern %s already has a note at %s" % [px[j].src, TkcPos.text(p)]
	if i > 0:
		var prev: Dictionary = doc.notes[i - 1]
		if prev.kind >= 4 and TkcPos.cmp(prev.end, p) > 0:
			return "%s is inside the roll or balloon at %s" % [TkcPos.text(p), TkcPos.text(prev.pos)]
	return ""


## The brush's cells laid from `at`: [{i, pos, kind, why}] for each note cell (rests are left out;
## `why` is "" when the cell is free). pos is NONE past the last bar.
func laid(at: Vector4i, snap: int, cells: String) -> Array:
	var out: Array = []
	var beats := doc.beats_table()
	var kinds := MakerBrush.kinds(cells)
	for i in kinds.size():
		if kinds[i] == MakerBrush.REST:
			continue
		var q := TkcPos.add(at, i, snap, beats)
		var why := "past the last bar" if TkcPos.is_none(q) else why_blocked(q)
		out.append({"i": i, "pos": q, "kind": kinds[i], "why": why})
	return out


# ---------- the brush ----------

## The cells at `snap`, the first at `at`. Nothing is placed unless every note fits.
func place(at: Vector4i, snap: int, cells: String) -> String:
	for c in laid(at, snap, cells):
		if c.why != "":
			return "nothing placed: cell %d (%s) — %s" % [c.i + 1, cells[c.i], c.why]
	var why := edit.brush(at, snap, cells)
	if why == "":
		clear_selection()
	return why


# ---------- rolls and balloons ----------

## "" when a roll or balloon may run a..b, else why not
func span_why(a: Vector4i, b: Vector4i) -> String:
	if TkcPos.cmp(b, a) <= 0:
		return "drag to the right (or down) to make it longer than nothing"
	var why := why_blocked(a)
	if why != "":
		return why
	var i := TkcPos.upper_bound(doc.notes, "pos", a)
	if i < doc.notes.size() and TkcPos.cmp(doc.notes[i].pos, b) < 0:
		return "it would cover the note at %s" % TkcPos.text(doc.notes[i].pos)
	var px := doc.pattern_notes()
	var j := TkcPos.upper_bound(px, "pos", a)
	if j < px.size() and TkcPos.cmp(px[j].pos, b) < 0:
		return "it would cover a note of pattern %s at %s" % [px[j].src, TkcPos.text(px[j].pos)]
	return ""


func add_roll(a: Vector4i, b: Vector4i, big := false) -> String:
	var why := span_why(a, b)
	if why != "":
		return why
	return edit.add_note(a, TkcCheck.KIND_ROLL_BIG if big else TkcCheck.KIND_ROLL, b)


func add_balloon(a: Vector4i, b: Vector4i, hits: int) -> String:
	var why := span_why(a, b)
	if why != "":
		return why
	return edit.add_note(a, TkcCheck.KIND_BALLOON, b, maxi(hits, 1))


## a balloon's hits changed (the balloon starts at `pos`)
func set_hits(pos: Vector4i, hits: int) -> String:
	var n = edit.note_at(pos)
	if n == null or n.kind != TkcCheck.KIND_BALLOON:
		return "there is no balloon at %s" % TkcPos.text(pos)
	return edit.add_note(pos, TkcCheck.KIND_BALLOON, n.end, maxi(hits, 1), true)


## the hits a new balloon starts with: two a quarter note of its length, at least 1
func default_hits(a: Vector4i, b: Vector4i) -> int:
	var pre := edit._bar_beats()
	var d := TkcEdit._beats_between(TkcEdit._beats_at(pre, b), TkcEdit._beats_at(pre, a))
	var q := float(d.x) / float(d.y) * 4.0 / float(doc.meter_at(a.x).y)
	return maxi(1, int(round(q * HITS_PER_QUARTER)))


# ---------- delete ----------

## a note (a Dictionary of doc.notes or doc.expanded()) taken away; a pattern's is linked: refused
func erase(note) -> String:
	if note == null:
		return "no note there"
	if note.has("src"):
		return "that note is part of pattern %s (linked to %s): change the pattern instead" % [note.src, TkcPos.text(note.at)]
	return edit.remove_note(note.pos)


# ---------- the selection ----------

## the written notes starting from a to b (either order), selected; how many
func select(a: Vector4i, b: Vector4i) -> int:
	if TkcPos.cmp(a, b) > 0:
		var t := a
		a = b
		b = t
	sel_a = a
	sel_b = b
	picked.clear()
	var i := TkcPos.lower_bound(doc.notes, "pos", a)
	while i < doc.notes.size() and TkcPos.cmp(doc.notes[i].pos, b) <= 0:
		picked.append(doc.notes[i].pos)
		i += 1
	return picked.size()


func has_selection() -> bool:
	return not TkcPos.is_none(sel_a)


func clear_selection() -> void:
	sel_a = TkcPos.NONE
	sel_b = TkcPos.NONE
	picked.clear()


## the selection kept in step with the chart after it changed (an undo may have removed notes)
func refresh_selection() -> void:
	if not has_selection():
		return
	var keep: Array = []
	for p in picked:
		if edit.note_at(p) != null:
			keep.append(p)
	picked = keep
	if picked.is_empty():
		clear_selection()


func delete_selection() -> String:
	if picked.is_empty():
		return "nothing selected: Shift+drag over some notes"
	var why := edit.remove_notes(picked)
	if why == "":
		clear_selection()
	return why


func copy() -> String:
	if picked.is_empty():
		return "nothing selected: Shift+drag over some notes"
	clip = edit.copy_notes(picked)
	return "" if not clip.is_empty() else "nothing to copy"


## the copied notes with the first at `at`; they are the selection afterwards
func paste(at: Vector4i) -> String:
	var why := edit.paste_notes(clip, at)
	if why != "":
		return why
	var beats := doc.beats_table()
	picked.clear()
	for c in clip:
		picked.append(TkcPos.add(at, c.off.x, c.off.y, beats))
	sel_a = picked[0]
	sel_b = picked[picked.size() - 1]
	return ""
