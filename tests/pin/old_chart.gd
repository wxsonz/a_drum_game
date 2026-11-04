extends SceneTree
## tests/pin/old_chart.gd: what the OLD parser (scripts/tja.gd, Tja.parse) gives, as a dump
## in the core's format (tools/CONTRACT.md B3, B4; game/FIELDS.md, the chart section).
##   godot --headless --path . --script res://tests/pin/old_chart.gd -- <chart.tja>
## (Godot prints its banner first; the dump starts at the line "tick 1". --quiet would
## silence print too.) Prints "tick 1", then one "name value" line per chart.* field, in FIELDS.md order.
##
## Layout decisions (FIELDS.md does not spell them out; change here if the tools differ):
##  - ROW_MAJOR: true prints a FIELDS.md row at a time (chart.notes[0].t_s, chart.notes[1].t_s,
##    ... then chart.notes[0].end_s ...); false prints item by item.
##  - an array member such as groups[i].has prints as chart.groups[i].has[k], k = 0..2.
##  - indexes are chart-wide (all courses in one array), the way the core stores them.
##  - doubles: var_to_str, but a float32-exact double prints exactly (String.num), inf as "inf" / "-inf".

const ROW_MAJOR := true

## preload, so it works without the .godot class cache
const OldTja := preload("res://scripts/tja.gd")

const KIND := {"d": 0, "k": 1, "D": 2, "K": 3, "roll": 4, "bigroll": 5, "balloon": 6}
const BRANCH := {"": 0, "N": 1, "E": 2, "M": 3}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	# batch: -- --batch <list.txt> <outdir>: one path per line in list.txt; writes
	# <outdir>/<line number>.old (the dump, then a last line "done"); a chart the old
	# parser fails on has no "done" line. Used by tests/pin/library_check.sh.
	if args.size() == 3 and args[0] == "--batch":
		_batch(args[1], args[2])
		quit(0)
		return
	if args.size() != 1:
		printerr("usage: old_chart.gd -- <chart.tja>")
		quit(2)
		return
	if not FileAccess.file_exists(args[0]):
		printerr("old_chart.gd: no such file: ", args[0])
		quit(2)
		return
	var chart: Dictionary = OldTja.parse(OldTja.read_file(args[0]))
	var out := PackedStringArray(["tick 1"])
	_dump(chart, out)
	print("\n".join(out))
	quit(0)


func _batch(list_path: String, outdir: String) -> void:
	var lines := FileAccess.get_file_as_string(list_path).split("\n", false)
	for i in lines.size():
		var chart: Dictionary = OldTja.parse(OldTja.read_file(lines[i]))
		var out := PackedStringArray(["tick 1"])
		_dump(chart, out)
		out.append("done")
		var f := FileAccess.open("%s/%d.old" % [outdir, i + 1], FileAccess.WRITE)
		f.store_string("\n".join(out) + "\n")
		f.close()


func _d(x: float) -> String:
	if is_inf(x):
		return "inf" if x > 0.0 else "-inf"
	# var_to_str is the shortest text that reads back the same double, except for a double that
	# is exactly a float32: that it writes in float32's short form (-2^-51 -> -4.440892e-16, a
	# different double). Those print as their exact decimal expansion instead.
	if x != 0.0 and x == PackedFloat32Array([x])[0]:
		return String.num(x, 40)
	return var_to_str(x)


func _b(x) -> String:
	return "1" if x else "0"


func _txt(s: String) -> String:
	return s.substr(0, 15)  # CHART_TEXT_CAP: the core keeps 15 bytes (B5)


func _end(n: Dictionary) -> bool:
	return n.get("end") != null


## rows: [member, Callable(item) -> text], printed for every item
func _rows(out: PackedStringArray, prefix: String, items: Array, rows: Array) -> void:
	if ROW_MAJOR:
		for r in rows:
			for i in items.size():
				out.append("%s[%d].%s %s" % [prefix, i, r[0], r[1].call(items[i])])
	else:
		for i in items.size():
			for r in rows:
				out.append("%s[%d].%s %s" % [prefix, i, r[0], r[1].call(items[i])])


func _dump(chart: Dictionary, out: PackedStringArray) -> void:
	var courses: Array = chart.courses
	# flatten: every course's notes, measures and groups, each course in written order
	var notes: Array = []
	var measures: Array = []
	var groups: Array = []
	var crows: Array = []
	for c in courses:
		crows.append({
			"c": c, "note_first": notes.size(), "measure_first": measures.size(),
			"group_first": groups.size(),
		})
		notes.append_array(c.all)
		measures.append_array(c.measures)
		groups.append_array(c.branches)

	_rows(out, "chart.courses", crows, [
		["name", func(r): return _txt(r.c.name)],
		["base", func(r): return _txt(r.c.base)],
		["level", func(r): return _txt(r.c.level)],
		["bpm", func(r): return _d(r.c.bpm)],
		["end_s", func(r): return _d(r.c.end)],
		["note_first", func(r): return str(r.note_first)],
		["note_count", func(r): return str(r.c.all.size())],
		["measure_first", func(r): return str(r.measure_first)],
		["measure_count", func(r): return str(r.c.measures.size())],
		["group_first", func(r): return str(r.group_first)],
		["group_count", func(r): return str(r.c.branches.size())],
	])
	out.append("chart.course_count %d" % courses.size())

	_rows(out, "chart.notes", notes, [
		["t_s", func(n): return _d(n.t)],
		["end_s", func(n): return _d(n.end) if _end(n) else "0.0"],
		["bpm", func(n): return _d(n.bpm)],
		["scroll", func(n): return _d(n.scroll)],
		["measure", func(n): return str(n.m)],
		["group", func(n): return str(n.g)],
		["count", func(n): return str(n.count) if n.kind == "balloon" else "0"],
		["kind", func(n): return str(KIND[n.kind])],
		["has_end", func(n): return _b(_end(n))],
		["branch", func(n): return str(BRANCH[n.br])],
		["gogo", func(n): return _b(n.gogo)],
	])
	out.append("chart.note_count %d" % notes.size())

	_rows(out, "chart.measures", measures, [
		["t_s", func(m): return _d(m.t)],
		["bpm", func(m): return _d(m.bpm)],
		["scroll", func(m): return _d(m.scroll)],
		["m", func(m): return str(m.m)],
		["gogo", func(m): return _b(m.gogo)],
	])
	out.append("chart.measure_count %d" % measures.size())

	var grows: Array = [
		["t_s", func(g): return _d(g.t)],
		["end_s", func(g): return _d(g.endT)],
		["decide_s", func(g): return _d(g.decideT)],
		["section_s", func(g): return _d(g.sectionT)],
		["x", func(g): return _d(g.x)],
		["y", func(g): return _d(g.y)],
		["m", func(g): return str(g.m)],
		["end_m", func(g): return str(g.endM)],
		["by_rolls", func(g): return _b(g.type == "r")],
		["first", func(g): return str(BRANCH[g.first])],
		["has_count", func(g): return str(g.has.size())],
	]
	for k in 3:
		grows.append(["has[%d]" % k, func(g): return str(BRANCH[g.has[k]]) if k < g.has.size() else "0"])
	_rows(out, "chart.groups", groups, grows)
	out.append("chart.group_count %d" % groups.size())

	out.append("chart.offset_s %s" % _d(chart.offset))
