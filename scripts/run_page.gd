class_name RunPage
extends Control
## One page for a run and for your progress (it replaces the old results screen and progress screen).
## You land here when a run ends, or with H in the song list.
##
## The shape is a scorecard poster (street print, the browser's look): paper on the dark wall, the run's
## result as the hero on a course-colour slab (the GOOD share at HERO size, the grade small above it), the
## run's other numbers small around it, and a dark ink band along the poster's foot with your progress:
## five metric tabs, the history chart, and "where you miss" (Spots) as a strip.
##
##   paper   THIS RUN: cover, title, the run's verdict and GOOD share on the slab, score and how it compares
##           with your best, the accuracy ring with its counts, gauge / combo / drumroll / clean / slips,
##           the timing histogram and the run's miss map (measure by measure, worst measures tagged)
##   band    PROGRESS: the runs you've played (this chart, or all songs), five tabs (score, accuracy,
##           alternation, timing, longest combo: latest value, better or worse, a sparkline), the chosen
##           one charted, and beside it where in the song you miss, run by run
##   linked  the selected run is marked in the chart and its row lit in the miss strip; <- -> (or a click
##           on a dot or a row) moves to another run and the paper follows
##
## Keys: <- -> run · 1-5 measure · Tab scope (this chart / all songs) · W how many runs · P practice runs
## · L left-early runs · G what the miss strip counts · Y keys · Space or ` play it again · C copy the log row
## · D diagnose · Esc back
##
## Per frame this page draws ~120 shapes and text lines and two halftones that are baked into textures the
## first time their shape is seen (UI.halftone_in caches by shape): no dot is tessellated or blitted in a
## frame, so the cost is the text shaping (cached) and the draw calls, not the dots.

signal done

signal play(dir: String, course: String, opts: Dictionary)  ## play a chart again (opts: from, to, speed)
signal diagnose(song: Dictionary, course: String, t: float, key_layout: String)  ## D: the diagnose page, on the run in view

const WINDOWS := [30, 100, 0]  ## runs shown (0 = all)
const AVG := 5  ## runs in the moving average, and in the "last vs before" comparison
const GOOD_COL := Color("#7cff9a")  ## status colours: same as the F3 overlay
const BAD_COL := Color("#ff6b6b")

## the poster's shape, and where it sits: centred in the viewport, so the wall is even on every aspect
## (the project's canvas_items/expand stretch gives at least 1280x720 units; the paper keeps that shape)
const POSTER_SIZE := Vector2(1236, 672)
const POSTER_MIN := Vector2(22, 8)
const FOOT_H := 30.0  ## wall kept clear under the paper for the key-hint row
var _poster_pos := POSTER_MIN
const COVER := Rect2(0, 0, 240, 240)
const SLAB := Rect2(644, 0, 592, 240)
const BAND := Rect2(0, 412, 1236, 248)  ## the ink band along the foot; paper shows POSTER_RIM below it
const CHART := Rect2(24, 504, 666, 152)  ## the history chart's frame in the band
const TITLE_X := 260.0
const TITLE_W := 360.0

## The measures. f = value drawn for a run (NAN = none), f2 = optional second line, err = optional bar
## length (timing spread), tile / tile_fmt = what the tab shows when that isn't f (timing: the spread),
## pct = a percentage (axis tops out at 100), signed = centred on zero, lo = a value the axis must
## include, better = +1 higher is better / -1 lower is better (of the tab's number), eps = a change
## smaller than this is "steady".
var METRICS := [
	{"id": "score", "title": "Score", "sub": "", "f": func(r): return float(r.score),
		"fmt": func(v): return UI.grouped(roundi(v)), "better": 1, "eps": 2000.0},
	{"id": "acc", "title": "Accuracy", "sub": "share of notes hit GOOD", "f": func(r): return History.accuracy(r),
		"f2": func(r): return History.hit_rate(r), "names": ["GOOD", "GOOD + OK"],
		"fmt": func(v): return "%.1f%%" % v, "pct": true, "better": 1, "eps": 0.3},
	{"id": "alt", "title": "Alternation", "sub": "share of notes played with the right hand", "f": func(r): return History.alternation(r),
		"fmt": func(v): return "%.1f%%" % v, "pct": true, "better": 1, "eps": 0.3},
	{"id": "timing", "title": "Timing", "sub": "dot = where your hits land (up = late), bar = how wide they spread",
		"f": func(r): return History.bias(r), "err": func(r): return History.spread(r),
		"tile": func(r): return History.spread(r), "tile_fmt": func(v): return "±%.1f ms" % v,
		"fmt": func(v): return "%+.1f ms" % v, "signed": true, "better": -1, "eps": 0.3},
	{"id": "combo", "title": "Longest combo", "sub": "share of the notes", "f": func(r): return History.streak(r),
		"fmt": func(v): return "%.0f%%" % v, "pct": true, "better": 1, "eps": 0.5},
]

var browser: Browser  ## for covers
var entry := {}  ## the song the page was opened on ({} = none)
var course_name := ""
var scope_chart := true  ## this song + course, or every run
var layout := History.DEFAULT_LAYOUT  ## the key layout in view: each has its own scores and progress
var window_i := 0
var show_partial := true  ## runs with a measure range or a speed other than 1
var show_forfeit := false  ## runs left early
var metric := 0  ## index into METRICS
var miss_kind := 0  ## what the miss strip counts (Spots.KINDS)
var spots: Spots
var _over: Control  ## drawn last: the chart's tooltip, above the miss strip
var _fade := Fader.new()
var _runs: Array = []  ## what the band shows, oldest first
var _count_all := 0  ## runs in the scope before the "last N" cut
var _sel := -1  ## the selected run: an index into _runs
var _sel_t := -1.0  ## and its time (a run is found again by it)
var _transient := {}  ## a run that isn't saved (autoplay, or too short): shown here, never in the history
var _info := {}  ## the finished-run info when the page was opened by a run
var _hover := -1  ## the run whose dot is under the mouse
var _hits: Array = []  ## [Rect2, action, arg] from the last draw, in page coordinates: what a click does
var _plot := Rect2()  ## the chart's plot area from the last draw (poster coordinates)
var _d := {}  ## the paper's numbers as shown: they ease toward the selected run's
var _hist_d := PackedFloat32Array()
var _miss_d := PackedFloat32Array()
var _cmp_t := -1.0  ## the run _cmp_best was worked out for
var _cmp_best := -1
var _copied_at := -100000
var _deaf_until := 0  ## msec: keys do nothing before it (the hands are still moving when a run ends)


func _ready() -> void:
	var vp := get_viewport()
	size = vp.get_visible_rect().size
	vp.size_changed.connect(func(): size = vp.get_visible_rect().size)
	mouse_filter = Control.MOUSE_FILTER_STOP
	spots = Spots.new()
	spots.visible = false
	add_child(spots)
	_over = Control.new()
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_overlay)
	add_child(_over)


## From the song list (H): the page on a song's progress, its latest run selected.
func open_progress(song: Dictionary, course: String) -> void:
	entry = song
	course_name = course
	layout = Settings.layout()
	_transient = {}
	_info = {}
	scope_chart = not song.is_empty() and _filter(true).size() > 0
	_sel_t = -1.0
	_d = {}
	_refresh()
	visible = true


## From a finished run: the page with that run selected. `rec` is its record, `info` what the player
## knows ({saved, report, row, autoplay, entry}).
func open_result(rec: Dictionary, info: Dictionary) -> void:
	entry = info.entry
	course_name = rec.course
	layout = History.layout_of(rec)
	_transient = {} if info.saved else rec
	_info = info
	scope_chart = true
	show_partial = true
	show_forfeit = show_forfeit or bool(rec.forfeit)
	_sel_t = float(rec.t)
	_d = {}
	_refresh()
	_ease_run(100.0)  # the Result page just showed them: already at their values
	_hist_d.fill(0.0)  # the timing histogram still grows in
	_deaf_until = Time.get_ticks_msec() + 600
	visible = true


# ---------- which runs ----------

func _filter(chart_only: bool) -> Array:
	var out: Array = []
	var all: Array = History.all().duplicate()
	if not _transient.is_empty():
		all.append(_transient)
	for r in all:
		if History.layout_of(r) != layout:
			continue
		if chart_only and (r.dir != entry.get("dir", "") or r.course != course_name):
			continue
		var keep: bool = float(r.t) == _sel_t  # the run you're looking at stays, whatever the filters say
		if not keep and not show_partial and r.get("partial", false):
			continue
		if not keep and not show_forfeit and r.get("forfeit", false):
			continue
		out.append(r)
	return out


func _refresh() -> void:
	var all := _filter(scope_chart)
	_count_all = all.size()
	var n: int = WINDOWS[window_i]
	_runs = all.slice(maxi(0, all.size() - n)) if n > 0 else all
	_sel = -1
	for i in _runs.size():
		if float(_runs[i].t) == _sel_t:
			_sel = i
	if _sel < 0 and not _runs.is_empty():
		_sel = _runs.size() - 1
		_sel_t = float(_runs[_sel].t)
	elif _runs.is_empty():
		_sel_t = -1.0
	_hover = -1
	spots.tint = _run_colour(_cur())
	spots.set_data(_runs, scope_chart and not entry.is_empty(), miss_kind)


func _cur() -> Dictionary:
	return _runs[_sel] if _sel >= 0 and _sel < _runs.size() else {}


func _select(i: int) -> void:
	if _runs.is_empty():
		return
	_sel = clampi(i, 0, _runs.size() - 1)
	_sel_t = float(_runs[_sel].t)
	_cmp_t = -1.0


# ---------- input ----------

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var code: Key = event.physical_keycode
	if Time.get_ticks_msec() < _deaf_until:
		get_viewport().set_input_as_handled()  # a stray drum hit at the song's end mustn't press a key here
		return
	if code == KEY_ESCAPE:
		visible = false
		done.emit()
	elif code == KEY_TAB or code == KEY_S:
		_do("scope", 1 if scope_chart else 0)
	elif code == KEY_W:
		_do("window", (window_i + 1) % WINDOWS.size())
	elif code == KEY_P:
		_do("partial", 0)
	elif code == KEY_L:
		_do("forfeit", 0)
	elif code == KEY_G:
		_do("miss", (miss_kind + 1) % 3)
	elif code == KEY_Y:
		_do("layout", 0)
	elif code == KEY_LEFT:
		_select(_sel - (5 if event.shift_pressed else 1))
	elif code == KEY_RIGHT:
		_select(_sel + (5 if event.shift_pressed else 1))
	elif code == KEY_D:
		visible = false
		diagnose.emit(entry, course_name, _sel_t, layout)
	elif code == KEY_C:
		if not _cur().is_empty():
			DisplayServer.clipboard_set(History.log_row(_cur()))
			_copied_at = Time.get_ticks_msec()
	elif code == KEY_SPACE or Player._is_restart_key(event):
		_play_again()
	elif code >= KEY_1 and code < KEY_1 + METRICS.size():
		_do("metric", code - KEY_1)
	else:
		return
	get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for h in _hits:
			var inside: bool = h[0].has_point(event.position)
			if h.size() > 3:
				inside = Geometry2D.is_point_in_polygon(event.position, h[3])
			if inside:
				_do(h[1], h[2])
				accept_event()
				return
		if _hover >= 0:  # a dot in the chart selects that run
			_select(_hover)
		elif spots.visible:  # and so does a row of the miss strip
			var t := spots.run_at(event.position - spots.position)
			if t >= 0.0:
				_sel_t = t
				_refresh()
		accept_event()


## scope: arg 0 = this chart, 1 = all songs · window: arg = index · metric / miss: arg = index
func _do(what: String, arg: int) -> void:
	match what:
		"scope":
			scope_chart = arg == 0 and not entry.is_empty()
			_refresh()
		"window":
			window_i = arg
			_refresh()
		"partial":
			show_partial = not show_partial
			_refresh()
		"forfeit":
			show_forfeit = not show_forfeit
			_refresh()
		"miss":
			miss_kind = arg
			_refresh()
		"layout":  # to the next layout with saved runs
			var used := History.layouts_used(layout)
			layout = used[(used.find(layout) + 1) % used.size()]
			_sel_t = -1.0
			_refresh()
		"metric":
			metric = arg


func _play_again() -> void:
	var r := _cur()
	if r.is_empty():
		if entry.is_empty():
			return
		visible = false
		play.emit(entry.dir, course_name, {"from": 1, "to": 0, "speed": 1.0})
		return
	visible = false
	play.emit(str(r.dir), str(r.course), {"from": int(r.get("from", 1)), "to": int(r.get("to", 0)), "speed": float(r.get("speed", 1.0))})


func _process(delta: float) -> void:
	if not visible:
		return
	_fade.step(delta)
	_ease_run(delta)
	if Settings.render_due:
		queue_redraw()
		_over.queue_redraw()
		if spots.visible:  # it follows the mouse (hover), so it redraws with us
			spots.queue_redraw()


## the paper's numbers glide to the selected run's (from zero when the page opens: they count up)
func _ease_run(delta: float) -> void:
	var r := _cur()
	var k := 1.0 - exp(-delta * 9.0)
	var judged := 1
	var checked := 0
	var t := {}
	if r.is_empty():
		for key in ["score", "good", "ok", "bad", "fg", "fo", "fb", "gauge", "slips", "checked", "clean", "combo", "drum", "mean", "sd"]:
			t[key] = 0.0
	else:
		judged = maxi(1, int(r.good) + int(r.ok) + int(r.bad))
		checked = int(r.get("checked", 0))
		t = {"score": float(r.score), "good": float(r.good), "ok": float(r.ok), "bad": float(r.bad),
			"fg": float(r.good) / judged, "fo": float(r.ok) / judged, "fb": float(r.bad) / judged, "gauge": float(r.gauge),
			"slips": float(r.get("slips", 0)), "checked": float(checked), "clean": 100.0 * (checked - int(r.get("slips", 0))) / checked if checked > 0 else 100.0,
			"combo": float(r.get("max_combo", 0)), "drum": float(r.get("drum", 0)), "mean": float(r.get("mean_ms", 0.0)), "sd": float(r.get("sd_ms", 0.0))}
	for key in t:
		_d[key] = lerpf(_d.get(key, 0.0), t[key], k)
	var th: Array = r.get("hist", []) if not r.is_empty() else []
	if _hist_d.size() != History.HIST_BINS:
		_hist_d.resize(History.HIST_BINS)
		_hist_d.fill(0.0)
	for i in History.HIST_BINS:
		_hist_d[i] = lerpf(_hist_d[i], float(th[i]) if th.size() == History.HIST_BINS else 0.0, k)
	var m := _miss_rates(r)
	if _miss_d.size() != m.size():
		_miss_d.resize(m.size())
		_miss_d.fill(0.0)
	for i in m.size():
		_miss_d[i] = -1.0 if m[i] < 0.0 else lerpf(maxf(_miss_d[i], 0.0), m[i], k)


## per measure of the run, how much went wrong (-1 where nothing was played)
func _miss_rates(r: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if r.is_empty() or not History.has_measures(r):
		return out
	var m0: int = int(r.get("from", 1))
	var m1: int = int(r.to) if int(r.get("to", 0)) > 0 else int(r.m_total)
	var n := clampi(m1 - m0 + 1, 1, 400)
	out.resize(n)
	for k in n:
		var c = r.bm.get(str(m0 + k))
		if c == null:
			out[k] = -1.0
			continue
		var notes := int(c[0]) + int(c[1]) + int(c[2])
		out[k] = (int(c[2]) + 0.4 * int(c[1]) + 0.5 * int(c[3])) / maxf(1.0, notes)
	return out


# ---------- helpers ----------

## a tidy axis: [lo, hi, step] covering lo..hi in about `want` steps
static func _nice(lo: float, hi: float, want := 4) -> Array:
	if hi - lo < 1e-9:
		var pad := maxf(absf(hi) * 0.1, 1.0)
		lo -= pad
		hi += pad
	var raw := (hi - lo) / want
	var mag := pow(10.0, floor(log(raw) / log(10.0)))
	var step := mag * 10.0
	for m in [1.0, 2.0, 2.5, 5.0, 10.0]:
		if raw <= m * mag:
			step = m * mag
			break
	return [floorf(lo / step) * step, ceilf(hi / step) * step, step]


func _values(m: Dictionary, key: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if not m.has(key):
		return out
	var f: Callable = m[key]
	for r in _runs:
		out.append(f.call(r))
	return out


## the number the tab shows (and trends): the spread for timing, else what is drawn
func _tile_values(m: Dictionary) -> PackedFloat32Array:
	return _values(m, "tile" if m.has("tile") else "f")


## trailing average of the valid values (NAN stays NAN where the run had no value)
static func _rolling(v: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var seen: Array = []
	for x in v:
		if is_nan(x):
			out.append(NAN)
			continue
		seen.append(x)
		var tail := seen.slice(maxi(0, seen.size() - AVG))
		var s := 0.0
		for y in tail:
			s += y
		out.append(s / tail.size())
	return out


## the last AVG valid values against the AVG before them -> {"d": change, "now": their average, "k": how many}
func _trend(v: PackedFloat32Array) -> Dictionary:
	var ok: Array = []
	for x in v:
		if not is_nan(x):
			ok.append(x)
	var k := mini(AVG, ok.size() / 2)
	if k < 2:
		return {}
	var a := 0.0
	var b := 0.0
	for i in k:
		a += ok[ok.size() - 1 - i]
		b += ok[ok.size() - 1 - k - i]
	return {"d": (a - b) / k, "now": a / k, "k": k}


## {"word", "arrow", "col"} for a tab's trend
func _verdict(m: Dictionary, tr: Dictionary) -> Dictionary:
	if tr.is_empty():
		return {"word": "few runs", "arrow": "", "col": Palette.PRINT_GREY}
	var good: float = tr.d * m.better  # + = better
	if absf(tr.d) < m.eps:
		return {"word": "steady", "arrow": "■ ", "col": Palette.PRINT_GREY}
	return {"word": "better" if good > 0.0 else "worse", "arrow": "▲ " if good > 0.0 else "▼ ", "col": GOOD_COL if good > 0.0 else BAD_COL}


func _tw(s: String, size: int, f := UI.REG) -> float:
	return UI.tw(s, size, f)


## the course colour of a run: the level's colour, as the song list and the player use it
func _run_colour(r: Dictionary) -> Color:
	return Browser.level_color(float(r.get("level", 7)) if not r.is_empty() else _entry_level())


## the course colour when there is no run: the entry's level for this course
func _entry_level() -> float:
	var cs = entry.get("courses", {})
	if cs is Dictionary and cs.has(course_name):
		var c = cs[course_name]
		if c is Dictionary:
			return float(c.get("lv", 7))
	return 7.0


## the cover's tint, for the light on the wall (the course colour without a cover)
func _tint() -> Color:
	var r := _cur()
	var dir := str(r.get("dir", entry.get("dir", "")))
	var cv = browser.cover_for(dir) if browser and dir != "" else null
	return cv[2] if cv else _run_colour(r)


## poster coordinates -> page coordinates (the poster is not turned); from the viewport size
func _pg(p: Vector2) -> Vector2:
	return _poster_pos + p


func _mouse_local() -> Vector2:
	return get_local_mouse_position() - _poster_pos


func _hot(r: Rect2) -> bool:
	return r.has_point(_mouse_local())


## is the mouse inside this shape (poster coordinates)? For a control whose drawn edge leans
func _poly_hot(pts: PackedVector2Array) -> bool:
	return Geometry2D.is_point_in_polygon(_mouse_local(), pts)


## register a click target, given in poster coordinates; `poly` (a shape that leans, say) narrows it
func _hit(r: Rect2, what: String, arg: int, poly := PackedVector2Array()) -> void:
	var box := Rect2(r.position + _poster_pos, r.size)
	if poly.size() > 2:
		_hits.append([box, what, arg, UI.moved(poly, _poster_pos)])
	else:
		_hits.append([box, what, arg])


# ---------- controls ----------

## A row of choices, right-aligned at `right`; the chosen one is a paper tab. Each choice is a click
## target for `action` (arg = its index). Returns the row's left edge.
func _seg(right: float, y: float, items: Array, sel: int, action: String, size := 11) -> float:
	var widths: Array = items.map(func(s): return _tw(s, size, UI.CAPS) + 18.0)
	var total := 0.0
	for w in widths:
		total += w
	var x := right - total
	var left := x
	var paper := Palette.PRINT_PAPER
	var grey := Palette.PRINT_GREY
	for i in items.size():
		var r := Rect2(x, y, widths[i], 20.0)
		var hot := i != sel and _hot(r)
		if i == sel:
			UI.fill(self, UI.cut_rect(r, [0.0, 3.0, 0.0, 3.0]), paper)
		elif hot:
			UI.fill(self, UI.cut_rect(r, [0.0, 3.0, 0.0, 3.0]), Color(1, 1, 1, 0.09))
		UI.text(self, items[i], Vector2(x + widths[i] / 2.0, y + 14.0), size,
			Palette.PRINT_INK if i == sel else paper if hot else grey, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		_hit(r, action, i)
		x += widths[i]
	return left


## a small on/off tab with a label, right-aligned at `right`; returns its left edge
func _toggle(right: float, y: float, label: String, on: bool, action: String) -> float:
	var size := 11
	var w := _tw(label.to_upper(), size, UI.CAPS) + 26.0
	var x := right - w
	var r := Rect2(x, y, w, 20.0)
	var paper := Palette.PRINT_PAPER
	if _hot(r):
		UI.fill(self, UI.cut_rect(r, [0.0, 3.0, 0.0, 3.0]), Color(1, 1, 1, 0.07))
	var box := Rect2(x + 2.0, y + 4.0, 12.0, 12.0)
	UI.fill(self, UI.cut_rect(box, [0.0, 2.0, 0.0, 2.0]), paper if on else Color(0, 0, 0, 0))
	UI.outline(self, UI.cut_rect(box, [0.0, 2.0, 0.0, 2.0]), paper if on else Color(1, 1, 1, 0.35), 1.0)
	if on:
		draw_line(Vector2(x + 5, y + 10), Vector2(x + 7, y + 12.5), Palette.PRINT_INK, 1.6)
		draw_line(Vector2(x + 7, y + 12.5), Vector2(x + 11.5, y + 6.5), Palette.PRINT_INK, 1.6)
	UI.text(self, label.to_upper(), Vector2(x + 20.0, y + 14.0), size, paper if on else Palette.PRINT_GREY, UI.CAPS)
	_hit(r, action, 0)
	return x - 10.0


## which key layout's runs are in view; click (or Y) for the next one with runs
func _layout_button(right: float, y: float) -> void:
	var label := "KEYS  %s" % layout.to_upper()
	var w := UI.tw(label, 10, UI.CAPS) + 20.0
	var r := Rect2(right - w, y + 1.0, w, 18.0)
	if _hot(r):
		UI.fill(self, UI.cut_rect(r, [0.0, 2.0, 0.0, 2.0]), Color(1, 1, 1, 0.07))
	UI.outline(self, UI.cut_rect(r, [0.0, 2.0, 0.0, 2.0]), Color(1, 1, 1, 0.3), 1.0)
	UI.text(self, label, Vector2(r.position.x + 10.0, r.position.y + 13.0), 10, Palette.PRINT_PAPER, UI.CAPS)
	_hit(r, "layout", 0)


## a printed tag on the paper: ink text, the run's colour as a tick
func _tag(x: float, y: float, text: String, col: Color) -> float:
	var w := UI.tw(text, 12, UI.CAPS) + 26.0
	var r := Rect2(x, y, w, 22.0)
	var pts := UI.cut_rect(r, [0.0, 4.0, 0.0, 4.0])
	UI.fill(self, pts, Color(Palette.PRINT_INK, 0.05))
	UI.outline(self, pts, Color(Palette.PRINT_INK, 0.3), 1.0)
	draw_rect(Rect2(x + 8.0, y + 5.0, 3.0, 12.0), col)
	UI.text(self, text, Vector2(x + 17.0, y + 16.0), 12, Palette.PRINT_INK, UI.CAPS)
	return x + w + 8.0


# ---------- drawing ----------

func _draw() -> void:
	var W := size.x
	var H := size.y
	_poster_pos = Vector2(maxf(POSTER_MIN.x, roundf((W - POSTER_SIZE.x) / 2.0)), maxf(POSTER_MIN.y, roundf((H - POSTER_SIZE.y - FOOT_H) / 2.0)))
	_hits.clear()
	_over.size = size
	_draw_wall(W, H)
	UI.poster(self, _poster_pos + POSTER_SIZE / 2.0, POSTER_SIZE, 0.0, Palette.PRINT_STOCK)
	if _runs.is_empty():
		spots.visible = false
		_plot = Rect2()
		_hover = -1
		_draw_empty()
	else:
		if _d.is_empty():  # the first frame, before _process has run
			_ease_run(0.0)
		_draw_run()
		_draw_band()
	UI.poster_end(self)
	_draw_foot(W, H)


func _draw_wall(W: float, H: float) -> void:
	draw_rect(Rect2(0, 0, W, H), Palette.PRINT_INK)
	var tint := _tint()
	UI.glow(self, _poster_pos + Vector2(POSTER_SIZE.x * 0.86, 60.0), 520.0, Color(tint, 0.11))
	UI.glow(self, _poster_pos + Vector2(120.0, POSTER_SIZE.y - 40.0), 360.0, Color(tint, 0.07))


## where the key-hint row's baseline sits: on the wall, clear of the paper's bottom edge
func _foot_y(H: float) -> float:
	return minf(H - 10.0, _poster_pos.y + POSTER_SIZE.y + 24.0)


func _draw_foot(W: float, H: float) -> void:
	var x := 28.0
	var y := _foot_y(H)
	var copied := Time.get_ticks_msec() - _copied_at < 2000
	for hint in [["← →", "Run"], ["1-5", "Measure"], ["Tab", "Scope"], ["W", "Runs shown"], ["` / Space", "Play again"], ["C", "Copied" if copied else "Copy log row"], ["D", "Diagnose"], ["Esc", "Back"]]:
		x = UI.keycap(self, hint[0], hint[1], x, y, Color(Palette.PRINT_PAPER, 0.85), Color(Palette.PRINT_GREY, 0.8))
	if _info.get("report", "") != "":
		UI.text(self, "debug report: reports/%s" % str(_info.report).get_file(), Vector2(W - 24, y), 9, Color(Palette.PRINT_GREY, 0.55), UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)


# ---- the paper: this run

## the scorecard: cover, the result slab, the title, the run's miss map and its numbers
func _draw_run() -> void:
	var r := _cur()
	_draw_cover(r)
	_draw_slab(r)
	_draw_title(r)
	_draw_miss(r)
	_draw_facts(r)


## the cover, cut like every slab on this page (crossfades when the selection moves)
func _draw_cover(r: Dictionary) -> void:
	var lc := _run_colour(r)
	var dir := str(r.get("dir", entry.get("dir", "")))
	var info := [dir, str(r.get("title", entry.get("title", "?"))).left(1).to_upper(), lc]
	var cst := _fade.touch("cover", info)
	var ck := Fader.ease_out(cst.t)
	if ck < 1.0:
		_cover_art(cst.prev, 1.0)
	_cover_art(info, ck)
	UI.outline(self, UI.cut_panel_pts(COVER), Color(Palette.PRINT_INK, 0.22), 1.0)


## a cover (or its course-colour stand-in with the title's first letter) at `a` alpha
func _cover_art(info: Array, a: float) -> void:
	var pts := UI.cut_panel_pts(COVER)
	var cv = browser.cover_for(str(info[0])) if browser and str(info[0]) != "" else null
	if cv:
		UI.cover_poly(self, pts, COVER, cv[0], Color(1, 1, 1, a))
	else:
		UI.fill(self, pts, Color(info[2], a))
		UI.text(self, str(info[1]), COVER.get_center() + Vector2(0, 52), 150, Color(Palette.PRINT_INK, 0.85 * a), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)


## the course name a run is shown under: a .tkc chart's header name, else the course
func _course_label(r: Dictionary) -> String:
	if r.is_empty():
		return course_name
	return History.display_course(r)


## what the band's header says the scope is: the chart in view, by the name it is shown under
func _scope_course() -> String:
	return _course_label(_cur())


## the result: the verb and the course small, the GOOD share as the hero, on the course colour
func _draw_slab(r: Dictionary) -> void:
	var ink := Palette.PRINT_INK
	var lc := _run_colour(r)
	var pts := UI.cut_panel_pts(SLAB)
	UI.fill(self, pts, lc)
	UI.halftone_in(self, pts, 13.0, 6.5, Vector3(0.05, 0.0002, 0.0034), Palette.ink_tinted(lc))
	var course := _course_label(r).to_upper()
	var level := str(r.level) if r.has("level") else "%.0f" % _entry_level()
	var lamp := History.lamp_of(r) if not r.is_empty() else 0
	var forfeit: bool = r.get("forfeit", false) if not r.is_empty() else false
	var grade: String = "NO RUN YET" if r.is_empty() else "LEFT EARLY" if forfeit else History.LAMP_NAMES[lamp]
	var lamp_col: Color = Color(ink, 0.35) if forfeit or r.is_empty() else Browser.LAMP_COL[lamp]
	draw_rect(Rect2(670, 18, 4, 14), lamp_col)
	_fade.text(self, "grade", "%s  ★%s   ·   %s" % [course, level, grade], Vector2(682, 32), 12, ink, UI.CAPS)
	UI.text(self, "RUNS PLAYED" if r.is_empty() else "GOOD SHARE", Vector2(SLAB.end.x - 34, 32), 12, Color(ink, 0.72), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	var pct := "%.1f%%" % (_d.fg * 100.0) if not r.is_empty() else "0"
	var hs := UI.HERO
	var avail := SLAB.size.x - 72.0
	var wd := UI.tw(pct, hs, UI.NUM)
	if wd > avail:
		hs = maxi(24, int(hs * avail / wd))
	UI.text(self, pct, Vector2(670, 230), hs, ink, UI.NUM)


## the title as drawn: line 0 and line 1 (empty when there is one line), each cut to the title column
func _title_lines(r: Dictionary) -> Array:
	var lines := UI.wrap(str(r.get("title", entry.get("title", "Progress"))), TITLE_W, 52, UI.BOLD)
	if lines.is_empty():
		return ["", ""]
	# a title with no spaces to break on is cut like line 1 is, or it would run out of the paper
	return [UI.fit(lines[0], TITLE_W, 52, UI.BOLD), UI.fit(" ".join(lines.slice(1)), TITLE_W, 52, UI.BOLD) if lines.size() > 1 else ""]


## the date, run index, song title and tags
func _draw_title(r: Dictionary) -> void:
	var ink := Palette.PRINT_INK
	var grey := Color(Palette.PRINT_INK, 0.62)
	var when := ""
	if not r.is_empty():
		when = UI.stamp(r.t, true).to_upper()
		if _is_transient(r):
			when += "   ·   NOT SAVED"
		_fade.text(self, "when", UI.fit("%s   ·   RUN %d OF %d" % [when, _sel + 1, _runs.size()], TITLE_W, 12, UI.CAPS),
			Vector2(TITLE_X, 24), 12, grey, UI.CAPS)
	else:
		UI.text(self, "PROGRESS", Vector2(TITLE_X, 24), 12, grey, UI.CAPS)
	var lines := _title_lines(r)
	_fade.text(self, "title0", lines[0], Vector2(TITLE_X, 92), 52, ink, UI.BOLD)
	if lines[1] != "":
		_fade.text(self, "title1", lines[1], Vector2(TITLE_X, 154), 52, ink, UI.BOLD)
	var artist := str(entry.get("sub", "")) if (r.is_empty() or str(entry.get("dir", "")) == str(r.dir)) else ""
	_fade.text(self, "sub", UI.fit(artist, TITLE_W, 14), Vector2(TITLE_X, 178), 14, Color(ink, 0.7))
	var cx := TITLE_X
	var lc := _run_colour(r)
	var tags: Array = []
	if not r.is_empty():
		tags.append(["%s  ★%s" % [_course_label(r).to_upper(), r.level], lc])
		if not is_equal_approx(float(r.get("speed", 1.0)), 1.0):
			tags.append(["%s×" % ("%.2f" % float(r.speed)).trim_suffix("0"), grey])
		if int(r.get("from", 1)) > 1 or int(r.get("to", 0)) > 0:
			tags.append(["M%d–%s" % [int(r.from), str(int(r.to)) if int(r.get("to", 0)) > 0 else "END"], grey])
		if History.layout_of(r) != History.DEFAULT_LAYOUT:
			tags.append([History.layout_of(r).to_upper(), grey])
		if r.get("autoplay", false):
			tags.append(["AUTOPLAY", grey])
	else:
		tags.append(["%s  ★%.0f" % [course_name.to_upper(), _entry_level()], lc])
	# one row of tags; with all five (course, speed, range, layout, autoplay) it wraps to a second
	# row instead of running into the result slab
	var cy := 190.0
	for t in tags:
		var w := UI.tw(t[0], 12, UI.CAPS) + 26.0
		if cx > TITLE_X and cx + w > SLAB.position.x - 12.0:
			cx = TITLE_X
			cy += 26.0
		cx = _tag(cx, cy, t[0], t[1])


## the run's other numbers, small, around the hero
func _draw_facts(r: Dictionary) -> void:
	var ink := Palette.PRINT_INK
	var grey := Color(Palette.PRINT_INK, 0.62)
	var lc := _run_colour(r)
	# score and how it compares with your best
	UI.text(self, "SCORE", Vector2(24, 310), 12, grey, UI.CAPS)
	UI.text(self, UI.grouped(roundi(_d.score)), Vector2(24, 356), 52, ink, UI.NUM)
	if _cmp_t != float(r.t):
		_cmp_t = float(r.t)
		_cmp_best = History.best_before(r) if not r.is_empty() else -1
	var score := int(r.get("score", 0))
	var cmp := ""
	var cmp_col := grey
	if r.is_empty():
		cmp = ""
	elif r.get("autoplay", false):
		cmp = "AUTOPLAY  ·  NOT SAVED"
	elif r.get("forfeit", false):
		cmp = "THE RUN WAS NOT FINISHED"
	elif _cmp_best < 0:
		cmp = "FIRST RUN OF THIS KIND"
	elif score > _cmp_best:
		cmp = "NEW BEST   +%s   (WAS %s)" % [UI.grouped(score - _cmp_best), UI.grouped(_cmp_best)]
		cmp_col = lc
	else:
		cmp = "BEST %s   (%s)" % [UI.grouped(_cmp_best), UI.grouped(score - _cmp_best)]
	_fade.text(self, "cmp", cmp, Vector2(24, 378), 12, cmp_col, UI.CAPS)
	# the accuracy ring: GOOD / OK / BAD, coloured as the judgements are
	var rc := Vector2(392, 348)
	draw_arc(rc, 36.0, 0.0, TAU, 64, Color(ink, 0.12), 9.0, true)
	UI.ring(self, rc, 36.0, 9.0, [[_d.fg, Player.JUDGE_COL.good], [_d.fo, Player.JUDGE_COL.ok], [_d.fb, Player.JUDGE_COL.bad]], 1.0, 2.5)
	UI.text(self, "%.1f%%" % (_d.fg * 100.0), rc + Vector2(0, 5), 14, ink, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	UI.text(self, "GOOD", rc + Vector2(0, 20), 10, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	var counts := [["GOOD", _d.good, Player.JUDGE_COL.good], ["OK", _d.ok, Player.JUDGE_COL.ok], ["BAD", _d.bad, Player.JUDGE_COL.bad]]
	for i in 3:
		var yb := 324.0 + i * 28.0
		draw_rect(Rect2(448, yb - 13, 3, 16), counts[i][2])
		UI.text(self, counts[i][0], Vector2(458, yb), 12, grey, UI.CAPS)
		UI.text(self, str(roundi(counts[i][1])), Vector2(610, yb), 14, ink, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	# alternation: clean share and the slips in it, as a bar
	UI.text(self, "ALTERNATION", Vector2(644, 310), 12, grey, UI.CAPS)
	var alt_on: bool = not r.is_empty() and History.is_alternating(History.layout_of(r))
	if alt_on:
		var checked := int(r.get("checked", 0))
		UI.text(self, "%.1f%%" % _d.clean if checked > 0 else "–", Vector2(644, 332), 14, ink, UI.NUM)
		var bar := Rect2(644, 342, 128, 4)
		draw_rect(bar, Color(ink, 0.14))
		if checked > 0:
			draw_rect(Rect2(bar.position.x, bar.position.y, bar.size.x, bar.size.y), Color(lc, 0.9))
			var sw: float = bar.size.x * _d.slips / maxf(1.0, _d.checked)
			draw_rect(Rect2(bar.end.x - sw, bar.position.y, sw, bar.size.y), Hud.SLIP_COL)
		UI.text(self, "%d SLIPS IN %d NOTES" % [roundi(_d.slips), checked], Vector2(644, 360), 10, grey, UI.CAPS)
	else:
		UI.text(self, "NOT SCORED ON %s" % History.layout_of(r).to_upper(), Vector2(644, 332), 10, grey, UI.CAPS)
	# timing: where the hits landed, early to late, the GOOD window shaded
	UI.text(self, "TIMING", Vector2(812, 310), 12, grey, UI.CAPS)
	var has_hits := int(r.get("hits", 0)) >= History.MIN_JUDGED
	if has_hits:
		UI.text(self, "%.1f MS %s  ·  ±%.1f" % [absf(_d.mean), "LATE" if _d.mean >= 0.0 else "EARLY", _d.sd],
			Vector2(1084, 310), 10, ink, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	var hrect := Rect2(812, 318, 272, 54)
	var base := hrect.end.y
	var top := hrect.position.y
	var cx := hrect.get_center().x
	var half := History.HIST_RANGE
	var good_w: float = Player.WIN.good / half * hrect.size.x / 2.0
	draw_rect(Rect2(cx - good_w, top, good_w * 2.0, base - top), Color(Player.JUDGE_COL.good, 0.12))
	var peak := 1.0
	for v in _hist_d:
		peak = maxf(peak, v)
	var bw := hrect.size.x / History.HIST_BINS
	var has_hist: bool = r.get("hist") is Array
	if has_hist:
		for i in History.HIST_BINS:
			if _hist_d[i] < 0.05:
				continue
			var h := _hist_d[i] / peak * (base - top - 2.0)
			var mid := (i + 0.5) / History.HIST_BINS * 2.0 * half - half
			var col: Color = Player.JUDGE_COL.good if absf(mid) <= Player.WIN.good else Player.JUDGE_COL.ok
			draw_rect(Rect2(hrect.position.x + i * bw + 0.5, base - h, maxf(1.0, bw - 1.0), h), Color(col, 0.9))
	elif has_hits:  # an older run: no per-hit record, only the average and the spread
		var sdw: float = clampf(_d.sd / 1000.0 / half, 0.0, 1.0) * hrect.size.x / 2.0
		var mx := cx + clampf(_d.mean / 1000.0 / half, -1.0, 1.0) * hrect.size.x / 2.0
		draw_rect(Rect2(mx - sdw, base - 22.0, sdw * 2.0, 22.0), Color(lc, 0.4))
		UI.text(self, "SAVED WITHOUT PER-HIT TIMES", Vector2(cx, top + 12.0), 9, Color(grey, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	draw_line(Vector2(hrect.position.x, base), Vector2(hrect.end.x, base), Color(ink, 0.3), 1.0)
	draw_line(Vector2(cx, top), Vector2(cx, base + 3.0), Color(ink, 0.45), 1.0)
	if has_hits:
		var mx2 := cx + clampf(_d.mean / 1000.0 / half, -1.0, 1.0) * hrect.size.x / 2.0
		draw_colored_polygon(PackedVector2Array([Vector2(mx2 - 4.0, top - 4.0), Vector2(mx2 + 4.0, top - 4.0), Vector2(mx2, top + 2.0)]), ink)
	UI.text(self, "◂ FAST", Vector2(hrect.position.x, 384), 10, Color(grey, 0.85), UI.CAPS)
	UI.text(self, "SLOW ▸", Vector2(hrect.end.x, 384), 10, Color(grey, 0.85), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	# the small numbers at the paper's right edge: a label and its value on one line
	var small := [["GAUGE", "%.0f%%" % _d.gauge], ["MAX COMBO", str(roundi(_d.combo))], ["DRUMROLL", str(roundi(_d.drum))]]
	if str(r.get("route", "")) != "":
		small.append(["BRANCHES", str(r.route)])
	for i in small.size():
		var sy := 316.0 + i * 18.0
		UI.text(self, small[i][0], Vector2(1104, sy), 9, grey, UI.CAPS)
		UI.text(self, small[i][1], Vector2(1212, sy), 14, ink, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)


## the row's title: the measure range, and "nothing went wrong" only when the run has measures to be wrong in
func _miss_head(r: Dictionary) -> String:
	var n := _miss_d.size()
	var head := "WHERE IT WENT WRONG"
	if n > 0:
		head += "   ·   M%d–%d" % [int(r.get("from", 1)), int(r.get("from", 1)) + maxi(0, n - 1)]
	if n > 0 and not r.is_empty() and History.worst_measures(r, 3).is_empty():
		head += "   ·   NOTHING WENT WRONG"
	return head


## the worst measures as tags that fit, the worst first and the whole row right-aligned to the paper's margin:
## [[x, text, colour]] — counted from the worst, so the worst measure is never the one dropped
func _miss_tags(r: Dictionary) -> Array:
	var labels: Array = []
	if not r.is_empty():
		for wst in History.worst_measures(r, 3):
			var parts := []
			if wst.bad:
				parts.append("%d BAD" % wst.bad)
			if wst.ok:
				parts.append("%d OK" % wst.ok)
			if wst.slip:
				parts.append("%d SLIP" % wst.slip)
			labels.append(["M%d  %s" % [wst.m, " · ".join(parts)], Hud.BAD_COL if wst.bad > 0 else Color(Palette.PRINT_INK, 0.62)])
	var widths: Array = labels.map(func(l): return UI.tw(l[0], 12, UI.CAPS) + 26.0)
	var used := 0.0
	var fit := 0
	for i in labels.size():
		var w: float = widths[i] + (8.0 if fit > 0 else 0.0)
		if 1212.0 - used - w < 700.0:
			break
		used += w
		fit += 1
	var out: Array = []
	var tx := 1212.0
	for i in fit:
		tx -= widths[i]
		out.append([tx, labels[i][0], labels[i][1]])
		tx -= 8.0
	return out


## the run from start to end, a cell a measure: brighter = more went wrong; the worst measures as tags
func _draw_miss(r: Dictionary) -> void:
	var ink := Palette.PRINT_INK
	var grey := Color(Palette.PRINT_INK, 0.62)
	var lc := _run_colour(r)
	var n := _miss_d.size()
	var bar := Rect2(24, 268, 1188, 16)
	draw_rect(bar, Color(ink, 0.07))
	UI.text(self, _miss_head(r), Vector2(24, 258), 12, grey, UI.CAPS)
	for t in _miss_tags(r):
		_tag(t[0], 244.0, t[1], t[2])
	if n == 0:
		UI.text(self, "NO MEASURE DATA FOR THIS RUN", Vector2(bar.get_center().x, 279), 10, Color(grey, 0.9), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		var top := 0.0001
		for v in _miss_d:
			top = maxf(top, v)
		var cw := bar.size.x / n
		for k in n:
			if _miss_d[k] < 0.0:
				continue
			var t := pow(clampf(_miss_d[k] / top, 0.0, 1.0), 0.75)
			draw_rect(Rect2(bar.position.x + k * cw, bar.position.y, maxf(1.0, cw - (1.0 if cw >= 4.0 else 0.0)), bar.size.y), Color(ink, 0.12).lerp(lc, t))
	draw_rect(bar, Color(ink, 0.3), false, 1.0)


func _is_transient(r: Dictionary) -> bool:
	return not _transient.is_empty() and float(r.t) == float(_transient.t)


# ---- the band: progress ----

## the strip's legend: what a cell is, which way is worse, and how many runs have the data for it
func _strip_legend() -> String:
	return "start to end of the song  ·  brighter = worse  ·  %d run%s with measure data" % [spots.runs.size(), "" if spots.runs.size() == 1 else "s"]


func _draw_band() -> void:
	UI.ink_band(self, BAND, Palette.PRINT_INK)
	_draw_band_header()
	_draw_tiles(24.0, 442.0, 666.0)
	_draw_chart(METRICS[metric], CHART)
	# where you miss: the title row and its kind tabs, then the strip itself
	var head := "WHERE YOU MISS"
	if _runs.size() > 1:
		head += "   ·   %s – %s" % [UI.stamp(_runs[0].t).to_upper(), UI.stamp(_runs[-1].t).to_upper()]
	UI.text(self, UI.fit(head, 300.0, 12, UI.CAPS), Vector2(706, 452), 12, Palette.PRINT_PAPER, UI.CAPS)
	UI.text(self, UI.fit(_strip_legend(), 506.0, 9, UI.CAPS), Vector2(706, 468), 9, Palette.PRINT_GREY, UI.CAPS)
	_seg(1212.0, 442.0, ["MISSED", "NOT GOOD", "SLIPS"], miss_kind, "miss", 10)
	spots.visible = true
	spots.position = _pg(Vector2(706, 478))
	spots.size = Vector2(506, 178)
	spots.highlight_t = _sel_t
	_hover = _hover_index()


func _draw_band_empty() -> void:
	UI.ink_band(self, BAND, Palette.PRINT_INK)
	_draw_band_header()
	# the frames the data would fill: the page keeps its shape, honest about the empty paper
	var chart := CHART
	UI.outline(self, UI.cut_panel_pts(chart), Color(1, 1, 1, 0.14), 1.0)
	UI.text(self, "NO RUNS TO CHART YET", Vector2(chart.get_center().x, chart.get_center().y - 2), 12, Palette.PRINT_PAPER, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	UI.text(self, "play a song and its results are saved here", Vector2(chart.get_center().x, chart.get_center().y + 16), 11, Palette.PRINT_GREY, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
	var box := Rect2(706, 442, 506, 214)
	UI.outline(self, UI.cut_panel_pts(box), Color(1, 1, 1, 0.14), 1.0)
	UI.text(self, "NO RUNS TO PLOT YET", Vector2(box.get_center().x, box.get_center().y), 12, Palette.PRINT_PAPER, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_band_header() -> void:
	var paper := Palette.PRINT_PAPER
	var grey := Palette.PRINT_GREY
	UI.text(self, "PROGRESS", Vector2(24, 433), 12, paper, UI.CAPS)
	var right := 1212.0
	var kw := UI.tw("KEYS  %s" % layout.to_upper(), 10, UI.CAPS) + 20.0
	_layout_button(right, 420.0)
	right -= kw + 14.0
	right = _toggle(right, 420.0, "left-early", show_forfeit, "forfeit")
	right = _toggle(right, 420.0, "practice", show_partial, "partial")
	right -= 8.0
	_rule(right, 424.0, 12.0)
	right -= 12.0
	right = _seg(right, 420.0, ["LAST 30", "LAST 100", "ALL"], window_i, "window")
	right -= 8.0
	_rule(right, 424.0, 12.0)
	right -= 12.0
	right = _seg(right, 420.0, ["THIS CHART", "ALL SONGS"], 0 if scope_chart and not entry.is_empty() else 1, "scope")
	var what := "ALL SONGS"
	if scope_chart and not entry.is_empty():
		what = ("%s  ·  %s" % [entry.get("title", "?"), _scope_course()]).to_upper()
	var info := "%d RUN%s" % [_count_all, "" if _count_all == 1 else "S"]
	if _runs.size() < _count_all:
		info += "  (LAST %d SHOWN)" % _runs.size()
	if _runs.size():
		var best := 0
		for r in _runs:
			if not r.get("forfeit", false):
				best = maxi(best, int(r.score))
		info += "  ·  BEST %s" % UI.grouped(best)
	var x := 24.0 + UI.tw("PROGRESS  ", 12, UI.CAPS)
	UI.text(self, UI.fit("%s   ·   %s" % [what, info], right - x - 16.0, 12), Vector2(x, 433), 12, grey)


## a hairline between two groups of tabs
func _rule(x: float, y: float, h: float) -> void:
	draw_line(Vector2(x, y), Vector2(x, y + h), Color(1, 1, 1, 0.18), 1.0)


## five tabs, a measure each: its latest value, better or worse than before, a sparkline. A tab is a click.
func _draw_tiles(x0: float, y: float, w: float) -> void:
	var gap := 8.0
	var tw := (w - gap * (METRICS.size() - 1)) / METRICS.size()
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var grey := Palette.PRINT_GREY
	for i in METRICS.size():
		var m: Dictionary = METRICS[i]
		var r := Rect2(x0 + i * (tw + gap), y, tw, 56.0)
		var on := i == metric
		var pts := UI.cut_panel_pts(r)
		var hot := not on and _poly_hot(pts)
		UI.fill(self, pts, paper if on else Color(1, 1, 1, 0.06 if hot else 0.035))
		UI.outline(self, pts, paper if on else Color(1, 1, 1, 0.16 if hot else 0.1), 1.0)
		_hit(r, "metric", i, pts)  # its click follows the lean too
		var vals := _tile_values(m)
		var last := NAN
		for k in range(vals.size() - 1, -1, -1):
			if not is_nan(vals[k]):
				last = vals[k]
				break
		UI.text(self, UI.fit(m.title.to_upper(), tw - 14.0, 11, UI.CAPS), Vector2(r.position.x + 10, r.position.y + 16), 11, ink if on else grey, UI.CAPS)
		var fmt: Callable = m.get("tile_fmt", m.fmt)
		UI.text(self, fmt.call(last) if not is_nan(last) else "–", Vector2(r.position.x + 10, r.position.y + 38), 14, ink if on else paper, UI.NUM)
		var v := _verdict(m, _trend(vals))
		UI.text(self, _tile_word(v, tw), Vector2(r.position.x + 10, r.position.y + 51), 10, v.col if not on else ink, UI.CAPS)
		_sparkline(Rect2(r.end.x - 42, r.position.y + 40, 32, 12), _rolling(vals), ink if on else Palette.PRINT_GREY)


## a tab's verdict line, cut to the space left of its sparkline ("few runs" is the longest of the words)
func _tile_word(v: Dictionary, tw: float) -> String:
	return UI.fit(v.arrow + v.word, tw - 58.0, 10, UI.CAPS)


func _sparkline(r: Rect2, v: PackedFloat32Array, col: Color) -> void:
	var lo := INF
	var hi := -INF
	for x in v:
		if not is_nan(x):
			lo = minf(lo, x)
			hi = maxf(hi, x)
	if lo == INF or v.size() < 2:
		return
	if hi - lo < 1e-6:
		lo -= 1.0
		hi += 1.0
	var pts := PackedVector2Array()
	for i in v.size():
		if not is_nan(v[i]):
			pts.append(Vector2(r.position.x + r.size.x * i / (v.size() - 1), r.end.y - (v[i] - lo) / (hi - lo) * r.size.y))
	if pts.size() >= 2:
		draw_polyline(pts, col, 1.3, true)
		draw_circle(pts[-1], 2.0, col)


## x of run i inside a plot
func _x_of(i: int, plot: Rect2) -> float:
	var n := _runs.size()
	return plot.position.x + plot.size.x * (0.5 if n <= 1 else float(i) / (n - 1))


func _hover_index() -> int:
	if _plot.size == Vector2.ZERO:
		return -1
	var m := _mouse_local()
	if not Rect2(_plot.position.x - 12, _plot.position.y - 6, _plot.size.x + 24, _plot.size.y + 12).has_point(m):
		return -1
	var n := _runs.size()
	if n <= 1:
		return 0
	return clampi(roundi((m.x - _plot.position.x) / _plot.size.x * (n - 1)), 0, n - 1)


func _tick(m: Dictionary, v: float) -> String:
	if m.id == "score":
		return "%dk" % roundi(v / 1000.0) if absf(v) >= 1000.0 else str(roundi(v))
	if m.get("pct", false):
		return "%d%%" % roundi(v)
	if is_equal_approx(v, roundf(v)):  # whole numbers without the decimals
		return "0" if v == 0.0 else ("%+d ms" % roundi(v))
	return m.fmt.call(v)


## where the chart panel's right edge is at y (poster coordinates): it leans back toward its foot, so what is
## drawn inside stops short of it
func _chart_right(y: float) -> float:
	return CHART.end.x - UI.SLANT * (y - CHART.position.y)


func _draw_chart(m: Dictionary, rect: Rect2) -> void:
	var ink := Palette.PRINT_INK
	var paper := Palette.PRINT_PAPER
	var grey := Palette.PRINT_GREY
	var lc := _run_colour(_cur())
	var pts := UI.cut_panel_pts(rect)
	UI.fill(self, pts, Color(1, 1, 1, 0.045))
	UI.outline(self, pts, Color(1, 1, 1, 0.16), 1.0)
	UI.text(self, m.title, Vector2(rect.position.x + 12, rect.position.y + 18), 14, paper, UI.BOLD)
	var legend_w := 0.0
	if m.has("names"):  # two lines: say which is which (the second, plain line is right-most)
		var ly := rect.position.y + 17.0
		var x1 := rect.end.x - 12.0
		UI.text(self, m.names[1], Vector2(x1, ly), 10, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		var sw := x1 - _tw(m.names[1], 10, UI.CAPS) - 8.0
		draw_line(Vector2(sw - 12, ly - 4), Vector2(sw, ly - 4), grey, 2.0)
		var x0 := sw - 26.0
		UI.text(self, m.names[0], Vector2(x0, ly), 10, grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		var dx := x0 - _tw(m.names[0], 10, UI.CAPS) - 10.0
		draw_circle(Vector2(dx, ly - 4), 3.0, lc)
		legend_w = rect.end.x - dx + 16.0
	if m.sub != "":
		UI.text(self, UI.fit(m.sub, rect.size.x - 24.0 - _tw(m.title, 14) - 12.0 - legend_w, 10), Vector2(rect.position.x + 12 + _tw(m.title, 14) + 12, rect.position.y + 18), 10, grey)
	var vals := _values(m, "f")
	var vals2 := _values(m, "f2")
	var errs := _values(m, "err")
	# the panel's right edge leans in toward its foot: stop the plot short of it, so the last dot, its line
	# and the last date label stay on the panel instead of crossing the cut
	var plot := Rect2(rect.position.x + 58, rect.position.y + 26, _chart_right(rect.end.y - 26.0) - rect.position.x - 58 - 10, rect.size.y - 26 - 26)
	_plot = plot
	var lo := INF
	var hi := -INF
	for i in vals.size():
		if is_nan(vals[i]):
			continue
		var e := errs[i] if errs.size() and not is_nan(errs[i]) else 0.0
		lo = minf(lo, vals[i] - e)
		hi = maxf(hi, vals[i] + e)
	for v in vals2:
		if not is_nan(v):
			lo = minf(lo, v)
			hi = maxf(hi, v)
	if lo == INF:
		UI.text(self, "no data for this measure yet", Vector2(plot.get_center().x, plot.get_center().y), 12, grey, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		return
	if m.has("lo"):
		lo = minf(lo, m.lo)
	if m.get("pct", false):
		hi = 100.0
	if m.get("signed", false):
		var e := maxf(maxf(absf(lo), absf(hi)), 1.0)
		lo = -e
		hi = e
	var ax := _nice(lo, hi)
	lo = ax[0]
	hi = minf(ax[1], 100.0) if m.get("pct", false) else ax[1]
	var step: float = ax[2]
	var t := lo
	while t <= hi + step * 0.01:  # grid and labels, quiet
		var y := plot.end.y - (t - lo) / (hi - lo) * plot.size.y
		var zero: bool = m.get("signed", false) and absf(t) < step * 0.01
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(paper, 0.22 if zero else 0.08), 1.2 if zero else 1.0)
		UI.text(self, _tick(m, t), Vector2(plot.position.x - 8, y + 4), 10, grey, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
		t += step
	if m.get("signed", false):
		UI.text(self, "late", Vector2(plot.end.x - 3, plot.position.y + 11), 9, Color(grey, 0.8), UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
		UI.text(self, "early", Vector2(plot.end.x - 3, plot.end.y - 4), 9, Color(grey, 0.8), UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
	if _runs.size() > 1:  # x labels: first, middle and last run date
		UI.text(self, UI.stamp(_runs[0].t), Vector2(plot.position.x, rect.end.y - 7), 10, grey)
		UI.text(self, UI.stamp(_runs[-1].t), Vector2(plot.end.x, rect.end.y - 7), 10, grey, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
		if _runs.size() > 6:
			UI.text(self, UI.stamp(_runs[_runs.size() / 2].t), Vector2(plot.get_center().x, rect.end.y - 7), 10, grey, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		UI.text(self, UI.stamp(_runs[0].t), Vector2(plot.get_center().x, rect.end.y - 7), 10, grey, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
	var yof := func(v: float) -> float: return plot.end.y - (clampf(v, lo, hi) - lo) / (hi - lo) * plot.size.y
	if not vals2.is_empty():  # the second series first, so the main one sits on top
		_line(_rolling(vals2), plot, yof, grey, 1.4)
	var dot := 3.0 if _runs.size() <= 60 else 2.0
	for i in vals.size():
		if is_nan(vals[i]):
			continue
		var px := _x_of(i, plot)
		if errs.size() and not is_nan(errs[i]):  # the spread of this run's hits
			draw_line(Vector2(px, yof.call(vals[i] - errs[i])), Vector2(px, yof.call(vals[i] + errs[i])), Color(lc, 0.35), 1.6)
		draw_circle(Vector2(px, yof.call(vals[i])), dot, Color(lc, 0.7), true, -1, true)
	_line(_rolling(vals), plot, yof, lc, 2.2)
	# the selected run: a line and a ring; the run under the mouse: a fainter line and a dot
	for pair in [[_hover, false], [_sel, true]]:
		var idx: int = pair[0]
		if idx < 0 or idx >= vals.size():
			continue
		var hx := _x_of(idx, plot)
		draw_line(Vector2(hx, plot.position.y), Vector2(hx, plot.end.y), Color(paper, 0.45 if pair[1] else 0.22), 1.4 if pair[1] else 1.0)
		if not is_nan(vals[idx]):
			var hp := Vector2(hx, yof.call(vals[idx]))
			draw_circle(hp, 6.5 if pair[1] else 5.5, Palette.PRINT_INK, true, -1, true)
			draw_circle(hp, 4.8 if pair[1] else 4.0, lc if pair[1] else Color(paper, 0.7), true, -1, true)
			if pair[1]:
				draw_circle(hp, 2.6, paper, true, -1, true)


func _line(v: PackedFloat32Array, plot: Rect2, yof: Callable, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in v.size():
		if not is_nan(v[i]):
			pts.append(Vector2(_x_of(i, plot), yof.call(v[i])))
	if pts.size() >= 2:
		draw_polyline(pts, col, width, true)


# ---------- the empty poster ----------

## Progress with nothing to show: the same poster, the hero says 0, and the paper says why.
func _draw_empty() -> void:
	var ink := Palette.PRINT_INK
	var grey := Color(Palette.PRINT_INK, 0.62)
	_draw_cover({})
	_draw_slab({})
	_draw_title({})
	var msg := "NO RUNS YET" if History.all().is_empty() else "NO RUNS MATCH THESE FILTERS"
	UI.text(self, msg, Vector2(24, 344), 52, ink, UI.BOLD)
	var more := "Play a song and its results are saved here, with the numbers and charts this page draws."
	if not History.all().is_empty():
		more = "Other filters (scope, practice runs, left-early runs, keys) leave nothing to show."
	UI.text(self, UI.fit(more, 660, 14), Vector2(24, 372), 14, grey)
	_draw_band_empty()


# ---------- the chart's tooltip ----------

func _draw_overlay() -> void:
	if _hover < 0 or _hover >= _runs.size() or not visible:
		return
	var r: Dictionary = _runs[_hover]
	var W := size.x
	var H := size.y
	var paper := Palette.PRINT_PAPER
	var grey := Palette.PRINT_GREY
	var lines: Array = []
	lines.append([UI.stamp(r.t, true), grey, 12])
	lines.append([UI.fit(str(r.title), 330.0, 14), paper, 14])
	var how := "%s ★%s" % [_course_label(r), r.level]
	if r.get("partial", false):
		how += "  ·  m%d–%s at %s×" % [int(r.get("from", 1)), str(int(r.to)) if int(r.get("to", 0)) > 0 else "end", str(r.get("speed", 1.0))]
	how += "  ·  " + ("left early" if r.get("forfeit", false) else "cleared" if r.get("cleared", false) else "not cleared")
	lines.append([how, grey, 11])
	lines.append(["score %s   gauge %.0f%%" % [UI.grouped(int(r.score)), float(r.gauge)], paper, 12])
	lines.append(["%d GOOD · %d OK · %d BAD   (%.1f%% GOOD)" % [int(r.good), int(r.ok), int(r.bad), History.accuracy(r)], paper, 12])
	var checked := int(r.get("checked", 0))
	if checked > 0:
		lines.append(["alternation: %d slips in %d notes (%.1f%% clean)" % [int(r.slips), checked, History.alternation(r)], paper, 12])
	if int(r.get("hits", 0)) >= History.MIN_JUDGED:
		lines.append(["timing: %.1f ms %s, spread ±%.1f ms" % [absf(float(r.mean_ms)), "late" if float(r.mean_ms) >= 0 else "early", float(r.sd_ms)], paper, 12])
	lines.append(["longest combo %d     click to look at this run" % int(r.get("max_combo", 0)), paper, 12])
	var w := 0.0
	var h := 12.0
	for l in lines:
		w = maxf(w, _tw(l[0], l[2]))
		h += l[2] + 6.0
	w += 26.0
	var m := get_local_mouse_position()
	var pos := Vector2(m.x + 16.0, m.y + 12.0)
	if pos.x + w > W - 8.0:
		pos.x = m.x - 16.0 - w
	pos.y = clampf(pos.y, 8.0, H - h - 8.0)
	_over.draw_rect(Rect2(pos + Vector2(3, 4), Vector2(w, h)), Color(0, 0, 0, 0.45))
	_over.draw_rect(Rect2(pos, Vector2(w, h)), Palette.PRINT_PLATE)
	var box := UI.cut_rect(Rect2(pos, Vector2(w, h)), [0.0, 8.0, 0.0, 8.0])
	UI.outline(_over, box, Color(paper, 0.5), 1.0)
	var y := pos.y + 10.0
	for l in lines:
		y += l[2]
		UI.text(_over, l[0], Vector2(pos.x + 13.0, y), l[2], l[1])
		y += 6.0
