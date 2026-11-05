class_name MakerBp
extends RefCounted
## What the mouse does with blueprints: every action is one TkcEdit command (one undo step) and
## answers "" (done) or the reason it was refused (nothing changed). No drawing, no input in here,
## so a probe can run all of it. (A blueprint is a pattern of the chart: a block of notes at
## offsets in beats; the chart's uses of it are linked. The global shelf is files, TkbFile.)
##
##   var b := MakerBp.new(session.edit)
##   b.drop_song("verse fill", pos, false)       # a linked use (true: plain written notes)
##   b.drop_global(tkb_doc, pos, false)          # copied into the chart if it is not there, then a use
##   b.make(hand.picked)                         # the selected notes become a blueprint (and a use)
##   b.unlink(use)  b.remove(use)  b.rename(old, new)  b.delete(name, "unlink" | "remove" | "")
##   b.begin_edit(name) ... b.edit_place(pos, snap, cells) ... b.end_edit()   # edit in place
##
## A "use" is {name, at, z, zone, pi}: where it starts, where its last note ends, where its edit zone
## ends (the end of the bar its last note is in) and its pattern's index (its tint).

var edit: TkcEdit
var doc: TkcDoc
var editing := ""  ## the blueprint being edited in place, "" for none


func _init(e: TkcEdit) -> void:
	edit = e
	doc = e.doc


# ---------- what the chart has ----------

## Every use in the chart, in time order: {name, at, z, zone, pi}. `z` is the end of its last note
## (a roll's end counts), `zone` the start of the bar after it (the end of a roll that ends on a
## bar line): the stretch a click edits it in, while it is being edited.
static func uses(d: TkcDoc) -> Array:
	var index := {}
	for i in d.patterns.size():
		index[d.patterns[i].name] = i
	var seen := {}
	var out: Array = []
	for n in d.pattern_notes():
		var key := "%s\n%s" % [n.src, TkcPos.text(n.at)]
		var z: Vector4i = n.end if n.kind >= TkcCheck.KIND_ROLL else n.pos
		var ends: bool = n.kind >= TkcCheck.KIND_ROLL and z.y == 0 and z.z == 0
		var zone := Vector4i(mini(z.x + (0 if ends else 1), TkcPos.BAR_CAP - 1), 0, 0, 1)
		if not seen.has(key):
			seen[key] = out.size()
			out.append({"name": n.src, "at": n.at, "z": z, "zone": zone, "pi": index.get(n.src, 0)})
			continue
		var u: Dictionary = out[seen[key]]
		if TkcPos.cmp(z, u.z) > 0:
			u.z = z
		if TkcPos.cmp(zone, u.zone) > 0:
			u.zone = zone
	TkcPos.sort_by(out, "at")
	return out


## A pattern's notes in the chart (a use of them at `at`), as the chart's notes: [{pos, kind, end,
## hits}] (short when the use runs past the last bar).
static func expand(d: TkcDoc, notes: Array, at: Vector4i) -> Array:
	var temp: Array = []
	var err := TkcCheck.Err.new()
	err.lines = false
	TkcCheck.expand_use(TkcDoc.make_pattern("-", 0, "", notes), at, d.beats_table(), temp, 0, err)
	return temp


## Why a use of `notes` at `at` would not fit (the model's own rule for a use), or "". For the
## ghost: the drop itself is asked of the model and its refusal is what is shown.
static func fit_why(d: TkcDoc, notes: Array, at: Vector4i) -> String:
	var temp := expand(d, notes, at)
	if temp.size() != notes.size():
		return "it would run past bar %d" % (TkcPos.BAR_CAP - 1)
	return TkcOps.fit_why(d, temp, "the blueprint at %s" % TkcPos.text(at))


## beats from `from` to `p` (p not before from), exact: Vector2i
func beats_from(from: Vector4i, p: Vector4i) -> Vector2i:
	var pre := edit._bar_beats()
	return TkcEdit._beats_between(TkcEdit._beats_at(pre, p), TkcEdit._beats_at(pre, from))


## the notes of a pattern, or [] for none
func notes_of(pname: String) -> Array:
	var p = doc.pattern_named(pname)
	return [] if p == null else p.notes


## a name no pattern has: the base, or "base 2", "base 3" ...
func unique_name(base: String) -> String:
	if doc.pattern_named(base) == null:
		return base
	var n := 2
	while doc.pattern_named("%s %d" % [base, n]) != null:
		n += 1
	return "%s %d" % [base, n]


## the chart's pattern that has exactly these notes (the one named `prefer` first), or ""
func same_notes(notes: Array, prefer: String) -> String:
	var p = doc.pattern_named(prefer)
	if p != null and TkcDoc._same(p.notes, notes):
		return prefer
	for q in doc.patterns:
		if TkcDoc._same(q.notes, notes):
			return q.name
	return ""


# ---------- dropping ----------

## A blueprint of the song placed at `pos`: a linked use, or (copy) its notes written there.
func drop_song(pname: String, pos: Vector4i, copy: bool) -> String:
	if copy:
		return edit.paste_notes(notes_of(pname), pos)
	return edit.place_use(pname, pos)


## A blueprint of the global shelf placed at `pos`. A copy is its notes written there. Else it is
## first copied into the chart (not again when the chart has these notes already), then used:
## one step. A refused drop imports nothing.
func drop_global(bp: TkbDoc, pos: Vector4i, copy: bool) -> String:
	if copy:
		return edit.paste_notes(bp.notes, pos)
	var why := fit_why(doc, bp.notes, pos)
	if why != "":
		return why
	var have := same_notes(bp.notes, bp.name)
	var before := doc.clone()
	edit.begin_group("place blueprint")
	var pname := have
	if have == "":
		pname = unique_name(bp.name)
		why = edit.import_blueprint(bp, pname)
	if why == "":
		why = edit.place_use(pname, pos)
	edit.end_group()
	return _undone_if_partial(why, before)


## A blueprint of the global shelf copied into the chart, not placed. {why, name}
func import_global(bp: TkbDoc) -> Dictionary:
	var have := same_notes(bp.notes, bp.name)
	if have != "":
		return {"why": "", "name": have, "had": true}
	var pname := unique_name(bp.name)
	return {"why": edit.import_blueprint(bp, pname), "name": pname, "had": false}


## a compound step that failed half way: what it did is undone (nothing is left of it)
func _undone_if_partial(why: String, before: TkcDoc) -> String:
	if why != "" and not doc.equals(before):
		edit.undo()
	return why


## The notes (their positions) made a blueprint, with a use where they were; its name is
## `pname` or the next free "blueprint N". The first note is the blueprint's start.
func make(positions: Array, pname := "") -> String:
	return edit.make_pattern(pname, positions)


# ---------- uses ----------

func unlink(u: Dictionary) -> String:
	return edit.unlink_use(u.name, u.at)


func remove(u: Dictionary) -> String:
	return edit.remove_use(u.name, u.at)


## every use of a pattern: its positions
func uses_of(pname: String) -> Array:
	var p = doc.pattern_named(pname)
	return [] if p == null else (p.uses as Array).duplicate()


## the given uses of one blueprint taken away: one step
func remove_all(pname: String, ats: Array) -> String:
	if ats.is_empty():
		return "no use is selected"
	return edit.unuse_pattern(pname, ats)


func rename(old: String, new: String) -> String:
	new = new.strip_edges()
	if new == old:
		return ""
	return edit.rename_pattern(old, new)


## How many uses a blueprint has.
func use_count(pname: String) -> int:
	var p = doc.pattern_named(pname)
	return 0 if p == null else p.uses.size()


## A blueprint deleted. With uses: `how` "unlink" turns each into written notes, "remove" takes
## them away (their notes go too); one step. Without uses `how` is ignored.
func delete(pname: String, how: String) -> String:
	var ats := uses_of(pname)
	if ats.is_empty():
		return edit.remove_pattern(pname)
	if how != "unlink" and how != "remove":
		return "pattern %s is used %d times" % [pname, ats.size()]
	var before := doc.clone()
	edit.begin_group("delete blueprint")
	var why := ""
	for at in ats:
		why = edit.unlink_use(pname, at) if how == "unlink" else edit.remove_use(pname, at)
		if why != "":
			break
	if why == "":
		why = edit.remove_pattern(pname)
	edit.end_group()
	return _undone_if_partial(why, before)


# ---------- the global shelf (files) ----------

## A song blueprint saved on the global shelf: {why, path}. `bp_name` "" keeps its name.
func save_global(pname: String, bp_name := "", dir := TkbFile.DIR) -> Dictionary:
	var r := edit.pattern_to_blueprint(pname, bp_name)
	if not r.ok:
		return {"why": r.why, "path": ""}
	return TkbFile.store(r.bp, dir)


## The selected notes saved on the global shelf as `bp_name`: {why, path}. The first note is the
## blueprint's start.
func save_notes_global(positions: Array, bp_name: String, dir := TkbFile.DIR) -> Dictionary:
	var clip := edit.copy_notes(positions)
	if clip.is_empty():
		return {"why": "select some written notes first", "path": ""}
	var b := TkbDoc.new()
	b.id = TkcNew.new_id()
	b.name = bp_name.strip_edges()
	b.creator = doc.creator
	b.notes = clip
	return TkbFile.store(b, dir)


# ---------- editing in place ----------

func begin_edit(pname: String) -> String:
	if doc.pattern_named(pname) == null:
		return "no pattern is named '%s'" % pname
	editing = pname
	return ""


func end_edit() -> void:
	editing = ""


## The use of the blueprint being edited whose edit zone holds `p` (a click there changes the
## blueprint), or null.
func zone_use(p: Vector4i) -> Variant:
	if editing == "":
		return null
	for u in uses(doc):
		if u.name == editing and TkcPos.cmp(p, u.at) >= 0 and TkcPos.cmp(p, u.zone) < 0:
			return u
	return null


func _not_inside() -> String:
	return "click inside a use of %s (its tinted stretch) to change it" % editing


## The blueprint's notes with `add` among them, offsets counted from the use `u`. (Whether they
## fit, the other uses included, is the model's to say.)
func _with(add: Array) -> Array:
	var notes: Array = notes_of(editing).duplicate(true)
	notes.append_array(add)
	return notes


## The brush's cells at 1/snap of a beat, the first at `pos`, added to the blueprint.
func edit_place(pos: Vector4i, snap: int, cells: String) -> String:
	var u = zone_use(pos)
	if u == null:
		return _not_inside()
	cells = TkcEdit.clean_cells(cells)
	var beats := doc.beats_table()
	var kinds := MakerBrush.kinds(cells)
	var add: Array = []
	for i in kinds.size():
		if kinds[i] == MakerBrush.REST:
			continue
		var q := TkcPos.add(pos, i, snap, beats)
		if TkcPos.is_none(q):
			return "the brush runs past bar %d" % (TkcPos.BAR_CAP - 1)
		add.append(TkcBlock.note(beats_from(u.at, q), kinds[i]))
	if add.is_empty():
		return "the brush has no notes"
	return edit.set_pattern_notes(editing, _with(add))


## A roll (big), or a balloon of `hits`, from a to b, added to the blueprint.
func edit_span(tool: String, a: Vector4i, b: Vector4i, big: bool, hits: int) -> String:
	var u = zone_use(a)
	if u == null:
		return _not_inside()
	if TkcPos.cmp(b, a) <= 0:
		return "drag to the right (or down) to make it longer than nothing"
	var kind := TkcCheck.KIND_BALLOON if tool == "balloon" else (TkcCheck.KIND_ROLL_BIG if big else TkcCheck.KIND_ROLL)
	var n := TkcBlock.note(beats_from(u.at, a), kind, beats_from(u.at, b), maxi(hits, 1) if tool == "balloon" else 0)
	return edit.set_pattern_notes(editing, _with([n]))


## which of the blueprint's notes a chart note is (by its offset), or -1
func _index_of(note: Dictionary) -> int:
	var off := beats_from(note.at, note.pos)
	var notes := notes_of(editing)
	for i in notes.size():
		if TkcBlock.cmp(notes[i].off, off) == 0:
			return i
	return -1


## a note of a use taken out of the blueprint (every use loses it)
func edit_erase(note: Dictionary) -> String:
	if note.get("src", "") != editing:
		return "only the notes of %s change now: Esc or Enter first" % editing
	var i := _index_of(note)
	if i < 0:
		return "that note is not in %s any more" % editing
	var notes: Array = notes_of(editing).duplicate(true)
	notes.remove_at(i)
	return edit.set_pattern_notes(editing, notes)


## a balloon of the blueprint, found by where it starts in a use, takes `hits`
func edit_hits(u_at: Vector4i, pos: Vector4i, hits: int) -> String:
	var off := beats_from(u_at, pos)
	var notes: Array = notes_of(editing).duplicate(true)
	for n in notes:
		if TkcBlock.cmp(n.off, off) == 0 and n.kind == TkcCheck.KIND_BALLOON:
			n.hits = maxi(hits, 1)
			return edit.set_pattern_notes(editing, notes)
	return "there is no balloon at %s" % TkcPos.text(pos)
