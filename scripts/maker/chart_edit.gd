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
var _live = null  ## a drag in progress (live_begin): {name, fwd, inv} of what it has changed so far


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
	live_end()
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
	live_end()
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
	_live = null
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


# ---------- a drag, live ----------
## While a key or a handle is dragged the chart changes with the pointer and the notes show their new
## speeds. `live_set` puts the drag's change in place of the one before it (both counted from the
## chart as it was when the drag began), `live_end` makes the whole drag ONE undo step, `live_cancel`
## puts the chart back.

func live_begin(step_name: String) -> void:
	live_cancel()
	end_group()
	_live = {"name": step_name, "fwd": [], "inv": []}


func live_active() -> bool:
	return _live != null


## Replaces the drag's change with `ops`. "" when they are in place; a refusal leaves the last
## change that was accepted (the chart never goes invalid) and says why.
func live_set(ops: Array) -> String:
	if _live == null:
		return "no drag"
	var prev_fwd: Array = _live.fwd
	var prev_inv: Array = _live.inv
	_unwind(prev_inv)
	var invs: Array = []
	for op in ops:
		var r := TkcOps.apply(doc, op)
		if r.why != "":
			_unwind(_clean_invs(invs))
			invs = []
			for op2 in prev_fwd:  # back to the last accepted change
				var back := TkcOps.apply(doc, op2)
				invs.append(back.inv if back.why == "" else {})
			_live.inv = _clean_invs(invs)
			return r.why
		invs.append(r.inv)
	_live.fwd = ops.duplicate()
	_live.inv = _clean_invs(invs)
	return ""


## Like live_set, for a change that is worked out against the chart as it was when the drag began
## (a plan, see plan_move_tempo): `make` is called with the chart put back to that, and answers a
## plan {why, ops}. A refused plan leaves the last change that was accepted.
func live_plan(make: Callable) -> String:
	if _live == null:
		return "no drag"
	var keep: Array = _live.fwd.duplicate()
	live_set([])
	var plan: Dictionary = make.call()
	if plan.why != "":
		live_set(keep)
		return plan.why
	var why := live_set(plan.ops)
	if why != "":
		live_set(keep)
	return why


func _clean_invs(invs: Array) -> Array:
	var out: Array = []
	for inv in invs:
		if not inv.is_empty():
			out.append(inv)
	out.reverse()
	return out


## applies inverse changes (already in undo order)
func _unwind(invs: Array) -> void:
	for inv in invs:
		var r := TkcOps.apply(doc, inv)
		if r.why != "":
			push_error("TkcEdit: live undo refused: " + r.why)


## The drag is one step (nothing if it changed nothing).
func live_end() -> void:
	if _live == null:
		return
	var step: Dictionary = _live
	_live = null
	if step.fwd.is_empty():
		return
	if _open != null:
		_open.fwd.append_array(step.fwd)
		var inv: Array = step.inv.duplicate()
		inv.append_array(_open.inv)
		_open.inv = inv
		return
	_undo.append({"name": step.name, "fwd": step.fwd, "inv": step.inv})
	_redo.clear()


func live_cancel() -> void:
	if _live == null:
		return
	_unwind(_live.inv)
	_live = null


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
		if doc.end_bar != null and q.x > doc.end_bar:
			return "the note at %s is after the end at bar %d" % [TkcPos.text(q), doc.end_bar]
		if doc.audio_samples != null and doc.rate > 0 and doc.time_of(q) > float(doc.audio_samples) / float(doc.rate):
			return "the note at %s is after the audio's end" % TkcPos.text(q)
		if not replace and note_at(q) != null:
			return "there is already a note at %s" % TkcPos.text(q)
		ops.append({"k": "note", "pos": q, "note": TkcDoc.note(q, kind)})
	if ops.is_empty():
		return "the brush has no notes"
	return run("brush", ops)


# ---------- timing ----------
## The timing strip's commands. Each is one undo step and answers "" or why it refused (then the
## chart is as it was). `set_*` adds the line or changes the one that is there; `add_*` refuses a
## spot that is taken; `move_*` takes a line to a new place (refused if that is taken).

func _has_at(list: Array, pos: Vector4i) -> bool:
	var i := TkcPos.lower_bound(list, "pos", pos)
	return i < list.size() and TkcPos.cmp(list[i].pos, pos) == 0


func tempo_at_pos(pos: Vector4i) -> Variant:
	var i := TkcPos.lower_bound(doc.tempos, "pos", pos)
	return doc.tempos[i] if i < doc.tempos.size() and TkcPos.cmp(doc.tempos[i].pos, pos) == 0 else null


func scroll_at_pos(pos: Vector4i) -> Variant:
	var i := TkcPos.lower_bound(doc.scrolls, "pos", pos)
	return doc.scrolls[i] if i < doc.scrolls.size() and TkcPos.cmp(doc.scrolls[i].pos, pos) == 0 else null


func set_tempo(pos: Vector4i, bpm: float) -> String:
	return run("set tempo", [{"k": "tempo", "pos": pos, "v": bpm}])


func add_tempo(pos: Vector4i, bpm: float) -> String:
	if _has_at(doc.tempos, pos):
		return "there is a tempo at %s already" % TkcPos.text(pos)
	return run("add tempo", [{"k": "tempo", "pos": pos, "v": bpm}])


func remove_tempo(pos: Vector4i) -> String:
	return run("remove tempo", [{"k": "tempo", "pos": pos, "v": null}])


## The tempo line at `from` moved to `to` (the first one stays at 1:0).
func move_tempo(from: Vector4i, to: Vector4i) -> String:
	return _do("move tempo", plan_move_tempo(from, to))


## What a command would change: {why, ops}. The changes are counted from the chart as it is now.
## `ops` is empty (and why "") when there is nothing to do. A drag puts a plan in with live_set.
func plan_move_tempo(from: Vector4i, to: Vector4i) -> Dictionary:
	var t = tempo_at_pos(from)
	if t == null:
		return _plan_no("there is no tempo line at %s" % TkcPos.text(from))
	if from == TkcPos.START:
		return _plan_no("the first tempo stays at 1:0 (change its BPM instead)")
	if from == to:
		return {"why": "", "ops": []}
	if _has_at(doc.tempos, to):
		return _plan_no("there is a tempo at %s already" % TkcPos.text(to))
	return {"why": "", "ops": [{"k": "tempo", "pos": to, "v": t.bpm}, {"k": "tempo", "pos": from, "v": null}]}


static func _plan_no(why: String) -> Dictionary:
	return {"why": why, "ops": []}


## runs a plan as one step
func _do(step_name: String, plan: Dictionary) -> String:
	if plan.why != "":
		return plan.why
	return run(step_name, plan.ops)


## A scroll line's speed: a line that is there keeps its curve, a new one is a step.
func set_scroll(pos: Vector4i, x: float) -> String:
	return run("set scroll", [{"k": "scroll", "pos": pos, "v": x}])


## A new scroll line (a step, or eased with `curve` [X1, Y1, X2, Y2]). Its spot must be free.
func add_scroll(pos: Vector4i, x: float, curve: Variant = null) -> String:
	if _has_at(doc.scrolls, pos):
		return "there is a scroll line at %s already" % TkcPos.text(pos)
	return run("add scroll", [{"k": "scroll", "pos": pos, "v": x, "curve": curve}])


func remove_scroll(pos: Vector4i) -> String:
	return run("remove scroll", [{"k": "scroll", "pos": pos, "v": null}])


## The scroll line at `from` moved to `to`, with its speed and curve.
func move_scroll(from: Vector4i, to: Vector4i) -> String:
	return _do("move scroll", plan_key(from, to, NAN))


## The key at `from` moved to `to` and/or given speed `x` (NAN: keeps its speed); its curve goes with it.
func plan_key(from: Vector4i, to: Vector4i, x: float) -> Dictionary:
	var s = scroll_at_pos(from)
	if s == null:
		return _plan_no("there is no scroll line at %s" % TkcPos.text(from))
	var v: float = s.x if is_nan(x) else x
	if from == to:
		if v == s.x:
			return {"why": "", "ops": []}
		return {"why": "", "ops": [{"k": "scroll", "pos": from, "v": v}]}
	if _has_at(doc.scrolls, to):
		return _plan_no("there is a scroll line at %s already" % TkcPos.text(to))
	return {"why": "", "ops": [{"k": "scroll", "pos": to, "v": v, "curve": s.get("curve")},
		{"k": "scroll", "pos": from, "v": null}]}


## The curve of the key at `pos` as a plan (see set_curve).
func plan_curve(pos: Vector4i, curve: Variant) -> Dictionary:
	var s = scroll_at_pos(pos)
	if s == null:
		return _plan_no("there is no scroll line at %s" % TkcPos.text(pos))
	return {"why": "", "ops": [{"k": "scroll", "pos": pos, "v": s.x, "curve": curve}]}


## A new scroll line at `pos` on the line as it runs now: the speed there (to 3 decimals). Inside an
## eased span the curve is cut in two there (de Casteljau, the numbers kept in 0..1), so the shape
## stays as near as the file's decimals allow. One undo step.
func insert_scroll(pos: Vector4i) -> String:
	if _has_at(doc.scrolls, pos):
		return "there is a scroll line at %s already" % TkcPos.text(pos)
	var i := doc.scroll_index_at(pos)
	if i < 0 or not doc.scrolls[i].has("curve"):
		var x := 1.0 if i < 0 else float(doc.scrolls[i].x)
		return run("add scroll key", [{"k": "scroll", "pos": pos, "v": x, "curve": null}])
	var a: Dictionary = doc.scrolls[i]
	var b: Dictionary = doc.scrolls[i + 1]
	var qa := doc.quarters_of(a.pos)
	var p := (doc.quarters_of(pos) - qa) / (doc.quarters_of(b.pos) - qa)
	var cut := TkcDoc.split_curve(a.curve, p)
	var x2 := TkcDoc.norm_decimal(String.num(a.x + (b.x - a.x) * cut.y, 3).to_float())
	if x2 < 1e-6:
		x2 = TkcDoc.norm_decimal(a.x + (b.x - a.x) * cut.y)
	return run("add scroll key", [{"k": "scroll", "pos": a.pos, "v": a.x, "curve": cut.left},
		{"k": "scroll", "pos": pos, "v": x2, "curve": cut.right}])


## A scroll line's curve: null a step, [X1, Y1, X2, Y2] eased (all from 0 to 1). The last line
## cannot be eased: there is nothing after it to run to.
func set_curve(pos: Vector4i, curve: Variant) -> String:
	return _do("set curve" if curve != null else "make a step", plan_curve(pos, curve))


## `linear` as a curve
static func linear_curve() -> Array:
	return [0.0, 0.0, 1.0, 1.0]


## What `ease` gives when it is picked for a line from the menu: a gentle in-and-out.
static func ease_curve() -> Array:
	return [0.42, 0.0, 0.58, 1.0]


## From bar `bar` on, num beats of 1/den. Refused when a position would fall past the end of
## its bar, or a pattern's notes would collide.
func set_meter(bar: int, num: int, den: int) -> String:
	return run("set meter", [{"k": "meter", "bar": bar, "v": Vector2i(num, den)}])


func add_meter(bar: int, num: int, den: int) -> String:
	for m in doc.meters:
		if m.bar == bar:
			return "there is a meter at bar %d already" % bar
	return set_meter(bar, num, den)


func remove_meter(bar: int) -> String:
	return run("remove meter", [{"k": "meter", "bar": bar, "v": null}])


## The meter at bar `from` moved to bar `to`: refused if `to` has one, or a position would fall
## past the end of its bar, or a pattern's notes would collide.
func move_meter(from: int, to: int) -> String:
	return _do("move meter", plan_move_meter(from, to))


func plan_move_meter(from: int, to: int) -> Dictionary:
	var at := -1
	for k in doc.meters.size():
		if doc.meters[k].bar == from:
			at = k
		if doc.meters[k].bar == to and from != to:
			return _plan_no("there is a meter at bar %d already" % to)
	if at < 0:
		return _plan_no("there is no meter line at bar %d" % from)
	if from == to:
		return {"why": "", "ops": []}
	var m: Dictionary = doc.meters[at]
	return {"why": "", "ops": [{"k": "meter", "bar": from, "v": null}, {"k": "meter", "bar": to, "v": Vector2i(m.num, m.den)}]}


func set_gogo(from: Vector4i, to: Vector4i) -> String:
	return run("set gogo", [{"k": "gogo", "from": from, "to": to}])


func add_gogo(from: Vector4i, to: Vector4i) -> String:
	for g in doc.gogos:
		if TkcPos.cmp(from, g.to) < 0 and TkcPos.cmp(g.from, to) < 0:
			return "that go-go would overlap the one at %s" % TkcPos.text(g.from)
	return run("add go-go", [{"k": "gogo", "from": from, "to": to}])


func remove_gogo(from: Vector4i) -> String:
	return run("remove go-go", [{"k": "gogo", "from": from, "to": null}])


## The go-go range that starts at `from` becomes new_from .. new_to (an end dragged, or the whole
## range moved). Refused if it would overlap another.
func move_gogo(from: Vector4i, new_from: Vector4i, new_to: Vector4i) -> String:
	return _do("move go-go", plan_move_gogo(from, new_from, new_to))


func plan_move_gogo(from: Vector4i, new_from: Vector4i, new_to: Vector4i) -> Dictionary:
	var i := TkcPos.lower_bound(doc.gogos, "from", from)
	if i >= doc.gogos.size() or doc.gogos[i].from != from:
		return _plan_no("there is no go-go starting at %s" % TkcPos.text(from))
	if from == new_from and doc.gogos[i].to == new_to:
		return {"why": "", "ops": []}
	return {"why": "", "ops": [{"k": "gogo", "from": from, "to": null}, {"k": "gogo", "from": new_from, "to": new_to}]}


func set_barline(bar: int, on: bool) -> String:
	return run("set barline", [{"k": "barline", "bar": bar, "on": on}])


func remove_barline(bar: int) -> String:
	return run("remove barline", [{"k": "barline", "bar": bar, "on": null}])


## The barline line at bar `from` moved to bar `to` (keeping off / on).
func move_barline(from: int, to: int) -> String:
	return _do("move barline", plan_move_barline(from, to))


func plan_move_barline(from: int, to: int) -> Dictionary:
	var p := Vector4i(from, 0, 0, 1)
	var i := TkcPos.lower_bound(doc.barlines, "pos", p)
	if i >= doc.barlines.size() or doc.barlines[i].pos != p:
		return _plan_no("there is no barline line at bar %d" % from)
	if from == to:
		return {"why": "", "ops": []}
	if _has_at(doc.barlines, Vector4i(to, 0, 0, 1)):
		return _plan_no("there is a barline line at bar %d already" % to)
	return {"why": "", "ops": [{"k": "barline", "bar": to, "on": doc.barlines[i].on}, {"k": "barline", "bar": from, "on": null}]}


## `end BAR`: the chart's bars run to BAR, or to the last note's bar if that is later.
func set_end(bar: int) -> String:
	for n in doc.notes:
		if n.pos.x > bar:
			return "the note at %s is after bar %d" % [TkcPos.text(n.pos), bar]
		if n.kind >= 4 and n.end.x > bar:
			return "the roll at %s ends after bar %d" % [TkcPos.text(n.pos), bar]
	doc._ensure_xp()
	for n in doc._xp:
		if n.pos.x > bar:
			return "pattern %s used at %s has a note at %s after bar %d" % [
				n.src, TkcPos.text(n.at), TkcPos.text(n.pos), bar]
		if n.kind >= 4 and n.end.x > bar:
			return "pattern %s used at %s has a roll ending at %s after bar %d" % [
				n.src, TkcPos.text(n.at), TkcPos.text(n.end), bar]
	return run("set end", [{"k": "end", "bar": bar}])


## Sets the end bar from the audio's length in samples: the bar holding the last sample.
## Notes after the audio's end are refused everywhere notes are added.
func end_from_audio(samples: int, rate: int = -1, offset: Variant = null) -> String:
	if samples < 0:
		return "samples cannot be negative"
	var r: int = doc.rate if rate <= 0 else rate
	if r <= 0:
		return "rate is a sample rate above 0"
	var off: int = doc.offset if offset == null else int(offset)
	var s_last := maxi(0, samples - 1)
	var t_last := (float(s_last) - float(off)) / float(r)
	var bar := doc.bar_holding_time(t_last)
	var dur := float(samples) / float(r)
	for n in doc.notes:
		if doc.time_of(n.pos) > dur or n.pos.x > bar:
			return "the note at %s is after the audio's end" % TkcPos.text(n.pos)
		if n.kind >= 4:
			if doc.time_of(n.end) > dur or n.end.x > bar:
				return "the roll at %s ends after the audio's end" % TkcPos.text(n.pos)
	doc._ensure_xp()
	for n in doc._xp:
		if doc.time_of(n.pos) > dur or n.pos.x > bar:
			return "pattern %s used at %s has a note at %s after the audio's end" % [
				n.src, TkcPos.text(n.at), TkcPos.text(n.pos)]
		if n.kind >= 4:
			if doc.time_of(n.end) > dur or n.end.x > bar:
				return "pattern %s used at %s has a roll ending at %s after the audio's end" % [
					n.src, TkcPos.text(n.at), TkcPos.text(n.end)]
	return run("set end from audio", [{"k": "end", "bar": bar, "samples": samples}])


func remove_end() -> String:
	return run("remove end", [{"k": "end", "bar": null}])


# ---------- structure ----------

## A section of bars from..to (a section already starting at `from` is replaced).
func set_section(label: String, from: int, to: int) -> String:
	return run("set section", [{"k": "section", "from": from, "v": {"label": label, "to": to}}])


func remove_section(from: int) -> String:
	return run("remove section", [{"k": "section", "from": from, "v": null}])


func add_section(label: String, from: int, to: int) -> String:
	for sec in doc.sections:
		if sec.from == from:
			return "there is a section starting at bar %d already" % from
	return set_section(label, from, to)


func rename_section(from: int, label: String) -> String:
	for sec in doc.sections:
		if sec.from == from:
			return run("rename section", [{"k": "section", "from": from, "v": {"label": label, "to": sec.to}}])
	return "there is no section starting at bar %d" % from


## The section that starts at bar `from` becomes bars new_from..new_to (moved, or an end dragged).
func move_section(from: int, new_from: int, new_to: int) -> String:
	return _do("move section", plan_move_section(from, new_from, new_to))


func plan_move_section(from: int, new_from: int, new_to: int) -> Dictionary:
	for sec in doc.sections:
		if sec.from == from:
			if from == new_from and sec.to == new_to:
				return {"why": "", "ops": []}
			return {"why": "", "ops": [{"k": "section", "from": from, "v": null},
				{"k": "section", "from": new_from, "v": {"label": sec.label, "to": new_to}}]}
	return _plan_no("there is no section starting at bar %d" % from)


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


# ---------- patterns as blocks (the blueprint UI's commands) ----------
## A pattern is short (`grid`, `cells`) or a block (notes at offsets in beats): see TkcDoc. The
## commands below make blocks. Every one is a single undo step and says why when it refuses.

## A name no pattern has: "blueprint 1", "blueprint 2" ...
func fresh_pattern_name(base := "blueprint") -> String:
	var n := 1
	while doc._pattern_index("%s %d" % [base, n]) >= 0:
		n += 1
	return "%s %d" % [base, n]


## Replaces a pattern's notes, offsets in beats (TkcBlock: [{off, kind, end_off, hits}], the
## shape of copy_notes' clips); every use follows, and the change is refused when one would no
## longer fit. A short pattern becomes a block.
func set_pattern_notes(pname: String, notes: Array) -> String:
	if notes.is_empty():
		return "a pattern needs at least one note"
	return run("change pattern", [{"k": "pattern", "name": pname, "v": {"grid": 0, "notes": notes}}])


## A pattern made from written notes: `positions` (the selection) leave the chart's notes, the
## pattern gets them as its notes, and, with `use_it`, one use puts them back where they were.
## RULE: the offsets are counted from `anchor`, which is the selection's FIRST NOTE unless a
## position is given (a bar selection passes its first bar's start: the pattern then keeps the
## room before its first note, and a use at a bar start lines up with the bars). The use goes
## at the anchor. A name of "" makes one (fresh_pattern_name). The pattern is a block.
func make_pattern(pname: String, positions: Array, anchor := TkcPos.NONE, use_it := true) -> String:
	var got: Array = []
	for p in positions:
		var n = note_at(p)
		if n == null:
			var from = doc.use_at_note(p)
			if from != null:
				return "the note at %s comes from pattern %s (used at %s): it is not a written note" % [
					TkcPos.text(p), from.src, TkcPos.text(from.at)]
			return "there is no note at %s" % TkcPos.text(p)
		got.append(n)
	if got.is_empty():
		return "select some notes first"
	TkcPos.sort_by(got, "pos")
	var uniq: Array = []
	for n in got:
		if uniq.is_empty() or TkcPos.cmp(uniq[uniq.size() - 1].pos, n.pos) != 0:
			uniq.append(n)
	got = uniq
	var from_at: Vector4i = got[0].pos if TkcPos.is_none(anchor) else anchor
	if TkcPos.cmp(from_at, got[0].pos) > 0:
		return "the pattern would start at %s, after its first note at %s" % [
			TkcPos.text(from_at), TkcPos.text(got[0].pos)]
	if pname == "":
		pname = fresh_pattern_name()
	var pre := _bar_beats()
	var base := _beats_at(pre, from_at)
	var notes: Array = []
	for n in got:
		var off := _beats_between(_beats_at(pre, n.pos), base)
		var end := TkcBlock.ZERO
		if n.kind >= 4:
			end = _beats_between(_beats_at(pre, n.end), base)
		for o in [off, end]:
			if TkcBlock.off_why(o) != "":
				return "the note at %s is too far from %s to be an offset the file can write" % [
					TkcPos.text(n.pos), TkcPos.text(from_at)]
		notes.append(TkcBlock.note(off, n.kind, end, n.hits))
	var ops: Array = []
	for n in got:
		ops.append({"k": "note", "pos": n.pos, "note": null})
	ops.append({"k": "pattern", "name": pname, "v": {"grid": 0, "notes": notes}})
	if use_it:
		ops.append({"k": "use", "name": pname, "pos": from_at, "on": true})
	return run("make pattern", ops)


## The pattern placed at `pos` (it may run past its row, section or bar: it simply continues).
func place_use(pname: String, pos: Vector4i) -> String:
	return run("place pattern", [{"k": "use", "name": pname, "pos": pos, "on": true}])


## A use of the pattern moved from one position to another (refused, and nothing moves, if its
## notes would not fit at the new one; its own notes at the old place do not count).
func move_use(pname: String, from: Vector4i, to: Vector4i) -> String:
	if from == to:
		return "the pattern is at %s already" % TkcPos.text(to)
	return run("move pattern", [{"k": "use", "name": pname, "pos": from, "on": false},
		{"k": "use", "name": pname, "pos": to, "on": true}])


## One use taken away; its notes go with it.
func remove_use(pname: String, pos: Vector4i) -> String:
	return run("remove use", [{"k": "use", "name": pname, "pos": pos, "on": false}])


## One use turned into plain notes: the use goes, its notes stay where they are as written
## notes (the pattern and its other uses are untouched). Refused when a note's position cannot
## be written (a fraction with a denominator over 192, from stacked grids).
func unlink_use(pname: String, pos: Vector4i) -> String:
	var p = doc.pattern_named(pname)
	if p == null:
		return "no pattern is named '%s'" % pname
	if TkcOps._use_index(p.uses, pos) >= p.uses.size() or p.uses[TkcOps._use_index(p.uses, pos)] != pos:
		return "pattern %s is not used at %s" % [pname, TkcPos.text(pos)]
	var temp: Array = []
	var err := TkcCheck.Err.new()
	err.lines = false
	TkcCheck.expand_use(p, pos, doc.beats_table(), temp, 0, err)
	var ops: Array = [{"k": "use", "name": pname, "pos": pos, "on": false}]
	for n in temp:
		if not TkcPos.writable(n.pos) or (n.kind >= 4 and not TkcPos.writable(n.end)):
			return "the note at %s cannot be a written note: its position has a fraction the file cannot write" % TkcPos.text(n.pos)
		ops.append({"k": "note", "pos": n.pos, "note": TkcDoc.note(n.pos, n.kind, n.end, n.hits)})
	return run("unlink pattern", ops)


## The use that a pattern note at `pos` belongs to, unlinked (see unlink_use).
func unlink_note(pos: Vector4i) -> String:
	var from = doc.use_at_note(pos)
	if from == null:
		return "there is no pattern note at %s" % TkcPos.text(pos)
	return unlink_use(from.src, from.at)


## A pattern copied in from a blueprint file (TkbDoc): a block, named by the blueprint's
## `name` (or `as_name`); from then on it is the chart's own.
func import_blueprint(bp: TkbDoc, as_name := "") -> String:
	var why := bp.validate()
	if why != "":
		return why
	var pname := as_name if as_name != "" else bp.name
	if doc._pattern_index(pname) >= 0:
		return "a pattern is named '%s' already" % pname
	if bp.notes.is_empty():
		return "the blueprint has no notes"
	return run("copy blueprint in", [{"k": "pattern", "name": pname, "v": {"grid": 0, "notes": bp.notes}}])


## A pattern copied out as a blueprint file's content (not an edit): {ok, bp, why}. `bp_name`
## defaults to the pattern's name, the creator is the chart's. The blueprint gets a new id.
func pattern_to_blueprint(pname: String, bp_name := "") -> Dictionary:
	var p = doc.pattern_named(pname)
	if p == null:
		return {"ok": false, "bp": null, "why": "no pattern is named '%s'" % pname}
	var bp := TkbDoc.from_pattern(p, bp_name if bp_name != "" else pname, doc.creator)
	var why := bp.validate()
	return {"ok": why == "", "bp": bp if why == "" else null, "why": why}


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
	if doc.end_bar != null and at_bar + span - 1 > doc.end_bar:
		return "the bars would run past the end at bar %d" % doc.end_bar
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


# ---------- sections mode: swap and copy whole bars ----------

## Swaps bar `a` and bar `b` (each takes its contents and its length with it; bars between shift
## by the difference in length). One undo step.
func swap_bars(a: int, b: int) -> String:
	return swap_runs(a, a, b, b)


## Swaps two runs of bars: a1..a2 and b1..b2. Each bar takes its contents and length with it.
## One undo step.
func swap_runs(a1: int, a2: int, b1: int, b2: int) -> String:
	return run("swap runs" if a1 != a2 or b1 != b2 else "swap bars", [
		{"k": "swap_runs", "a1": a1, "a2": a2, "b1": b1, "b2": b2}
	])


## In SECTIONS mode: copies a bar or a run of bars to `dst_bar`, carrying EVERYTHING in the bar:
## notes, pattern uses, scroll keys and curves, go-go, barline, meter. Pasting over bars replaces
## what was there. One undo step. Takes (from, to, dst_bar) or (src_range, dst_bar).
func copy_bars_all(src_a: Variant, src_b: Variant = null, dst_bar: Variant = null) -> String:
	var from_bar := 0
	var to_bar := 0
	var dst := 0
	if dst_bar != null:
		from_bar = int(src_a)
		to_bar = int(src_b)
		dst = int(dst_bar)
	elif src_a is Vector2i:
		from_bar = src_a.x
		to_bar = src_a.y
		dst = int(src_b)
	elif src_a is Array and (src_a as Array).size() >= 2:
		from_bar = int(src_a[0])
		to_bar = int(src_a[1])
		dst = int(src_b)
	else:
		return "copy_bars_all takes (from, to, dst_bar) or (src_range, dst_bar)"

	var span := to_bar - from_bar + 1
	var dst_end := dst + span - 1
	if from_bar < 1 or to_bar < from_bar or to_bar >= TkcPos.BAR_CAP or dst < 1 or dst_end >= TkcPos.BAR_CAP:
		return "bars run from 1 to %d" % (TkcPos.BAR_CAP - 1)
	if doc.end_bar != null and (to_bar > doc.end_bar or dst_end > doc.end_bar):
		return "the bars would run past the end at bar %d" % doc.end_bar

	for n in doc.notes:
		if n.kind >= 4 and n.pos.x >= from_bar and n.pos.x <= to_bar and n.end.x > to_bar:
			return "the roll at %s ends in bar %d, outside the copied bars (%d-%d)" % [
				TkcPos.text(n.pos), n.end.x, from_bar, to_bar]

	var err := TkcCheck.Err.new()
	err.lines = false
	var beats := doc.beats_table()
	for p in doc.patterns:
		for at in p.uses:
			if at.x >= from_bar and at.x <= to_bar:
				var temp: Array = []
				TkcCheck.expand_use(p, at, beats, temp, 0, err)
				for en in temp:
					var ex: int = en.end.x if en.kind >= 4 else en.pos.x
					if en.pos.x > to_bar or ex > to_bar:
						return "pattern %s (used at %s) spills past bar %d: cannot copy across its boundary" % [
							p.name, TkcPos.text(at), to_bar]

	for i in doc.scrolls.size():
		var s: Dictionary = doc.scrolls[i]
		if s.has("curve") and i + 1 < doc.scrolls.size():
			var p1: int = s.pos.x
			var p2: int = doc.scrolls[i + 1].pos.x
			if (p1 >= from_bar and p1 <= to_bar and p2 > to_bar) or (p1 < from_bar and p2 >= from_bar and p2 <= to_bar):
				return "the eased scroll at %s runs to %s across the edge of the copied bars" % [
					TkcPos.text(s.pos), TkcPos.text(doc.scrolls[i + 1].pos)]

	for g in doc.gogos:
		var gf: int = g.from.x
		var gt: int = g.to.x if (g.to.y > 0 or g.to.z > 0) else g.to.x - 1
		if (gf <= to_bar and gt > to_bar and gf >= from_bar) or (gf < from_bar and gt >= from_bar and gt <= to_bar):
			return "the go-go at %s-%s spans the edge of the copied bars: trim it to the bar edge first" % [
				TkcPos.text(g.from), TkcPos.text(g.to)]

	for sec in doc.sections:
		if (sec.from < dst and sec.to >= dst and sec.to <= dst_end) or (sec.from >= dst and sec.from <= dst_end and sec.to > dst_end):
			return "section '%s' (bars %d-%d) crosses the boundary of the replaced destination bars: adjust it first" % [
				sec.label, sec.from, sec.to]

	var src_slice := TkcOps._slice_state(doc, from_bar, to_bar)
	var op := {
		"k": "copy_bars",
		"src_from": from_bar,
		"src_to": to_bar,
		"dst": dst,
		"src_slice": src_slice,
	}
	return run("copy bars all", [op])


## Clip containing everything in the bar range [from, to] for SECTIONS mode.
func copy_bars_all_clip(from: int, to: int) -> Dictionary:
	return {
		"from": from,
		"to": to,
		"slice": TkcOps._slice_state(doc, from, to),
	}


## Pastes a SECTIONS mode clip (everything in the bar) at `at_bar`. Replaces what was there.
func paste_bars_all(clip: Dictionary, at_bar: int) -> String:
	return copy_bars_all(clip.from, clip.to, at_bar)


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
		if doc.end_bar != null and q.x > doc.end_bar:
			return "the note at %s is after the end at bar %d" % [TkcPos.text(q), doc.end_bar]
		if doc.audio_samples != null and doc.rate > 0 and doc.time_of(q) > float(doc.audio_samples) / float(doc.rate):
			return "the note at %s is after the audio's end" % TkcPos.text(q)
		var e := TkcPos.NONE
		if c.kind >= 4:
			e = TkcPos.add(at, c.end_off.x, c.end_off.y, beats)
			if TkcPos.is_none(e):
				return "the roll would run past bar %d" % (TkcPos.BAR_CAP - 1)
			if doc.end_bar != null and e.x > doc.end_bar:
				return "the roll at %s ends after the end at bar %d" % [TkcPos.text(q), doc.end_bar]
			if doc.audio_samples != null and doc.rate > 0 and doc.time_of(e) > float(doc.audio_samples) / float(doc.rate):
				return "the roll at %s ends after the audio's end" % TkcPos.text(q)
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
