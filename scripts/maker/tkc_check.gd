class_name TkcCheck
extends RefCounted
## What a chart needs once all its lines are known (game/CHART_FORMAT.md sections 3 to 6b):
## beats inside their bars, timing lines in order and apart, patterns expanded, notes apart.
## A port of core/chart/chart_tkc_fix.c, so the maker's reader and the doc's own validation
## refuse exactly what the core refuses, at the same line.

const NOTE_CAP := 20480  ## the core's chart caps (state_chart.h, chart_internal.h)
const TEMPO_CAP := 2048
const SCROLL_CAP := 2048
const BARLINE_CAP := 1024
const GOGO_CAP := 1024
const SECTION_CAP := 256
const PATTERN_CAP := 256
const CELL_CAP := 16384
const USE_CAP := 4096
const METER_MAX := 1000  ## a meter's NUM and DEN

const KIND_DON := 0
const KIND_KA := 1
const KIND_DON_BIG := 2
const KIND_KA_BIG := 3
const KIND_ROLL := 4
const KIND_ROLL_BIG := 5
const KIND_BALLOON := 6


## The first error found, the lowest line's (the core keeps the error of the lowest line, so a
## check that runs after the whole file is read still names the first line that broke a rule).
## With `lines` false (the doc's own checks) there are no line numbers: the first error stays.
class Err:
	extends RefCounted
	var failed := false
	var line := 0
	var text := ""
	var lines := true
	var is_cap := false  ## the recorded error is a cap's: it has an order (a line) but none to show
	var kind_name := "Oni"  ## for a cap's wording

	func _begin(at: int) -> bool:
		if failed and at >= line:
			return false
		failed = true
		line = at
		is_cap = false
		return true

	func fail(at: int, what: String) -> void:
		if _begin(at):
			text = ("line %d: %s" % [at, what]) if lines else what

	## `detail` is added only to the doc's own messages (no line numbers): who is involved
	func fail_pos(at: int, what: String, p: Vector4i, detail := "") -> void:
		fail(at, what + " " + TkcPos.text(p) + (" (" + detail + ")" if detail != "" and not lines else ""))

	## "course 'Oni' has more than 20480 notes": a cap names no line
	func fail_cap(at: int, what: String, cap: int) -> void:
		if _begin(at):
			is_cap = true
			text = "course '%s' has more than %d %s" % [kind_name, cap, what]


## The beats of every bar: table[bar] for bar 1 .. BAR_CAP - 1 (default 4), from the meter
## lines in any order. Two meters for one bar are an error at the later line.
static func beats_table(meters: Array, err: Err) -> PackedInt32Array:
	var table := PackedInt32Array()
	table.resize(TkcPos.BAR_CAP + 1)
	table.fill(4)
	var sorted := meters.duplicate()
	sorted.sort_custom(func(a, b): return a.bar < b.bar or (a.bar == b.bar and a.get("line", 0) < b.get("line", 0)))
	var kept: Array = []
	for i in sorted.size():
		if i > 0 and sorted[i - 1].bar == sorted[i].bar:
			err.fail(sorted[i].get("line", 0), "two meters for one bar")
		else:
			kept.append(sorted[i])
	for i in kept.size():
		var to: int = kept[i + 1].bar if i + 1 < kept.size() else TkcPos.BAR_CAP + 1
		for b in range(kept[i].bar, to):
			table[b] = kept[i].num
	return table


static func _pos_in_bar(beats: PackedInt32Array, p: Vector4i, line: int, err: Err) -> void:
	if p.y >= beats[p.x]:
		err.fail_pos(line, "beat past the end of its bar:", p)


static func _sorted_events(list: Array, key: String, what: String, err: Err) -> void:
	TkcPos.sort_by(list, key)
	for i in range(1, list.size()):
		if TkcPos.cmp(list[i - 1][key], list[i][key]) == 0:
			err.fail_pos(list[i].get("line", 0), what, list[i][key])


## The whole check. `c` holds, in the order they were written (each item may carry a `line`):
##   meters [{bar, num, den}], tempos [{pos, bpm}], scrolls [{pos, x, curve?}], barlines [{pos, on}],
##   gogos [{from, to}], notes [{pos, kind, end, hits}], patterns [{name, notes}],
##   uses [{name, pos}], notes_open, last_line.
## Sorts tempos, scrolls and barlines in place. Returns {beats, all}: the beats table, and
## every note, explicit and expanded, in time order. Each expanded one has `src` (its
## pattern's name) and `at` (the use's position); an explicit one has no `src`. Look at
## `err.failed` before using them.
static func fix(c: Dictionary, err: Err) -> Dictionary:
	var beats := beats_table(c.meters, err)
	# 2. every position's beat must be inside its bar
	for n in c.notes:
		_pos_in_bar(beats, n.pos, n.get("line", 0), err)
		if n.kind >= KIND_ROLL:
			_pos_in_bar(beats, n.end, n.get("line", 0), err)
	for t in c.tempos:
		_pos_in_bar(beats, t.pos, t.get("line", 0), err)
	for s in c.scrolls:
		_pos_in_bar(beats, s.pos, s.get("line", 0), err)
	for b in c.barlines:
		_pos_in_bar(beats, b.pos, b.get("line", 0), err)
	for g in c.gogos:
		_pos_in_bar(beats, g.from, g.get("line", 0), err)
		_pos_in_bar(beats, g.to, g.get("line", 0), err)
	for u in c.uses:
		_pos_in_bar(beats, u.pos, u.get("line", 0), err)
	# 3. timing lines in position order, two at one position are an error, a tempo at 1:0
	_sorted_events(c.tempos, "pos", "two tempo lines at", err)
	_sorted_events(c.scrolls, "pos", "two scroll lines at", err)
	if not c.scrolls.is_empty() and c.scrolls[c.scrolls.size() - 1].has("curve"):
		var last: Dictionary = c.scrolls[c.scrolls.size() - 1]
		err.fail(last.get("line", 0), "an eased scroll needs a later scroll line")
	_sorted_events(c.barlines, "pos", "two barline lines at", err)
	if c.tempos.is_empty() or TkcPos.cmp(c.tempos[0].pos, TkcPos.START) != 0:
		err.fail(c.last_line, "no tempo at 1:0")
	if not c.notes_open:
		err.fail(c.last_line, "no 'notes' line")
	# 4. the uses become notes
	var all: Array = c.notes.duplicate()
	_expand(c, beats, all, err)
	# 5. in time order, then each against the ones before it
	TkcPos.sort_by(all, "pos")
	_notes_apart(all, err)
	return {"beats": beats, "all": all}


static func cell_kind(cell: String) -> int:
	match cell:
		"d":
			return KIND_DON
		"k":
			return KIND_KA
		"D":
			return KIND_DON_BIG
	return KIND_KA_BIG


## The notes of one use of a pattern (its `notes`, see TkcBlock): each at its offset in beats
## from `at`, over the bars' own beats; a roll's or balloon's end the same. Appends to `out`;
## false when it would leave the last bar or pass the note cap (`cap_line`: the line to blame;
## an error is raised on `err`).
static func expand_use(p: Dictionary, at: Vector4i, beats: PackedInt32Array, out: Array,
		cap_line: int, err: Err) -> bool:
	for n in p.notes:
		if out.size() >= NOTE_CAP:
			err.fail_cap(cap_line, "notes", NOTE_CAP)
			return false
		var q := TkcPos.add(at, n.off.x, n.off.y, beats)
		var e := TkcPos.NONE
		if n.kind >= KIND_ROLL and not TkcPos.is_none(q):
			e = TkcPos.add(at, n.end_off.x, n.end_off.y, beats)
		if TkcPos.is_none(q) or (n.kind >= KIND_ROLL and TkcPos.is_none(e)):
			err.fail_cap(cap_line, "measures", TkcPos.BAR_CAP - 1)
			return false
		out.append({"pos": q, "kind": n.kind, "end": e, "hits": n.hits,
			"line": cap_line, "src": p.name, "at": at})
	return true


## A use of a pattern that is not there is an error, unless something failed already (that
## line may have been the pattern).
static func _expand(c: Dictionary, beats: PackedInt32Array, all: Array, err: Err) -> void:
	var by_name := {}
	for p in c.patterns:
		if not by_name.has(p.name):
			by_name[p.name] = p
	for u in c.uses:
		var p = by_name.get(u.name)
		if p == null:
			if not err.failed:
				err.fail(u.get("line", 0), "no pattern is named '%s'" % u.name)
			continue
		if not expand_use(p, u.pos, beats, all, u.get("line", 0), err):
			return


## Two notes at one position, or a note inside a roll or balloon (after its start, before its
## end: a note may stand at the end itself). The error names the line written later of the two.
static func _notes_apart(all: Array, err: Err) -> void:
	var reach = null
	for i in all.size():
		var n: Dictionary = all[i]
		if i > 0 and TkcPos.cmp(all[i - 1].pos, n.pos) == 0:
			err.fail_pos(maxi(n.get("line", 0), all[i - 1].get("line", 0)), "two notes at", n.pos,
				"%s and %s" % [_who(all[i - 1]), _who(n)])
		elif reach != null and TkcPos.cmp(n.pos, reach.end) < 0:
			err.fail_pos(maxi(n.get("line", 0), reach.get("line", 0)),
				"a note inside a roll or balloon at", n.pos, "%s, inside %s" % [_who(n), _who(reach)])
		if n.kind >= KIND_ROLL and (reach == null or TkcPos.cmp(n.end, reach.end) > 0):
			reach = n


## Which note a message means (the doc's own checks, which have no line numbers).
static func _who(n: Dictionary) -> String:
	if n.has("src"):
		return "pattern %s used at %s" % [n.src, TkcPos.text(n.at)]
	return "the note written there"
