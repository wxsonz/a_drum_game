class_name Spots
extends Control
## "Where you miss", the strip in the progress band of the run page (street print): the song runs left to
## right, start to end, and a brighter cell is a worse part of it:
##   one heat row over all the shown runs, and under it the run-by-run grid (one row per run,
##   oldest on top) so a trouble spot fading away shows as a patch that goes dark
##   at the right: start / middle / end (do you fade late?) and the worst spots, ranked, each
##   marked improving / getting worse / steady (newer half of the runs against the older half)
## `kind` (set by the run page) is what is measured: 0 missed (BAD), 1 not GOOD
## (OK + BAD), 2 alternation slips. Hover a cell for its numbers, or a worst spot to light up
## its passage. Needs runs saved with measure data (see History); older runs are left out.
## For one song a cell is a measure or two; over all songs, a share of the song's length.
##
## It is a strip (about 500 x 190 px): ink paper is the band it sits on, so nothing here fills a
## background; the cells are the only colour, tinted with the course colour.

const KINDS := ["Missed (BAD)", "Not GOOD (OK + BAD)", "Alternation slips"]
const SHORT := ["missed", "not GOOD", "slipped"]
const LABEL_W := 58.0  ## the date column left of the grid
const MAX_ROWS := 28  ## runs in the grid (the newest)
const ALL_BUCKETS := 60  ## cells across when songs of different lengths are mixed
const WORST := 5

var kind := 0
var highlight_t := -1.0  ## the run (its time) to mark in the grid, from the chart's hover; -1 none
var runs: Array = []  ## runs with measure data, oldest first
var in_scope := 0  ## runs before the ones without measure data were dropped
var chart_scope := true
var tint := Color(1, 1, 1)  ## the course colour: the heat goes from faint ink to this
var _buckets := 1
var _measures := 1
var _agg := {}
var _top := 0.0  ## the highest rate among the cells: the brightest colour
var _rows: Array = []  ## [run, cells] for the grid, oldest first
var _worst: Array = []
var _bx := 0.0  ## x and width of the heat row and grid, from the last draw
var _bw := 1.0
var _zones: Array = []  ## [Rect2, "bar" | "grid", index] from the last draw
var _entries: Array = []  ## [Rect2, b0, b1] of the worst-spot tags from the last draw


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## scope_runs: the runs in scope; chart: they are all one chart (cells = measures), else many songs
func set_data(scope_runs: Array, chart: bool, which: int) -> void:
	in_scope = scope_runs.size()
	chart_scope = chart
	kind = which
	runs = scope_runs.filter(func(r): return History.has_measures(r))
	_measures = 1
	for r in runs:
		_measures = maxi(_measures, int(r.m_total))
	_buckets = clampi(_measures, 1, History.MAX_BUCKETS) if chart else ALL_BUCKETS
	_agg = History.spots(runs, _buckets)
	var c: PackedInt32Array = _agg.cells
	var played := 0
	var total := 0
	for b in _buckets:
		if History.notes_in(c, b) > 0:
			played += 1
			total += History.notes_in(c, b)
	var floor_notes := maxf(3.0, 0.25 * total / played) if played > 0 else 3.0  # a cell with a couple of notes shouldn't set the scale
	_top = 0.0
	for b in _buckets:
		if History.notes_in(c, b) >= floor_notes:
			_top = maxf(_top, History.rate_in(c, b, kind))
	_rows = []
	for r in runs.slice(maxi(0, runs.size() - MAX_ROWS)):
		_rows.append([r, History.cells(r, _buckets)])
	_worst = History.worst(runs, _buckets, kind, WORST) if chart else []


# ---------- helpers ----------

## one hue, dark to bright: nothing wrong is (nearly) the band colour, the worst is the course colour
## (eased with a power below 1, so a few misses still show next to the worst spot)
func _heat(rate: float) -> Color:
	var t := pow(clampf(rate / maxf(_top, 0.0001), 0.0, 1.0), 0.75)
	return Color(1, 1, 1, 0.1).lerp(tint, t)


## measures of bucket range b0..b1 as text
func _where(b0: int, b1: int) -> String:
	if chart_scope:
		var m0 := b0 * _measures / _buckets + 1
		var m1 := maxi(m0, (b1 + 1) * _measures / _buckets)
		return "m%d" % m0 if m0 == m1 else "m%d–%d" % [m0, m1]
	return "%d–%d%% of the song" % [b0 * 100 / _buckets, (b1 + 1) * 100 / _buckets]


## [x, width] of bucket b
func _col(b: int) -> Array:
	var cw := _bw / _buckets
	return [_bx + b * cw, maxf(1.0, cw - (1.0 if cw >= 4.0 else 0.0))]


# ---------- drawing ----------

func _draw() -> void:
	_zones.clear()
	_entries.clear()
	var W := size.x
	var H := size.y
	var paper := Palette.PRINT_PAPER
	var grey := Palette.PRINT_GREY
	if runs.is_empty():
		var msg := "No measure-by-measure data yet."
		var more := "Runs you finish from now on are recorded this way."
		if in_scope > 0:
			more = "%d run%s here %s saved before the game recorded it." % [
				in_scope, "" if in_scope == 1 else "s", "was" if in_scope == 1 else "were"]
		UI.text(self, msg, Vector2(W / 2.0, H / 2.0 - 5), 12, paper, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		UI.text(self, more, Vector2(W / 2.0, H / 2.0 + 13), 10, grey, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		return
	_bx = LABEL_W + 2.0
	_bw = W - _bx
	var c: PackedInt32Array = _agg.cells
	# the heat row: every run added together
	draw_rect(Rect2(_bx, 0, _bw, 14), Color(1, 1, 1, 0.05))
	UI.text(self, "ALL RUNS", Vector2(_bx - 6, 11), 9, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	for b in _buckets:
		var r := History.rate_in(c, b, kind)
		if not is_nan(r):
			var cx := _col(b)
			draw_rect(Rect2(cx[0], 0, cx[1], 14), _heat(r))
	_zones.append([Rect2(_bx, 0, _bw, 14), "bar", 0])
	_draw_axis(16.0)
	# the grid: a run to a row, oldest on top
	var gy := 32.0
	var n := _rows.size()
	var rh := clampf((H - gy - 50.0) / maxf(1.0, n), 2.5, 9.0)
	draw_rect(Rect2(_bx, gy, _bw, rh * n), Color(1, 1, 1, 0.03))
	for j in n:
		var cells: PackedInt32Array = _rows[j][1]
		var ry := gy + j * rh
		for b in _buckets:
			var r := History.rate_in(cells, b, kind)
			if not is_nan(r):
				var cx := _col(b)
				draw_rect(Rect2(cx[0], ry, cx[1], maxf(1.0, rh - 0.6)), _heat(r))
		var marked: bool = float(_rows[j][0].t) == highlight_t  # exact: is_equal_approx would match runs half a minute apart
		if marked:  # the run the chart is pointing at
			draw_rect(Rect2(_bx - 2, ry - 1, _bw + 4, rh + 1), paper, false, 1.2)
		if rh >= 8.0 or j == 0 or j == n - 1 or marked:
			UI.text(self, UI.stamp(_rows[j][0].t), Vector2(_bx - 6, ry + rh / 2.0 + 3.0), 9, paper if marked else grey, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
		_zones.append([Rect2(_bx, ry, _bw, rh), "grid", j])
	_draw_under(W, H)
	_draw_hover(W, H)


func _draw_axis(y: float) -> void:
	for i in 5:
		var x := _bx + _bw * i / 4.0
		draw_line(Vector2(x, y), Vector2(x, y + 3.0), Color(Palette.PRINT_GREY, 0.7), 1.0)
		var label := "start" if i == 0 else "end" if i == 4 else "%d%%" % (i * 25)
		if chart_scope:
			label = "m1" if i == 0 else "m%d" % _measures if i == 4 else "m%d" % roundi(_measures * i / 4.0)
		var al := HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT if i == 4 else HORIZONTAL_ALIGNMENT_CENTER
		UI.text(self, label, Vector2(x, y + 11.0), 9, Palette.PRINT_GREY, UI.REG, al)


## rates of the chosen kind in the first, middle and last third of the song, and what that says:
## {rate: [3], top: highest, verdict, col}
func _thirds() -> Dictionary:
	var c: PackedInt32Array = _agg.cells
	var ev := [0, 0, 0]
	var nn := [0, 0, 0]
	for b in _buckets:
		var part := mini(2, b * 3 / _buckets)
		ev[part] += History.events_in(c, b, kind)
		nn[part] += History.notes_in(c, b)
	var rate: Array = []
	var top := 0.0
	for i in 3:
		rate.append(float(ev[i]) / nn[i] if nn[i] >= 10 else NAN)
		if not is_nan(rate[i]):
			top = maxf(top, rate[i])
	var verdict := ""
	var col := Palette.PRINT_GREY
	if not is_nan(rate[0]) and not is_nan(rate[2]):
		var lo := maxf(rate[0], 0.002)
		if rate[2] >= 0.01 and rate[2] >= lo * 1.5:
			verdict = "you fade late: %.1f× more in the last third" % (rate[2] / lo)
			col = tint
		elif rate[0] >= 0.01 and rate[0] >= maxf(rate[2], 0.002) * 1.5:
			verdict = "you start rough: %.1f× more in the first third" % (rate[0] / maxf(rate[2], 0.002))
			col = tint
		else:
			verdict = "fairly even from start to end"
	return {"rate": rate, "top": top, "verdict": verdict, "col": col}


## a worst spot's trend as text and colour
func _trend_of(w: Dictionary) -> Array:
	var t: float = w.trend
	if is_nan(t):
		return ["too few runs", Palette.PRINT_GREY]
	if absf(t) < maxf(0.04, 2.0 * w.trend_se):  # a change within chance is no change
		return ["■ steady", Palette.PRINT_GREY]
	return ["%s %s %+.0f pts" % ["▼" if t < 0 else "▲", "improving" if t < 0 else "worse", t * 100.0], RunPage.GOOD_COL if t < 0 else RunPage.BAD_COL]


## start / middle / end on one line, then the worst spots as tags, under the grid
func _draw_under(W: float, H: float) -> void:
	var th := _thirds()
	var rate: Array = th.rate
	var paper := Palette.PRINT_PAPER
	var grey := Palette.PRINT_GREY
	var x := 2.0
	var y := H - 32.0
	for i in 3:
		var label: String = ["START", "MIDDLE", "END"][i]
		UI.text(self, label, Vector2(x, y), 9, grey, UI.CAPS)
		x += UI.tw(label, 9, UI.CAPS) + 5.0
		var val := "%.1f%%" % (rate[i] * 100.0) if not is_nan(rate[i]) else "–"
		UI.text(self, val, Vector2(x, y), 11, paper, UI.NUM)
		x += UI.tw(val, 11, UI.NUM) + 14.0
	UI.text(self, UI.fit(th.verdict, W - x - 2.0, 10), Vector2(x, y), 10, th.col)
	if not chart_scope:
		UI.text(self, "pick one song (Tab) to rank its worst passages", Vector2(2, H - 18.0), 9, grey)
		return
	if _worst.is_empty():
		UI.text(self, "no worst spots yet: nothing has gone wrong in the same place in 3 runs", Vector2(2, H - 18.0), 9, grey)
		return
	var tags := _spot_tags()
	UI.text(self, "WORST SPOTS", Vector2(2, H - 9.0), 9, grey, UI.CAPS)
	for t in tags:
		var rect: Rect2 = t[0]
		var hot := rect.has_point(get_local_mouse_position())
		var pts := UI.cut_rect(rect, [0.0, 3.0, 0.0, 3.0])
		UI.fill(self, pts, Color(1, 1, 1, 0.09 if hot else 0.05))
		UI.outline(self, pts, Color(1, 1, 1, 0.22 if hot else 0.12), 1.0)
		draw_rect(Rect2(rect.position.x + 8.0, rect.position.y + 4.0, 5.0, 12.0), _heat(t[4].rate))
		UI.text(self, t[1], Vector2(rect.position.x + 19.0, rect.position.y + 13.0), 9, paper, UI.CAPS)
		UI.text(self, t[2], Vector2(rect.position.x + 19.0 + UI.tw(t[1], 9, UI.CAPS) + 10.0, rect.position.y + 13.0), 9, t[3], UI.CAPS)
		_entries.append([rect, t[4].b0, t[4].b1])
	if tags.size() < _worst.size():  # how many ranked passages are off the end of the row
		var hx := 2.0 + UI.tw("WORST SPOTS", 9, UI.CAPS) + 14.0
		if not tags.is_empty():
			hx = (tags[-1][0] as Rect2).end.x + 6.0
		UI.text(self, _spot_more(tags), Vector2(hx, H - 9.0), 9, grey, UI.CAPS)


## the "+N" that says how many ranked passages did not fit the row ("" when they all did)
func _spot_more(tags: Array) -> String:
	return "" if tags.size() >= _worst.size() else "+%d" % (_worst.size() - tags.size())


## the worst-spot tags that fit the row, worst first: [[rect, label, trend text, trend colour, spot]]
func _spot_tags() -> Array:
	var out: Array = []
	if _worst.is_empty():
		return out
	var cx := 2.0 + UI.tw("WORST SPOTS", 9, UI.CAPS) + 14.0
	var ty := size.y - 22.0
	var room := size.x - 2.0 - (26.0 if _worst.size() > 1 else 0.0)  # the last 26 px are the "+N" hint's
	for w in _worst:
		var tr := _trend_of(w)
		var label := "%s   %.0f%%" % [_where(w.b0, w.b1), w.rate * 100.0]
		var width := 22.0 + UI.tw(label, 9, UI.CAPS) + 10.0 + UI.tw(tr[0], 9, UI.CAPS) + 10.0
		if cx + width > room:
			break
		out.append([Rect2(cx, ty, width, 20.0), label, tr[0], tr[1], w])
		cx += width + 6.0
	return out


## the time of the run whose grid row is under local point `pos`, or -1
func run_at(pos: Vector2) -> float:
	for z in _zones:
		if z[1] == "grid" and z[0].has_point(pos):
			return float(_rows[z[2]][0].t)
	return -1.0


func _hover_at() -> Array:
	var m := get_local_mouse_position()
	for e in _entries:
		if e[0].has_point(m):
			return ["entry", e[1], e[2]]
	for z in _zones:
		if z[0].has_point(m):
			var b := clampi(int((m.x - _bx) / _bw * _buckets), 0, _buckets - 1)
			return [z[1], z[2], b]
	return []


func _draw_hover(W: float, H: float) -> void:
	var h := _hover_at()
	if h.is_empty() or _zones.is_empty():
		return
	var paper := Palette.PRINT_PAPER
	var grey := Palette.PRINT_GREY
	var b0: int = h[1] if h[0] == "entry" else h[2]
	var b1: int = h[2]
	var cx0 := _col(b0)
	var cx1 := _col(b1)
	var top: float = _zones[0][0].position.y
	var bottom: float = _zones[-1][0].end.y
	draw_rect(Rect2(cx0[0] - 1, top - 2, cx1[0] + cx1[1] - cx0[0] + 2, bottom - top + 4), paper, false, 1.0)  # the column, through the heat row and grid
	if h[0] == "entry":
		return
	var b: int = h[2]
	var c: PackedInt32Array = _agg.cells
	var lines: Array = []
	if h[0] == "bar":
		lines.append([_where(b, b), paper, 12])
		var n := History.notes_in(c, b)
		if n == 0:
			lines.append(["never played in these runs", grey, 11])
		else:
			lines.append(["%d runs played it, %d notes" % [_agg.runs[b], n], grey, 10])
			lines.append(["%d BAD (%.0f%%)   %d OK   %d slips (%.0f%%)" % [c[b * 4 + 2], 100.0 * c[b * 4 + 2] / n, c[b * 4 + 1], c[b * 4 + 3], 100.0 * c[b * 4 + 3] / n],
				paper, 11])
	else:
		var row: Array = _rows[h[1]]
		var cells: PackedInt32Array = row[1]
		lines.append([UI.stamp(row[0].t, true), grey, 10])
		if not chart_scope:
			lines.append([str(row[0].title), paper, 12])
		lines.append([_where(b, b), paper, 12])
		var n := History.notes_in(cells, b)
		if n == 0:
			lines.append(["not played in this run", grey, 11])
		else:
			lines.append(["%d GOOD   %d OK   %d BAD   %d slips" % [cells[b * 4], cells[b * 4 + 1], cells[b * 4 + 2], cells[b * 4 + 3]], paper, 11])
	var w := 0.0
	var th := 10.0
	for l in lines:
		w = maxf(w, UI.tw(l[0], l[2]))
		th += l[2] + 5.0
	w += 24.0
	var m := get_local_mouse_position()
	var pos := Vector2(m.x + 14.0, m.y + 13.0)
	if pos.x + w > W - 4.0:
		pos.x = m.x - 14.0 - w
	if pos.y + th > H + 10.0:  # near the bottom: above the pointer instead
		pos.y = m.y - 13.0 - th
	var box := UI.cut_rect(Rect2(pos, Vector2(w, th)), [0.0, 7.0, 0.0, 7.0])
	draw_rect(Rect2(pos + Vector2(2, 3), Vector2(w, th)), Color(0, 0, 0, 0.4))
	UI.fill(self, box, Palette.PRINT_PLATE)
	UI.outline(self, box, Color(paper, 0.45), 1.0)
	var y := pos.y + 9.0
	for l in lines:
		y += l[2]
		UI.text(self, l[0], Vector2(pos.x + 12.0, y), l[2], l[1])
		y += 5.0
