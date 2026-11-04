class_name Spots
extends Control
## "Where you miss", the lower half of the progress screen. The song runs left to right, start to
## end, and a brighter cell is a worse part of it:
##   one heat row over all the shown runs, and under it the run-by-run grid (one row per run,
##   oldest on top) so a trouble spot fading away shows as a patch that goes dark
##   at the right: start / middle / end (do you fade late?) and the worst spots, ranked, each
##   marked improving / getting worse / steady (newer half of the runs against the older half)
## `kind` (set by the progress screen) is what is measured: 0 missed (BAD), 1 not GOOD
## (OK + BAD), 2 alternation slips. Hover a cell for its numbers, or a worst spot to light up
## its passage. Needs runs saved with measure data (see History); older runs are left out.
## For one song a cell is a measure or two; over all songs, a share of the song's length.

const KINDS := ["Missed (BAD)", "Not GOOD (OK + BAD)", "Alternation slips"]
const SHORT := ["missed", "not GOOD", "slipped"]
const LABEL_W := 64.0  ## the date column left of the grid
const SIDE_W := 340.0  ## the column at the right
const MAX_ROWS := 28  ## runs in the grid (the newest)
const ALL_BUCKETS := 60  ## cells across when songs of different lengths are mixed
const WORST := 5

var font: Font
var kind := 0
var highlight_t := -1.0  ## the run (its time) to mark in the grid, from the chart's hover; -1 none
var runs: Array = []  ## runs with measure data, oldest first
var in_scope := 0  ## runs before the ones without measure data were dropped
var chart_scope := true
var _buckets := 1
var _measures := 1
var _agg := {}
var _top := 0.0  ## the highest rate among the cells: the brightest colour
var _rows: Array = []  ## [run, cells] for the grid, oldest first
var _worst: Array = []
var _bx := 0.0  ## x and width of the heat row and grid, from the last draw
var _bw := 1.0
var _zones: Array = []  ## [Rect2, "bar" | "grid", index] from the last draw
var _entries: Array = []  ## [Rect2, b0, b1] of the worst-spot lines from the last draw


func _ready() -> void:
	font = ThemeDB.fallback_font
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

func _txt(s: String, pos: Vector2, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		pos.x -= _tw(s, size) / 2.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		pos.x -= _tw(s, size)
	draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _tw(s: String, size: int) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## one hue, dark to bright: nothing wrong is the card colour, the worst is the theme accent
## (eased with a power below 1, so a few misses still show next to the worst spot)
func _heat(rate: float) -> Color:
	var t := pow(clampf(rate / maxf(_top, 0.0001), 0.0, 1.0), 0.75)
	return Palette.plate_on.lerp(Palette.accent, t)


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
	if runs.is_empty():
		var msg := "No measure-by-measure data yet."
		var more := "Runs you finish from now on are recorded this way; this shows where in the song you miss."
		if in_scope > 0:
			more = "%d run%s here %s saved before the game recorded it. Play a few more." % [
				in_scope, "" if in_scope == 1 else "s", "was" if in_scope == 1 else "were"]
		_txt(msg, Vector2(W / 2.0, H / 2.0 - 6), 20, Palette.mist, HORIZONTAL_ALIGNMENT_CENTER)
		_txt(more, Vector2(W / 2.0, H / 2.0 + 20), 15, Palette.mist, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var compact := W < 1000.0  # a narrow column: start / middle / end and the worst spots go under the grid, not beside it
	var side_x := W - 24.0 - SIDE_W
	_bx = 24.0 + LABEL_W
	_bw = (W - 24.0 - _bx) if compact else side_x - 28.0 - _bx
	var c: PackedInt32Array = _agg.cells
	# the heat row: every run added together
	draw_rect(Rect2(_bx, 0, _bw, 26), Palette.panel)
	_txt("all runs", Vector2(_bx - 10, 18), 12, Palette.paper, HORIZONTAL_ALIGNMENT_RIGHT)
	for b in _buckets:
		var r := History.rate_in(c, b, kind)
		if not is_nan(r):
			var cx := _col(b)
			draw_rect(Rect2(cx[0], 0, cx[1], 26), _heat(r))
	_zones.append([Rect2(_bx, 0, _bw, 26), "bar", 0])
	_draw_axis(32.0)
	# the grid: a run to a row
	var gy := 50.0 if compact else 58.0
	var n := _rows.size()
	var rh := clampf((H - gy - (92.0 if compact else 4.0)) / maxf(1.0, n), 3.0, 9.0 if compact else 12.0)
	draw_rect(Rect2(_bx, gy, _bw, rh * n), Palette.panel)
	for j in n:
		var cells: PackedInt32Array = _rows[j][1]
		var ry := gy + j * rh
		for b in _buckets:
			var r := History.rate_in(cells, b, kind)
			if not is_nan(r):
				var cx := _col(b)
				draw_rect(Rect2(cx[0], ry, cx[1], maxf(1.0, rh - 1.0)), _heat(r))
		var marked: bool = float(_rows[j][0].t) == highlight_t  # exact: is_equal_approx would match runs half a minute apart
		if marked:  # the run the chart is pointing at
			draw_rect(Rect2(_bx - 2, ry - 1, _bw + 4, rh + 1), Palette.paper, false, 1.5)
		if rh >= 10.0 or j == 0 or j == n - 1 or marked:
			_txt(UI.stamp(_rows[j][0].t), Vector2(_bx - 10, ry + rh / 2.0 + 4.0), 11, Palette.paper if marked else Palette.mist, HORIZONTAL_ALIGNMENT_RIGHT)
		_zones.append([Rect2(_bx, ry, _bw, rh), "grid", j])
	if compact:
		_draw_under(W, H)
	else:
		_draw_side(side_x)
	_draw_hover(W, H)


func _draw_axis(y: float) -> void:
	for i in 5:
		var x := _bx + _bw * i / 4.0
		draw_line(Vector2(x, y), Vector2(x, y + 4), Palette.mist, 1.0)
		var label := "start" if i == 0 else "end" if i == 4 else "%d%%" % (i * 25)
		if chart_scope:
			label = "m1" if i == 0 else "m%d" % _measures if i == 4 else "m%d" % roundi(_measures * i / 4.0)
		var al := HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT if i == 4 else HORIZONTAL_ALIGNMENT_CENTER
		_txt(label, Vector2(x, y + 16), 11, Palette.mist, al)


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
	var col := Palette.mist
	if not is_nan(rate[0]) and not is_nan(rate[2]):
		var lo := maxf(rate[0], 0.002)
		if rate[2] >= 0.01 and rate[2] >= lo * 1.5:
			verdict = "you fade late: %.1f× more in the last third" % (rate[2] / lo)
			col = Palette.accent
		elif rate[0] >= 0.01 and rate[0] >= maxf(rate[2], 0.002) * 1.5:
			verdict = "you start rough: %.1f× more in the first third" % (rate[0] / maxf(rate[2], 0.002))
			col = Palette.accent
		else:
			verdict = "fairly even from start to end"
	return {"rate": rate, "top": top, "verdict": verdict, "col": col}


## a worst spot's trend as text and colour
func _trend_of(w: Dictionary) -> Array:
	var t: float = w.trend
	if is_nan(t):
		return ["too few runs", Palette.mist]
	if absf(t) < maxf(0.04, 2.0 * w.trend_se):  # a change within chance is no change
		return ["■ steady", Palette.mist]
	return ["%s %s %+.0f pts" % ["▼" if t < 0 else "▲", "improving" if t < 0 else "worse", t * 100.0], RunPage.GOOD_COL if t < 0 else RunPage.BAD_COL]


## the right column: start / middle / end, then the worst spots
func _draw_side(x0: float) -> void:
	var th := _thirds()
	var rate: Array = th.rate
	var bw := (SIDE_W - 16.0) / 3.0
	for i in 3:
		var bx := x0 + i * (bw + 8.0)
		draw_rect(Rect2(bx, 0, bw, 38), Palette.plate)
		if not is_nan(rate[i]):  # a strip in the heat colour on top of each block
			var t := pow(clampf(rate[i] / maxf(th.top, 0.0001), 0.0, 1.0), 0.75)
			draw_rect(Rect2(bx, 0, bw, 4), Palette.plate_on.lerp(Palette.accent, t))
		_txt(["start", "middle", "end"][i], Vector2(bx + 10, 20), 12, Palette.mist)
		_txt("%.1f%%" % (rate[i] * 100.0) if not is_nan(rate[i]) else "–", Vector2(bx + bw - 10, 31), 17, Palette.paper, HORIZONTAL_ALIGNMENT_RIGHT)
	_txt(th.verdict, Vector2(x0, 58), 14, th.col)
	_txt("Worst spots", Vector2(x0, 90), 15, Palette.paper)
	if not chart_scope:
		_txt("pick one song (Tab) to rank its passages", Vector2(x0 + 96, 90), 12, Palette.mist)
		return
	if _worst.is_empty():
		_txt("none yet: nothing goes wrong in the same", Vector2(x0, 114), 13, Palette.mist)
		_txt("place often enough (3 runs)", Vector2(x0, 132), 13, Palette.mist)
		return
	for i in _worst.size():
		var w: Dictionary = _worst[i]
		var ly := 112.0 + i * 22.0
		var row := Rect2(x0 - 6, ly - 15, SIDE_W + 6, 21)
		if row.has_point(get_local_mouse_position()):
			draw_rect(row, Palette.plate)
		_entries.append([row, w.b0, w.b1])
		draw_rect(Rect2(x0, ly - 11, 10, 13), _heat(w.rate))
		_txt(_where(w.b0, w.b1), Vector2(x0 + 18, ly), 14, Palette.paper)
		_txt("%.0f%%" % (w.rate * 100.0), Vector2(x0 + 108, ly), 14, Palette.paper)
		var tr := _trend_of(w)
		_txt(tr[0], Vector2(x0 + 150, ly), 13, tr[1])


## the narrow layout: start / middle / end on a line, and the worst spots as tags, under the grid
func _draw_under(W: float, H: float) -> void:
	var th := _thirds()
	var rate: Array = th.rate
	var x := 24.0
	var y := H - 54.0
	for i in 3:
		var label: String = ["START", "MIDDLE", "END"][i]
		_txt(label, Vector2(x, y), 10, Palette.mist)
		x += UI.tw(label, 10, UI.CAPS) + 8.0
		var val := "%.1f%%" % (rate[i] * 100.0) if not is_nan(rate[i]) else "–"
		_txt(val, Vector2(x, y + 1), 15, Palette.paper)
		x += _tw(val, 15) + 22.0
	_txt(th.verdict, Vector2(x, y), 13, th.col)
	var ty := H - 30.0
	if not chart_scope:
		_txt("pick one song (Tab) to rank its worst passages", Vector2(24, ty + 17), 12, Palette.mist)
		return
	if _worst.is_empty():
		_txt("no worst spots yet: nothing has gone wrong in the same place in 3 runs", Vector2(24, ty + 17), 12, Palette.mist)
		return
	var cx := 24.0
	for w in _worst:
		var tr := _trend_of(w)
		var label := "%s   %.0f%%" % [_where(w.b0, w.b1), w.rate * 100.0]
		var width := 22.0 + _tw(label, 13) + 14.0 + _tw(tr[0], 12) + 14.0
		if cx + width > W - 24.0:
			break
		var rect := Rect2(cx, ty, width, 26.0)
		var hot := rect.has_point(get_local_mouse_position())
		UI.plate(self, rect, Color(1, 1, 1, 0.09 if hot else 0.04), Color(1, 1, 1, 0.22 if hot else 0.1), 6.0)
		draw_rect(Rect2(cx + 9.0, ty + 7.0, 6.0, 12.0), _heat(w.rate))
		_txt(label, Vector2(cx + 22.0, ty + 18.0), 13, Palette.paper)
		_txt(tr[0], Vector2(cx + 22.0 + _tw(label, 13) + 14.0, ty + 18.0), 12, tr[1])
		_entries.append([rect, w.b0, w.b1])
		cx += width + 8.0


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
	var b0: int = h[1] if h[0] == "entry" else h[2]
	var b1: int = h[2]
	var cx0 := _col(b0)
	var cx1 := _col(b1)
	var top: float = _zones[0][0].position.y
	var bottom: float = _zones[-1][0].end.y
	draw_rect(Rect2(cx0[0] - 1, top - 2, cx1[0] + cx1[1] - cx0[0] + 2, bottom - top + 4), Palette.paper, false, 1.0)  # the column, through the heat row and grid
	if h[0] == "entry":
		return
	var b: int = h[2]
	var c: PackedInt32Array = _agg.cells
	var lines: Array = []
	if h[0] == "bar":
		lines.append([_where(b, b), Palette.paper, 17])
		var n := History.notes_in(c, b)
		if n == 0:
			lines.append(["never played in these runs", Palette.mist, 14])
		else:
			lines.append(["%d runs played it, %d notes" % [_agg.runs[b], n], Palette.mist, 13])
			lines.append(["%d BAD (%.0f%%)   %d OK   %d slips (%.0f%%)" % [c[b * 4 + 2], 100.0 * c[b * 4 + 2] / n, c[b * 4 + 1], c[b * 4 + 3], 100.0 * c[b * 4 + 3] / n],
				Palette.paper, 15])
	else:
		var row: Array = _rows[h[1]]
		var cells: PackedInt32Array = row[1]
		lines.append([UI.stamp(row[0].t, true), Palette.mist, 13])
		if not chart_scope:
			lines.append([str(row[0].title), Palette.paper, 15])
		lines.append([_where(b, b), Palette.paper, 17])
		var n := History.notes_in(cells, b)
		if n == 0:
			lines.append(["not played in this run", Palette.mist, 14])
		else:
			lines.append(["%d GOOD   %d OK   %d BAD   %d slips" % [cells[b * 4], cells[b * 4 + 1], cells[b * 4 + 2], cells[b * 4 + 3]], Palette.paper, 15])
	var w := 0.0
	var th := 14.0
	for l in lines:
		w = maxf(w, _tw(l[0], l[2]))
		th += l[2] + 7.0
	w += 28.0
	var m := get_local_mouse_position()
	var pos := Vector2(m.x + 18.0, m.y + 16.0)
	if pos.x + w > W - 8.0:
		pos.x = m.x - 18.0 - w
	if pos.y + th > H + 20.0:  # near the bottom: above the pointer instead
		pos.y = m.y - 16.0 - th
	draw_rect(Rect2(pos + Vector2(3, 4), Vector2(w, th)), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(pos, Vector2(w, th)), Palette.plate_on)
	draw_rect(Rect2(pos, Vector2(w, th)), Palette.rim, false, 1.0)
	var y := pos.y + 12.0
	for l in lines:
		y += l[2]
		_txt(l[0], Vector2(pos.x + 14.0, y), l[2], l[1])
		y += 7.0
