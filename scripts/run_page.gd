class_name RunPage
extends Control
## One page for a run and for your progress (it replaces the old results screen and progress screen).
## You land here when a run ends, or with H in the song list.
##
##   left   THIS RUN: the selected run. Cover and title, the clear lamp, the score counting up and how it
##          compares with your best, an accuracy ring with the counts, a timing histogram, alternation,
##          and a miss map of the run, measure by measure with its worst measures tagged
##   right  PROGRESS: the runs you've played (this chart, or all songs). Five tiles (score, accuracy,
##          alternation, timing, longest combo: the latest value, better or worse than before, a sparkline),
##          the chosen one charted, and under it where in the song you miss, run by run
##   linked the selected run is marked in the chart and its row lit in the miss map; ← → (or a click on a
##          dot or a row) moves to another run and the left side follows
##
## Keys: ← → run · 1-5 measure · Tab scope (this chart / all songs) · W how many runs · P practice runs
## · L left-early runs · G what the miss map counts · Space or ` play it again · C copy the log row · Esc back

signal done

signal play(dir: String, course: String, opts: Dictionary)  ## play a chart again (opts: from, to, speed)
signal diagnose(song: Dictionary, course: String, t: float, key_layout: String)  ## D: the diagnose page, on the run in view

const WINDOWS := [30, 100, 0]  ## runs shown (0 = all)
const AVG := 5  ## runs in the moving average, and in the "last vs before" comparison
const GOOD_COL := Color("#7cff9a")  ## status colours: same as the F3 overlay
const BAD_COL := Color("#ff6b6b")
const LEFT_X := 28.0
const LEFT_W := 384.0
const RIGHT_X := 444.0
const FOOT_H := 30.0

## The measures. f = value drawn for a run (NAN = none), f2 = optional second line, err = optional bar
## length (timing spread), tile / tile_fmt = what the tile shows when that isn't f (timing: the spread),
## pct = a percentage (axis tops out at 100), signed = centred on zero, lo = a value the axis must
## include, better = +1 higher is better / -1 lower is better (of the tile's number), eps = a change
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
var miss_kind := 0  ## what the miss map counts (Spots.KINDS)
var spots: Spots
var _over: Control  ## drawn last: the chart's tooltip, above the miss map
var _fade := Fader.new()
var _runs: Array = []  ## what the right side shows, oldest first
var _count_all := 0  ## runs in the scope before the "last N" cut
var _sel := -1  ## the selected run: an index into _runs
var _sel_t := -1.0  ## and its time (a run is found again by it)
var _transient := {}  ## a run that isn't saved (autoplay, or too short): shown here, never in the history
var _info := {}  ## the finished-run info when the page was opened by a run
var _hover := -1  ## the run whose dot is under the mouse
var _hits: Array = []  ## [Rect2, action, arg] from the last draw: what a click does
var _plot := Rect2()  ## the chart's plot area from the last draw
var _d := {}  ## the left side's numbers as shown: they ease toward the selected run's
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
			if h[0].has_point(event.position):
				_do(h[1], h[2])
				accept_event()
				return
		if _hover >= 0:  # a dot in the chart selects that run
			_select(_hover)
		elif spots.visible:  # and so does a row of the miss map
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


## the left side's numbers glide to the selected run's (from zero when the page opens: they count up)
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


## the number the tile shows (and trends): the spread for timing, else what is drawn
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


## {"word", "arrow", "col"} for a tile's trend
func _verdict(m: Dictionary, tr: Dictionary) -> Dictionary:
	if tr.is_empty():
		return {"word": "a few more runs", "arrow": "", "col": Palette.mist}
	var good: float = tr.d * m.better  # + = better
	if absf(tr.d) < m.eps:
		return {"word": "steady", "arrow": "■ ", "col": Palette.mist}
	return {"word": "better" if good > 0.0 else "worse", "arrow": "▲ " if good > 0.0 else "▼ ", "col": GOOD_COL if good > 0.0 else BAD_COL}


func _tw(s: String, size: int, f := UI.REG) -> float:
	return UI.tw(s, size, f)


# ---------- controls ----------

## A row of choices, right-aligned at `right`; the chosen one is filled with the accent. Each choice is
## a click target for `action` (arg = its index). Returns the row's left edge.
func _seg(right: float, y: float, items: Array, sel: int, action: String) -> float:
	var widths: Array = items.map(func(s): return _tw(s, 13) + 24.0)
	var total := 0.0
	for w in widths:
		total += w
	var x := right - total
	var left := x
	draw_rect(Rect2(left, y, total, 26), Palette.plate)
	var mouse := get_local_mouse_position()
	for i in items.size():
		var r := Rect2(x, y, widths[i], 26)
		if i == sel:
			draw_rect(r.grow(-2), Palette.accent)
		elif r.has_point(mouse):
			draw_rect(r.grow(-2), Palette.plate_on)
		UI.text(self, items[i], Vector2(x + 12, y + 18), 13, Palette.bg if i == sel else Palette.paper)
		_hits.append([r, action, i])
		x += widths[i]
	draw_rect(Rect2(left, y, total, 26), Palette.rim, false, 1.0)
	return left


## which key layout's runs are in view; click (or Y) for the next one with runs
func _layout_button(x: float, y: float) -> void:
	var label := "KEYS  %s" % layout.to_upper()
	var w := UI.tw(label, 10, UI.CAPS) + 24.0
	var r := Rect2(x, y, w, 22)
	var hot := r.has_point(get_local_mouse_position())
	UI.plate(self, r, Color(1, 1, 1, 0.1 if hot else 0.04), Color(1, 1, 1, 0.26 if hot else 0.14), 5.0)
	UI.text(self, label, Vector2(x + 12, y + 15), 10, Palette.paper, UI.CAPS)
	_hits.append([r, "layout", 0])


## a small on/off box with a label, right-aligned at `right`; returns its left edge
func _toggle(right: float, y: float, label: String, on: bool, action: String) -> float:
	var w := _tw(label, 13) + 26.0
	var x := right - w
	var r := Rect2(x - 4, y - 4, w + 8, 22)
	if r.has_point(get_local_mouse_position()):
		draw_rect(r, Palette.plate)
	var box := Rect2(x, y, 14, 14)
	draw_rect(box, Palette.accent if on else Palette.bg)
	draw_rect(box, Palette.accent if on else Palette.mist, false, 1.5)
	if on:
		draw_line(Vector2(x + 3, y + 7.5), Vector2(x + 6, y + 10.5), Palette.bg, 2.0)
		draw_line(Vector2(x + 6, y + 10.5), Vector2(x + 11.5, y + 3.5), Palette.bg, 2.0)
	UI.text(self, label, Vector2(x + 22, y + 12), 13, Palette.paper if on else Palette.mist)
	_hits.append([r, action, 0])
	return x - 8.0


# ---------- drawing ----------

func _draw() -> void:
	var W := size.x
	var H := size.y
	_hits.clear()
	_over.size = size
	_draw_backdrop(W, H)
	if _runs.is_empty():
		spots.visible = false
		_plot = Rect2()
		_hover = -1
		_draw_right_header(W)
		var msg := "No runs yet. Play a song and its results are saved here."
		if not History.all().is_empty():
			msg = "No runs match these filters."
		UI.text(self, msg, Vector2(W / 2.0, H / 2.0), 22, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		_draw_foot(W, H)
		return
	_draw_run()
	_draw_right(W, H)
	_draw_foot(W, H)


func _draw_backdrop(W: float, H: float) -> void:
	draw_rect(Rect2(0, 0, W, H), Palette.bg)
	var r := _cur()
	var cv = browser.cover_for(str(r.dir)) if browser and not r.is_empty() else null
	var tint: Color = cv[2] if cv else Browser.level_color(float(r.get("level", 7))).darkened(0.15) if not r.is_empty() else Palette.accent.darkened(0.3)
	if cv:
		draw_texture_rect(cv[1], Rect2(0, 0, W, H), false, Color(1, 1, 1, 0.5))
	draw_rect(Rect2(0, 0, W, H), Color(Palette.bg, 0.5))
	UI.fade_h(self, Rect2(0, 0, W * 0.42, H), Color(Palette.bg, 0.8), Color(Palette.bg, 0.0))
	UI.fade_v(self, Rect2(0, H - 200, W, 200), Color(Palette.bg, 0.0), Color(Palette.bg, 0.8))
	UI.glow(self, Vector2(LEFT_X + 120, 150), 420.0, Color(tint, 0.2))


func _draw_foot(W: float, H: float) -> void:
	var x := LEFT_X
	var copied := Time.get_ticks_msec() - _copied_at < 2000
	for hint in [["← →", "Run"], ["1-5", "Measure"], ["Tab", "Scope"], ["W", "Runs shown"], ["` / Space", "Play again"], ["C", "Copied" if copied else "Copy log row"], ["D", "Diagnose"], ["Esc", "Back"]]:
		x = UI.keycap(self, hint[0], hint[1], x, H - 14.0, Color(Palette.paper, 0.85), Color(Palette.mist, 0.8))
	if _info.get("report", "") != "":
		UI.text(self, "debug report: reports/%s" % str(_info.report).get_file(), Vector2(W - 28, H - 14), 9, Color(Palette.mist, 0.55), UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)


# ---- the left side: this run

func _cover_art(info: Array, rect: Rect2, a: float) -> void:
	var cv = browser.cover_for(str(info[0])) if browser else null
	if cv:
		draw_texture_rect_region(cv[0], rect, UI.cover_square(cv[0]), Color(1, 1, 1, a))
	else:
		UI.fade_v(self, rect, Color(info[2], 0.6 * a), Color(Palette.bg, a))
		UI.text(self, info[1], rect.get_center() + Vector2(0, rect.size.y * 0.18), int(rect.size.y * 0.55), Color(Palette.paper, 0.8 * a), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)


func _is_transient(r: Dictionary) -> bool:
	return not _transient.is_empty() and float(r.t) == float(_transient.t)


func _draw_run() -> void:
	var r := _cur()
	if _d.is_empty():  # the first frame, before _process has run
		_ease_run(0.0)
	var x0 := LEFT_X
	var w := LEFT_W
	var paper := Palette.paper
	var mist := Palette.mist
	var lc := Browser.level_color(float(r.get("level", 7)))
	var when := UI.stamp(r.t, true).to_upper() + ("   ·   NOT SAVED" if _is_transient(r) else "")
	_fade.text(self, "when", when, Vector2(x0, 44), 10, mist, UI.CAPS)
	UI.text(self, "RUN %d OF %d" % [_sel + 1, _runs.size()], Vector2(x0 + w, 44), 10, mist, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	# cover, title, tags
	var cov := Rect2(x0, 58.0, 86.0, 86.0)
	var info := [str(r.dir), str(r.title).left(1).to_upper(), lc]
	var cst := _fade.touch("cover", info)
	var ck := Fader.ease_out(cst.t)
	UI.shadow(self, cov, 10.0, 0.6)
	if ck < 1.0:
		_cover_art(cst.prev, cov, 1.0)
	_cover_art(info, cov, ck)
	draw_rect(cov, Color(1, 1, 1, 0.22), false, 1.0)
	UI.brackets(self, cov, Color(lc.lightened(0.2), 0.9), 8.0, 5.0, 1.5)
	var tx := x0 + 106.0
	var tw := w - 106.0
	_fade.text(self, "title", UI.fit(str(r.title), tw, 22, UI.BOLD), Vector2(tx, 84), 22, paper, UI.BOLD)
	_fade.text(self, "sub", UI.fit(str(entry.get("sub", "")) if str(entry.get("dir", "")) == str(r.dir) else "", tw, 13), Vector2(tx, 106), 13, Color(mist, 0.95))
	var cx := tx
	cx = UI.chip(self, "%s  ★%s" % [str(r.course).to_upper(), r.level], cx, 118.0, lc)
	if not is_equal_approx(float(r.get("speed", 1.0)), 1.0):
		cx = UI.chip(self, "%s×" % ("%.2f" % float(r.speed)).trim_suffix("0"), cx, 118.0, Palette.accent)
	if int(r.get("from", 1)) > 1 or int(r.get("to", 0)) > 0:
		cx = UI.chip(self, "M%d–%s" % [int(r.from), str(int(r.to)) if int(r.get("to", 0)) > 0 else "END"], cx, 118.0, Palette.accent)
	if History.layout_of(r) != History.DEFAULT_LAYOUT:
		cx = UI.chip(self, History.layout_of(r).to_upper(), cx, 118.0, Palette.accent)
	if r.get("autoplay", false):
		cx = UI.chip(self, "AUTOPLAY", cx, 118.0, mist)
	# verdict and score
	var lamp := History.lamp_of(r)
	var forfeit: bool = r.get("forfeit", false)
	var lamp_col: Color = Color(mist, 0.9) if forfeit else Browser.LAMP_COL[lamp]
	_fade.text(self, "lamp", "LEFT EARLY" if forfeit else History.LAMP_NAMES[lamp], Vector2(x0, 196), 34, lamp_col, UI.NUM)
	UI.text(self, "SCORE", Vector2(x0, 224), 10, mist, UI.CAPS)
	UI.text(self, UI.grouped(roundi(_d.score)), Vector2(x0, 272), 54, paper, UI.NUM)
	if _cmp_t != float(r.t):
		_cmp_t = float(r.t)
		_cmp_best = History.best_before(r)
	var score := int(r.score)
	var cmp := ""
	var cmp_col := mist
	if r.get("autoplay", false):
		cmp = "AUTOPLAY  ·  NOT SAVED"
	elif forfeit:
		cmp = "THE RUN WAS NOT FINISHED"
	elif _cmp_best < 0:
		cmp = "FIRST RUN OF THIS KIND"
	elif score > _cmp_best:
		cmp = "NEW BEST   +%s   (WAS %s)" % [UI.grouped(score - _cmp_best), UI.grouped(_cmp_best)]
		cmp_col = Palette.accent
	else:
		cmp = "BEST %s   (%s)" % [UI.grouped(_cmp_best), UI.grouped(score - _cmp_best)]
	_fade.text(self, "cmp", cmp, Vector2(x0, 294), 10, cmp_col, UI.CAPS)
	# the accuracy ring and the counts
	var rc := Vector2(x0 + 52.0, 366.0)
	UI.ring(self, rc, 41.0, 10.0, [[_d.fg, Player.JUDGE_COL.good], [_d.fo, Player.JUDGE_COL.ok], [_d.fb, Player.JUDGE_COL.bad]], 1.0, 2.5)
	UI.text(self, "%.1f%%" % (_d.fg * 100.0), rc + Vector2(0, 7), 17, paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	UI.text(self, "GOOD", rc + Vector2(0, 22), 8, mist, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	var counts := [["GOOD", _d.good, Player.JUDGE_COL.good], ["OK", _d.ok, Player.JUDGE_COL.ok], ["BAD", _d.bad, Player.JUDGE_COL.bad]]
	for i in 3:
		var yb := 342.0 + i * 28.0
		draw_rect(Rect2(x0 + 128.0, yb - 18.0, 3, 22), counts[i][2])
		UI.text(self, counts[i][0], Vector2(x0 + 142.0, yb - 3.0), 10, mist, UI.CAPS)
		UI.text(self, str(roundi(counts[i][1])), Vector2(x0 + w, yb + 3.0), 22, paper, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	_draw_timing(r, x0, 424.0, w)
	_draw_alternation(r, x0, 540.0, w)
	_draw_miss_map(r, x0, 622.0, w)


## where the hits landed, early to late (a histogram when the run has one), the GOOD window shaded
func _draw_timing(r: Dictionary, x: float, y: float, w: float) -> void:
	var mist := Palette.mist
	UI.text(self, "TIMING", Vector2(x, y), 10, mist, UI.CAPS)
	var has_hits := int(r.get("hits", 0)) >= History.MIN_JUDGED
	if has_hits:
		var late := "LATE" if _d.mean >= 0.0 else "EARLY"
		UI.text(self, "%.1f MS %s  ·  ±%.1f" % [absf(_d.mean), late, _d.sd], Vector2(x + w, y), 10, Palette.paper, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	var base := y + 80.0
	var top := y + 14.0
	var cx := x + w / 2.0
	var half := History.HIST_RANGE
	var good_w: float = Player.WIN.good / half * w / 2.0
	draw_rect(Rect2(cx - good_w, top, good_w * 2.0, base - top), Color(Player.JUDGE_COL.good, 0.1))
	var peak := 1.0
	for v in _hist_d:
		peak = maxf(peak, v)
	var bw := w / History.HIST_BINS
	var has_hist: bool = r.get("hist") is Array
	if has_hist:
		for i in History.HIST_BINS:
			if _hist_d[i] < 0.05:
				continue
			var h := _hist_d[i] / peak * (base - top - 4.0)
			var mid := (i + 0.5) / History.HIST_BINS * 2.0 * half - half
			var col: Color = Player.JUDGE_COL.good if absf(mid) <= Player.WIN.good else Player.JUDGE_COL.ok
			draw_rect(Rect2(x + i * bw + 1.0, base - h, bw - 2.0, h), Color(col, 0.9))
	elif has_hits:  # an older run: no per-hit record, only the average and the spread
		var sdw: float = clampf(_d.sd / 1000.0 / half, 0.0, 1.0) * w / 2.0
		var mx := cx + clampf(_d.mean / 1000.0 / half, -1.0, 1.0) * w / 2.0
		draw_rect(Rect2(mx - sdw, base - 30.0, sdw * 2.0, 30.0), Color(Palette.accent, 0.35))
		UI.text(self, "THIS RUN WAS SAVED WITHOUT PER-HIT TIMES", Vector2(cx, top + 12.0), 9, Color(mist, 0.8), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	draw_line(Vector2(x, base), Vector2(x + w, base), Color(1, 1, 1, 0.25), 1.0)
	draw_line(Vector2(cx, top), Vector2(cx, base + 3.0), Color(Palette.paper, 0.5), 1.0)
	if has_hits:
		var mx2 := cx + clampf(_d.mean / 1000.0 / half, -1.0, 1.0) * w / 2.0
		draw_colored_polygon(PackedVector2Array([Vector2(mx2 - 5.0, top - 5.0), Vector2(mx2 + 5.0, top - 5.0), Vector2(mx2, top + 2.0)]), Palette.paper)
	UI.text(self, "◂ FAST", Vector2(x, base + 16.0), 9, Color(mist, 0.8), UI.CAPS)
	UI.text(self, "SLOW ▸", Vector2(x + w, base + 16.0), 9, Color(mist, 0.8), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_alternation(r: Dictionary, x: float, y: float, w: float) -> void:
	var mist := Palette.mist
	var paper := Palette.paper
	UI.text(self, "ALTERNATION", Vector2(x, y), 10, mist, UI.CAPS)
	var checked := int(r.get("checked", 0))
	UI.text(self, "%.1f%%" % _d.clean if checked > 0 else "–", Vector2(x, y + 34.0), 28, paper, UI.NUM)
	var alt_line := "%d SLIPS IN %d NOTES" % [roundi(_d.slips), roundi(_d.checked)]
	if not History.is_alternating(History.layout_of(r)):
		alt_line = "NOT SCORED ON %s" % History.layout_of(r).to_upper()
	UI.text(self, alt_line, Vector2(x, y + 52.0), 9, mist, UI.CAPS)
	var bar := Rect2(x, y + 60.0, 190.0, 5.0)
	draw_rect(bar, Color(1, 1, 1, 0.1))
	if checked > 0:
		draw_rect(bar, Color(Palette.accent, 0.9))
		var sw: float = bar.size.x * _d.slips / maxf(1.0, _d.checked)
		draw_rect(Rect2(bar.end.x - sw, bar.position.y, sw, bar.size.y), Hud.SLIP_COL)
	var stats := [["MAX COMBO", str(roundi(_d.combo))], ["DRUMROLL", str(roundi(_d.drum))], ["GAUGE", "%.0f%%" % _d.gauge]]
	if str(r.get("route", "")) != "":
		stats.append(["BRANCHES", str(r.route)])
	for i in stats.size():
		var cx := x + 222.0 + (i % 2) * 88.0
		var cy := y + 12.0 + (i / 2) * 36.0
		UI.text(self, stats[i][1], Vector2(cx, cy + 18.0), 18, paper, UI.NUM)
		UI.text(self, stats[i][0], Vector2(cx, cy + 32.0), 8, mist, UI.CAPS)


## the run from start to end, a cell a measure: brighter = more went wrong; its worst measures as tags
func _draw_miss_map(r: Dictionary, x: float, y: float, w: float) -> void:
	var mist := Palette.mist
	UI.text(self, "WHERE IT WENT WRONG", Vector2(x, y), 10, mist, UI.CAPS)
	var n := _miss_d.size()
	var bar := Rect2(x, y + 10.0, w, 16.0)
	draw_rect(bar, Color(0, 0, 0, 0.3))
	if n == 0:
		UI.text(self, "NO MEASURE DATA FOR THIS RUN", Vector2(x + w / 2.0, y + 22.0), 9, Color(mist, 0.8), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var top := 0.0001
	for v in _miss_d:
		top = maxf(top, v)
	var cw := w / n
	for k in n:
		if _miss_d[k] < 0.0:
			continue
		var t := pow(clampf(_miss_d[k] / top, 0.0, 1.0), 0.75)
		draw_rect(Rect2(x + k * cw, bar.position.y, maxf(1.0, cw - (1.0 if cw >= 4.0 else 0.0)), bar.size.y), Palette.plate_on.lerp(Palette.accent, t))
	draw_rect(bar, Color(1, 1, 1, 0.12), false, 1.0)
	var m0: int = int(r.get("from", 1))
	var m1: int = m0 + n - 1
	var worst := History.worst_measures(r, 3)
	var wx := x
	if worst.is_empty():
		UI.text(self, "NOTHING WENT WRONG", Vector2(x, y + 48.0), 9, Palette.accent, UI.CAPS)
	for wst in worst:
		var parts := []
		if wst.bad:
			parts.append("%d BAD" % wst.bad)
		if wst.ok:
			parts.append("%d OK" % wst.ok)
		if wst.slip:
			parts.append("%d SLIP" % wst.slip)
		var label := "M%d  %s" % [wst.m, " · ".join(parts)]
		if wx + UI.tw(label, 11, UI.CAPS) + 22.0 > x + w:
			break
		wx = UI.chip(self, label, wx, y + 34.0, Palette.mist if wst.bad == 0 else Hud.BAD_COL)
	UI.text(self, "M%d" % m0, Vector2(x, y + 66.0), 8, Color(mist, 0.7), UI.CAPS)
	UI.text(self, "M%d" % m1, Vector2(x + w, y + 66.0), 8, Color(mist, 0.7), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


# ---- the right side: progress

func _draw_right_header(W: float) -> void:
	var right := W - 28.0
	var x := right
	x = _seg(x, 24.0, ["Last 30", "Last 100", "All"], window_i, "window") - 12.0
	x = _seg(x, 24.0, ["This chart", "All songs"], 0 if scope_chart and not entry.is_empty() else 1, "scope")
	UI.text(self, "PROGRESS", Vector2(RIGHT_X, 44), 11, Palette.accent, UI.CAPS)
	var what := "ALL SONGS"
	if scope_chart and not entry.is_empty():
		what = ("%s  ·  %s" % [entry.get("title", "?"), course_name]).to_upper()
	var info := "%d run%s" % [_count_all, "" if _count_all == 1 else "s"]
	if _runs.size() < _count_all:
		info += " (last %d shown)" % _runs.size()
	if _runs.size():
		var best := 0
		for r in _runs:
			if not r.get("forfeit", false):
				best = maxi(best, int(r.score))
		info += "  ·  %s to %s  ·  best %s" % [UI.stamp(_runs[0].t), UI.stamp(_runs[-1].t), UI.grouped(best)]
	UI.text(self, UI.fit("%s   ·   %s" % [what, info], x - RIGHT_X - 100.0 - 16.0, 12), Vector2(RIGHT_X + 84.0, 44), 12, Palette.mist)
	var tx := right
	tx = _toggle(tx, 64.0, "left-early runs", show_forfeit, "forfeit") - 12.0
	_toggle(tx, 64.0, "practice runs", show_partial, "partial")
	_layout_button(RIGHT_X, 60.0)


func _draw_right(W: float, H: float) -> void:
	_draw_right_header(W)
	var rw := W - 28.0 - RIGHT_X
	_draw_tiles(RIGHT_X, 90.0, rw)
	var chart := Rect2(RIGHT_X, 180.0, rw, 236.0)
	_draw_chart(METRICS[metric], chart)
	# the miss map: its title row, then the map
	var ly := 428.0
	UI.text(self, "Where you miss", Vector2(RIGHT_X, ly + 18.0), 16, Palette.paper)
	var left := _seg(W - 28.0, ly, ["Missed", "Not GOOD", "Slips"], miss_kind, "miss")
	UI.text(self, UI.fit("start to end of the song  ·  brighter = worse  ·  %d run%s with measure data" % [spots.runs.size(), "" if spots.runs.size() == 1 else "s"], left - RIGHT_X - 160.0 - 16.0, 12),
		Vector2(RIGHT_X + 130.0, ly + 18.0), 12, Palette.mist)
	spots.visible = true
	spots.position = Vector2(RIGHT_X - 24.0, ly + 36.0)
	spots.size = Vector2(rw + 48.0, H - FOOT_H - (ly + 36.0) - 4.0)
	spots.highlight_t = _sel_t
	_hover = _hover_index()


## five tiles, a measure each: its latest value, better or worse than before, a sparkline. A tile is a tab.
func _draw_tiles(x0: float, y: float, w: float) -> void:
	var gap := 8.0
	var tw := (w - gap * (METRICS.size() - 1)) / METRICS.size()
	for i in METRICS.size():
		var m: Dictionary = METRICS[i]
		var r := Rect2(x0 + i * (tw + gap), y, tw, 78.0)
		var on := i == metric
		var hot := r.has_point(get_local_mouse_position())
		UI.plate(self, r, Color(1, 1, 1, 0.1 if on else 0.07 if hot else 0.04), Color(1, 1, 1, 0.2 if on else 0.1), 8.0)
		if on:
			draw_rect(Rect2(r.position.x, r.end.y - 3, r.size.x, 3), Palette.accent)
		_hits.append([r, "metric", i])
		var vals := _tile_values(m)
		var last := NAN
		for k in range(vals.size() - 1, -1, -1):
			if not is_nan(vals[k]):
				last = vals[k]
				break
		UI.text(self, m.title, Vector2(r.position.x + 12, r.position.y + 20), 12, Palette.paper if on else Palette.mist)
		var fmt: Callable = m.get("tile_fmt", m.fmt)
		UI.text(self, fmt.call(last) if not is_nan(last) else "–", Vector2(r.position.x + 12, r.position.y + 48), 22, Palette.accent if on else Palette.paper, UI.NUM)
		var v := _verdict(m, _trend(vals))
		UI.text(self, v.arrow + v.word, Vector2(r.position.x + 12, r.position.y + 68), 11, v.col)
		_sparkline(Rect2(r.end.x - 58, r.position.y + 10, 46, 22), _rolling(vals), Palette.accent if on else Palette.mist)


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
		draw_polyline(pts, col, 1.5, true)
		draw_circle(pts[-1], 2.5, col)


## x of run i inside a plot
func _x_of(i: int, plot: Rect2) -> float:
	var n := _runs.size()
	return plot.position.x + plot.size.x * (0.5 if n <= 1 else float(i) / (n - 1))


func _hover_index() -> int:
	if _plot.size == Vector2.ZERO:
		return -1
	var m := get_local_mouse_position()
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


func _draw_chart(m: Dictionary, rect: Rect2) -> void:
	UI.plate(self, rect, Color(Palette.bg.darkened(0.3), 0.55), Color(1, 1, 1, 0.1), 10.0)
	UI.text(self, m.title, Vector2(rect.position.x + 16, rect.position.y + 28), 19, Palette.paper)
	var legend_w := 0.0
	if m.has("names"):  # two lines: say which is which (the second, plain line is right-most)
		var ly := rect.position.y + 28.0
		var x1 := rect.end.x - 16.0
		UI.text(self, m.names[1], Vector2(x1, ly), 12, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
		var sw := x1 - _tw(m.names[1], 12) - 8.0
		draw_line(Vector2(sw - 16, ly - 4), Vector2(sw, ly - 4), Palette.mist, 2.0)
		var x0 := sw - 32.0
		UI.text(self, m.names[0], Vector2(x0, ly), 12, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
		var dx := x0 - _tw(m.names[0], 12) - 12.0
		draw_circle(Vector2(dx, ly - 4), 4.0, Palette.accent)
		legend_w = rect.end.x - dx + 20.0
	if m.sub != "":
		UI.text(self, UI.fit(m.sub, rect.size.x - 32.0 - _tw(m.title, 19) - 14.0 - legend_w, 12), Vector2(rect.position.x + 16 + _tw(m.title, 19) + 14, rect.position.y + 28), 12, Palette.mist)
	var vals := _values(m, "f")
	var vals2 := _values(m, "f2")
	var errs := _values(m, "err")
	var plot := Rect2(rect.position.x + 64, rect.position.y + 46, rect.size.x - 64 - 20, rect.size.y - 46 - 28)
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
		UI.text(self, "no data for this measure yet", plot.get_center(), 16, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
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
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(Palette.rim, 0.9 if zero else 0.45), 1.5 if zero else 1.0)
		UI.text(self, _tick(m, t), Vector2(plot.position.x - 10, y + 4), 11, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
		t += step
	if m.get("signed", false):
		UI.text(self, "late", Vector2(plot.end.x - 4, plot.position.y + 14), 11, Color(Palette.mist, 0.8), UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
		UI.text(self, "early", Vector2(plot.end.x - 4, plot.end.y - 6), 11, Color(Palette.mist, 0.8), UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
	if _runs.size() > 1:  # x labels: first, middle and last run date
		UI.text(self, UI.stamp(_runs[0].t), Vector2(plot.position.x, rect.end.y - 9), 11, Palette.mist)
		UI.text(self, UI.stamp(_runs[-1].t), Vector2(plot.end.x, rect.end.y - 9), 11, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
		if _runs.size() > 6:
			UI.text(self, UI.stamp(_runs[_runs.size() / 2].t), Vector2(plot.get_center().x, rect.end.y - 9), 11, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		UI.text(self, UI.stamp(_runs[0].t), Vector2(plot.get_center().x, rect.end.y - 9), 11, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
	var yof := func(v: float) -> float: return plot.end.y - (clampf(v, lo, hi) - lo) / (hi - lo) * plot.size.y
	if not vals2.is_empty():  # the second series first, so the main one sits on top
		_line(_rolling(vals2), plot, yof, Palette.mist, 1.5)
	var dot := 3.5 if _runs.size() <= 60 else 2.5
	for i in vals.size():
		if is_nan(vals[i]):
			continue
		var px := _x_of(i, plot)
		if errs.size() and not is_nan(errs[i]):  # the spread of this run's hits
			draw_line(Vector2(px, yof.call(vals[i] - errs[i])), Vector2(px, yof.call(vals[i] + errs[i])), Color(Palette.accent, 0.28), 2.0)
		draw_circle(Vector2(px, yof.call(vals[i])), dot, Color(Palette.accent, 0.55), true, -1, true)
	_line(_rolling(vals), plot, yof, Palette.accent, 2.5)
	# the selected run: a line and a ring; the run under the mouse: a fainter line and a dot
	for pair in [[_hover, false], [_sel, true]]:
		var idx: int = pair[0]
		if idx < 0 or idx >= vals.size():
			continue
		var hx := _x_of(idx, plot)
		draw_line(Vector2(hx, plot.position.y), Vector2(hx, plot.end.y), Color(Palette.paper, 0.45 if pair[1] else 0.22), 1.5 if pair[1] else 1.0)
		if not is_nan(vals[idx]):
			var hp := Vector2(hx, yof.call(vals[idx]))
			draw_circle(hp, 8.0 if pair[1] else 7.0, Palette.plate, true, -1, true)
			draw_circle(hp, 6.0 if pair[1] else 5.0, Palette.paper if pair[1] else Palette.accent, true, -1, true)
			if pair[1]:
				draw_circle(hp, 3.5, Palette.accent, true, -1, true)


func _line(v: PackedFloat32Array, plot: Rect2, yof: Callable, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in v.size():
		if not is_nan(v[i]):
			pts.append(Vector2(_x_of(i, plot), yof.call(v[i])))
	if pts.size() >= 2:
		draw_polyline(pts, col, width, true)


# ---------- the chart's tooltip ----------

func _draw_overlay() -> void:
	if _hover < 0 or _hover >= _runs.size() or not visible:
		return
	var r: Dictionary = _runs[_hover]
	var W := size.x
	var H := size.y
	var lines: Array = []
	lines.append([UI.stamp(r.t, true), Palette.mist, 13])
	lines.append([UI.fit(str(r.title), 330.0, 17), Palette.paper, 17])
	var how := "%s ★%s" % [r.course, r.level]
	if r.get("partial", false):
		how += "  ·  m%d–%s at %s×" % [int(r.get("from", 1)), str(int(r.to)) if int(r.get("to", 0)) > 0 else "end", str(r.get("speed", 1.0))]
	how += "  ·  " + ("left early" if r.get("forfeit", false) else "cleared" if r.get("cleared", false) else "not cleared")
	lines.append([how, Palette.mist, 13])
	lines.append(["score %s   gauge %.0f%%" % [UI.grouped(int(r.score)), float(r.gauge)], Palette.paper, 15])
	lines.append(["%d GOOD · %d OK · %d BAD   (%.1f%% GOOD)" % [int(r.good), int(r.ok), int(r.bad), History.accuracy(r)], Palette.paper, 15])
	var checked := int(r.get("checked", 0))
	if checked > 0:
		lines.append(["alternation: %d slips in %d notes (%.1f%% clean)" % [int(r.slips), checked, History.alternation(r)], Palette.paper, 15])
	if int(r.get("hits", 0)) >= History.MIN_JUDGED:
		lines.append(["timing: %.1f ms %s, spread ±%.1f ms" % [absf(float(r.mean_ms)), "late" if float(r.mean_ms) >= 0 else "early", float(r.sd_ms)], Palette.paper, 15])
	lines.append(["longest combo %d     click to look at this run" % int(r.get("max_combo", 0)), Palette.paper, 15])
	var w := 0.0
	var h := 14.0
	for l in lines:
		w = maxf(w, _tw(l[0], l[2]))
		h += l[2] + 7.0
	w += 28.0
	var m := get_local_mouse_position()
	var pos := Vector2(m.x + 18.0, m.y + 14.0)
	if pos.x + w > W - 8.0:
		pos.x = m.x - 18.0 - w
	pos.y = clampf(pos.y, 8.0, H - h - 8.0)
	_over.draw_rect(Rect2(pos + Vector2(3, 4), Vector2(w, h)), Color(0, 0, 0, 0.35))
	_over.draw_rect(Rect2(pos, Vector2(w, h)), Palette.plate_on)
	_over.draw_rect(Rect2(pos, Vector2(w, h)), Palette.rim, false, 1.0)
	var y := pos.y + 12.0
	for l in lines:
		y += l[2]
		UI.text(_over, l[0], Vector2(pos.x + 14.0, y), l[2], l[1])
		y += 7.0
