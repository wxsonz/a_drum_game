class_name DiagnosePage
extends Control
## The diagnose page: what's really going wrong when you practise. The numbers come from Diagnosis,
## worked out on a worker from runs saved note by note (NoteLog).
##   left   what the misses are (first misses against knock-ons, and their causes), then the findings:
##          ranked, plain language, each with its evidence and what to do. Only what beats chance.
##   right  four views, which a finding jumps to:
##          Patterns  ranked by misses beyond what the speed explains, and which note of each
##          Misses    every first miss in a run: the notes around it, the keys pressed, and why
##          Speed     how often notes go wrong, and how spread your timing is, at each speed
##          Hands     each finger; colour changes; where in a burst; slips
## Keys: ← → finding · ↑↓ row · 1-4 view · PgUp PgDn run (Misses) · Tab scope · W runs · G what counts
## · Space practise this spot · Esc back. Everything is clickable.

signal done

signal play(dir: String, course: String, opts: Dictionary)

const LEFT_X := 28.0
const LEFT_W := 392.0
const RIGHT_X := 444.0
const TABS := ["Patterns", "Misses", "Speed", "Hands"]
const SCOPES := ["This run", "This chart", "All songs"]
const WINDOWS := [30, 100, 0]
const CAUSE_COL := {"none": Color("#8d8fa8"), "colour_hand": Color("#ff6b6b"), "colour_finger": Color("#ffb454"), "colour": Color("#ffb454"), "early": Color("#7fb2ff"), "late": Color("#b78cff")}
const EVID := {"strong": ["CLEAR", Color("#ff6b6b")], "maybe": ["LIKELY", Color("#ffb454")], "thin": ["TOO FEW", Color("#8d8fa8")], "fine": ["OK", Color("#7cff9a")]}

var browser: Browser
var entry := {}
var course_name := ""
var run_t := -1.0  ## the run "This run" means
var layout := History.DEFAULT_LAYOUT  ## the key layout in view: each is diagnosed on its own
var scope := 2
var window_i := 0
var kind_i := 0  ## 0 misses, 1 not GOOD
var tab := 0
var finding := 0
var _results: Array = [{}, {}]  ## one analysis per kind
var _heads: Array = []  ## the runs analysed
var _loading := false
var _dirty := false
var _task := -1
var _rows_cache := {}  ## run time -> rows (only touched by the worker while one runs)
var _sel := {"Patterns": 0, "Misses": 0}
var _hits: Array = []
var _hover := ""
var _ease := {}  ## key -> value shown, easing toward its target
var _dt := 0.016


func _ready() -> void:
	var vp := get_viewport()
	size = vp.get_visible_rect().size
	vp.size_changed.connect(func(): size = vp.get_visible_rect().size)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)


## song, course: the chart in view ({} = none); t: the run "This run" means (-1 = its latest)
func open(song: Dictionary, course: String, t := -1.0, key_layout := "") -> void:
	layout = key_layout if key_layout != "" else Settings.layout()
	entry = song
	course_name = course
	run_t = t
	scope = 0 if t >= 0.0 else 2
	tab = 1 if t >= 0.0 else 0  # from a run: its misses, one at a time
	finding = 0
	visible = true
	_request()


# ---------- loading (on a worker: charts may be parsed, files read) ----------

func _request() -> void:
	if _task != -1:
		_dirty = true
		return
	_loading = true
	var hist: Array = History.all().duplicate()
	var want := {"scope": scope, "dir": entry.get("dir", ""), "course": course_name, "t": run_t, "window": WINDOWS[window_i], "layout": layout}
	_task = WorkerThreadPool.add_task(func():
		NoteLog.import_reports(hist)
		var heads := _pick(NoteLog.heads(), want)
		var runs: Array = []
		for h in heads:
			var key := float(h.t)
			if not _rows_cache.has(key):
				_rows_cache[key] = NoteLog.rows(key)
			runs.append({"head": h, "rows": _rows_cache[key]})
		var res := [Diagnosis.analyze(runs, "bad"), Diagnosis.analyze(runs, "notgood")]
		_done.call_deferred(heads, res))


static func _pick(heads: Array, want: Dictionary) -> Array:
	var out: Array = []
	for h in heads:
		if str(h.get("layout", History.DEFAULT_LAYOUT)) != want.layout:
			continue
		match want.scope:
			0, 1:
				if h.dir != want.dir or h.course != want.course:
					continue
		out.append(h)
	if want.scope == 0:  # one run: the one asked for, else the latest of this chart
		for h in out:
			if float(h.t) == want.t:
				return [h]
		return out.slice(-1) if not out.is_empty() else []
	return out.slice(maxi(0, out.size() - want.window)) if want.window > 0 else out


func _done(heads: Array, res: Array) -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_loading = false
	_heads = heads
	_results = res
	_sel.Patterns = 0
	_sel.Misses = 0
	finding = 0
	if _dirty:
		_dirty = false
		_request()


func _r() -> Dictionary:
	return _results[kind_i]


func _kind_word() -> String:
	return "misses" if kind_i == 0 else "non-GOOD hits"


# ---------- input ----------

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed:
		return
	var code: Key = event.physical_keycode
	var r := _r()
	match code:
		KEY_ESCAPE:
			if not event.echo:
				visible = false
				done.emit()
		KEY_TAB, KEY_S:
			if not event.echo:
				_do("scope", (scope + 1) % SCOPES.size())
		KEY_W:
			if not event.echo:
				_do("window", (window_i + 1) % WINDOWS.size())
		KEY_G:
			if not event.echo:
				_do("kind", 1 - kind_i)
		KEY_Y:
			if not event.echo:
				_do("layout", 0)
		KEY_LEFT, KEY_RIGHT:
			if not r.is_empty() and not r.findings.is_empty():
				_do("finding", posmod(finding + (-1 if code == KEY_LEFT else 1), r.findings.size()))
		KEY_UP, KEY_DOWN:
			_move(-1 if code == KEY_UP else 1)
		KEY_PAGEUP, KEY_PAGEDOWN:
			if tab == 1:
				_step_run(-1 if code == KEY_PAGEUP else 1)
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			if not event.echo:
				_practise()
		_:
			if code >= KEY_1 and code < KEY_1 + TABS.size() and not event.echo:
				_do("tab", code - KEY_1)
			else:
				return
	get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h = _hit_at(event.position)
		_hover = "%s:%s" % [h[1], h[2]] if h else ""
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h else Control.CURSOR_ARROW
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var h = _hit_at(event.position)
			if h:
				_do(h[1], h[2])
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_move(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		accept_event()


func _hit_at(pos: Vector2) -> Variant:
	for h in _hits:
		if h[0].has_point(pos):
			return h
	return null


func _do(what: String, arg: int) -> void:
	match what:
		"scope":
			scope = arg
			_request()
		"window":
			window_i = arg
			_request()
		"layout":  # to the next layout with saved runs
			var used := History.layouts_used(layout)
			layout = used[(used.find(layout) + 1) % used.size()]
			_request()
		"kind":
			kind_i = arg
			finding = 0
			_sel.Patterns = 0
		"tab":
			tab = arg
		"finding":
			finding = arg
			_open_finding()
		"pattern":
			_sel.Patterns = arg
		"miss":
			_sel.Misses = arg
		"practise":
			_practise()


## a finding shows its evidence: the view it belongs to, its pattern selected
func _open_finding() -> void:
	var r := _r()
	if r.is_empty() or finding >= r.findings.size():
		return
	var f: Dictionary = r.findings[finding]
	tab = f.tab
	if f.has("pattern"):
		for i in r.patterns.size():
			if r.patterns[i].key == f.pattern:
				_sel.Patterns = i


func _move(d: int) -> void:
	var r := _r()
	if r.is_empty():
		return
	if tab == 0:
		_sel.Patterns = clampi(_sel.Patterns + d, 0, maxi(0, r.patterns.size() - 1))
	elif tab == 1:
		_sel.Misses = clampi(_sel.Misses + d, 0, maxi(0, r.clusters.size() - 1))


## to the first miss of the next or previous run that has one
func _step_run(d: int) -> void:
	var r := _r()
	if r.is_empty() or r.clusters.is_empty():
		return
	var cur: int = r.clusters[_sel.Misses].run
	var i: int = _sel.Misses
	while i >= 0 and i < r.clusters.size() and r.clusters[i].run == cur:
		i += d
	if i < 0 or i >= r.clusters.size():
		return
	if d < 0:  # the first of that run
		var other: int = r.clusters[i].run
		while i > 0 and r.clusters[i - 1].run == other:
			i -= 1
	_sel.Misses = i


## what Space would practise: [run head, measure] or []
func _target() -> Array:
	var r := _r()
	if r.is_empty():
		return []
	if tab == 0 and _sel.Patterns < r.patterns.size():
		var w := Diagnosis.worst_place(r.patterns[_sel.Patterns])
		if not w.is_empty():
			return [_heads[w.run], w.m]
	if tab == 1 and _sel.Misses < r.clusters.size():
		var c: Dictionary = r.clusters[_sel.Misses]
		return [_heads[c.run], c.m]
	return []


func _practise() -> void:
	var t := _target()
	if t.is_empty():
		return
	visible = false
	play.emit(str(t[0].dir), str(t[0].course), {"from": int(t[1]), "to": int(t[1]) + 1, "speed": 1.0})


func _process(delta: float) -> void:
	if not visible:
		return
	_dt = delta
	if Settings.render_due:
		queue_redraw()


## a number that glides to its new value when the view changes
func _e(key: String, target: float) -> float:
	var v: float = lerpf(_ease.get(key, target), target, 1.0 - exp(-_dt * 12.0))
	_ease[key] = v
	return v


# ---------- small parts ----------

func _seg(right: float, y: float, items: Array, sel: int, action: String) -> float:
	var widths: Array = items.map(func(s): return UI.tw(s, 13) + 22.0)
	var total := 0.0
	for w in widths:
		total += w
	var x := right - total
	var left := x
	draw_rect(Rect2(left, y, total, 26), Palette.plate)
	for i in items.size():
		var r := Rect2(x, y, widths[i], 26)
		if i == sel:
			draw_rect(r.grow(-2), Palette.accent)
		elif _hover == "%s:%d" % [action, i]:
			draw_rect(r.grow(-2), Palette.plate_on)
		UI.text(self, items[i], Vector2(x + 11, y + 18), 13, Palette.bg if i == sel else Palette.paper)
		_hits.append([r, action, i])
		x += widths[i]
	draw_rect(Rect2(left, y, total, 26), Palette.rim, false, 1.0)
	return left


## a shape as notes: don red, kat blue. heat (optional): per note 0..1, drawn as a bar above it
func _chips(x: float, y: float, shape: String, r: float, a := 1.0, heat: Array = [], step := 0.0) -> float:
	if step <= 0.0:
		step = r * 2.0 + 3.0
	for i in shape.length():
		var c := Vector2(x + r + i * step, y)
		if not heat.is_empty():
			var bh: float = 22.0 * heat[i]
			draw_rect(Rect2(c.x - r * 0.7, y - r - 5.0 - 22.0, r * 1.4, 22.0), Color(1, 1, 1, 0.06 * a))
			if bh > 0.0:
				draw_rect(Rect2(c.x - r * 0.7, y - r - 5.0 - bh, r * 1.4, bh), Color(Palette.accent, a))
		draw_circle(c, r, Color(Player.C_DON if shape[i] == "d" else Player.C_KA, a), true, -1, true)
	return x + shape.length() * step


func _label(s: String, x: float, y: float, col := Color(0, 0, 0, 0), align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	UI.text(self, s, Vector2(x, y), 10, Palette.mist if col.a == 0.0 else col, UI.CAPS, align)


func _pct(x: float) -> String:
	return "%.0f%%" % (x * 100.0) if x >= 0.095 else "%.1f%%" % (x * 100.0)


## label, rate bar with a tick at what the speed predicts, numbers; a row of the Hands view
func _rate_row(x: float, y: float, w: float, label: String, n: int, k: int, e: float, top: float, id: String) -> void:
	UI.text(self, label, Vector2(x, y + 12.0), 13, Palette.paper)
	var bx := x + 150.0
	var bw := w - 150.0 - 150.0
	var rate = float(k) / n if n > 0 else 0.0
	draw_rect(Rect2(bx, y + 2.0, bw, 12.0), Color(1, 1, 1, 0.06))
	draw_rect(Rect2(bx, y + 2.0, bw * clampf(_e(id, rate) / top, 0.0, 1.0), 12.0), Palette.accent)
	if n > 0:
		var ex := bx + bw * clampf(e / n / top, 0.0, 1.0)
		draw_line(Vector2(ex, y), Vector2(ex, y + 16.0), Palette.paper, 2.0)
	UI.text(self, _pct(rate) if n > 0 else "–", Vector2(bx + bw + 56.0, y + 13.0), 15, Palette.paper, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	UI.text(self, "of %s" % UI.grouped(n), Vector2(x + w, y + 12.0), 11, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)


# ---------- drawing ----------

func _draw() -> void:
	var W := size.x
	var H := size.y
	_hits.clear()
	draw_rect(Rect2(0, 0, W, H), Palette.bg)
	var cv = browser.cover_for(str(_heads[-1].dir)) if browser and not _heads.is_empty() else null
	if cv:
		draw_texture_rect(cv[1], Rect2(0, 0, W, H), false, Color(1, 1, 1, 0.3))
	draw_rect(Rect2(0, 0, W, H), Color(Palette.bg, 0.6))
	UI.fade_v(self, Rect2(0, H - 160, W, 160), Color(Palette.bg, 0.0), Color(Palette.bg, 0.8))
	_draw_header(W)
	var x := LEFT_X
	var hints := [["← →", "Finding"], ["↑↓", "Row"], ["1-4", "View"], ["Tab", "Scope"], ["W", "Runs"], ["G", "What counts"]]
	if not _target().is_empty():
		hints.append(["Space", "Practise this spot"])
	hints.append(["Esc", "Back"])
	for hint in hints:
		x = UI.keycap(self, hint[0], hint[1], x, H - 14.0, Color(Palette.paper, 0.85), Color(Palette.mist, 0.8))
	var r := _r()
	if r.is_empty():
		UI.text(self, "Reading your runs…", Vector2(W / 2.0, H / 2.0), 20, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		return
	if r.notes == 0:
		UI.text(self, "No note-by-note runs here yet.", Vector2(W / 2.0, H / 2.0 - 10.0), 22, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		UI.text(self, "Every run you finish from now on is recorded note by note. Try All songs (Tab), or play one.", Vector2(W / 2.0, H / 2.0 + 20.0), 15, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		return
	_draw_summary(r)
	_draw_findings(r, H)
	_draw_tabs(W)
	var panel := Rect2(RIGHT_X, 136.0, W - 28.0 - RIGHT_X, H - 136.0 - 36.0)
	UI.plate(self, panel, Color(Palette.bg.darkened(0.3), 0.6), Color(1, 1, 1, 0.1), 10.0)
	match tab:
		0: _draw_patterns(r, panel)
		1: _draw_misses(r, panel)
		2: _draw_speed(r, panel)
		3: _draw_hands(r, panel)


func _draw_header(W: float) -> void:
	draw_rect(Rect2(LEFT_X, 26, 18, 2), Palette.accent)
	UI.text(self, "Diagnose", Vector2(LEFT_X + 26, 40), 26, Palette.paper, UI.BOLD)
	var x := W - 28.0
	x = _seg(x, 20.0, ["Last 30", "Last 100", "All"], window_i, "window") - 10.0
	x = _seg(x, 20.0, SCOPES, scope, "scope") - 10.0
	x = _seg(x, 20.0, ["Misses", "Not GOOD"], kind_i, "kind") - 10.0
	x = _seg(x, 20.0, [layout.to_upper()], -1, "layout")
	var what := "ALL SONGS"
	if scope < 2 and not _heads.is_empty():
		what = ("%s  ·  %s" % [_heads[-1].title, _heads[-1].course]).to_upper()
	if scope == 0 and not _heads.is_empty():
		what = "%s  ·  %s" % [UI.stamp(float(_heads[-1].t), true).to_upper(), what]
	var runs := "%d RUN%s" % [_heads.size(), "" if _heads.size() == 1 else "S"]
	UI.text(self, UI.fit("%s   ·   %s" % [what, runs], x - 190.0 - 16.0, 11, UI.CAPS), Vector2(LEFT_X + 150.0, 38), 11, Palette.mist, UI.CAPS)


func _draw_summary(r: Dictionary) -> void:
	var x := LEFT_X
	var w := LEFT_W
	var y := 66.0
	if kind_i == 0:
		UI.text(self, UI.grouped(r.bad), Vector2(x, y + 28.0), 30, Palette.paper, UI.NUM)
		var tx := x + UI.tw(UI.grouped(r.bad), 30, UI.NUM) + 12.0
		UI.text(self, "misses in %s notes (%s)" % [UI.grouped(r.notes), _pct(float(r.bad) / maxi(1, r.notes))], Vector2(tx, y + 15.0), 13, Palette.paper)
		UI.text(self, "%d first misses, %d knock-ons" % [r.first, r.knock], Vector2(tx, y + 31.0), 12, Palette.mist)
		# the causes of the first misses, one bar
		var by := y + 44.0
		var cx := x
		var firsts: float = maxf(1.0, r.first)
		for c in Diagnosis.CAUSES:
			var cw: float = w * _e("cause" + c, r.causes[c] / firsts)
			if cw >= 1.0:
				draw_rect(Rect2(cx, by, maxf(1.0, cw - 2.0), 12.0), CAUSE_COL[c])
			cx += cw
		var ly := by + 28.0
		var lx := x
		for c in Diagnosis.CAUSES:
			if r.causes[c] == 0:
				continue
			var label := "%s %d" % [{"none": "No key", "colour_hand": "Colour + hand", "colour_finger": "Wrong colour", "colour": "Wrong colour", "early": "Early", "late": "Late"}[c], r.causes[c]]
			draw_rect(Rect2(lx, ly - 9.0, 8.0, 8.0), CAUSE_COL[c])
			UI.text(self, label, Vector2(lx + 12.0, ly), 11, Palette.mist)
			lx += 12.0 + UI.tw(label, 11) + 12.0
	else:
		UI.text(self, _pct(float(r.ok + r.bad) / maxi(1, r.notes)), Vector2(x, y + 28.0), 30, Palette.paper, UI.NUM)
		UI.text(self, "of %s notes aren't GOOD: %d OK, %d BAD" % [UI.grouped(r.notes), r.ok, r.bad], Vector2(x + 96.0, y + 22.0), 13, Palette.paper)
		_label("85% GOOD IS THE BAR FOR MOVING UP", x, y + 54.0)


func _draw_findings(r: Dictionary, H: float) -> void:
	var x := LEFT_X
	var w := LEFT_W
	var y := 158.0
	_label("WHAT TO WORK ON", x, y, Palette.accent)
	y += 10.0
	var bottom := H - 40.0
	if r.findings.is_empty():
		var msg := "Nothing stands out from chance yet."
		if r.notes < Diagnosis.MIN_NOTES:
			msg = "Too few notes to say (%d of %d needed). Try All songs (Tab), or play more." % [r.notes, Diagnosis.MIN_NOTES]
		var ly := y + 22.0
		for line in UI.wrap(msg + " Patterns on the right are ranked anyway, marked by how sure the numbers are.", w, 14):
			UI.text(self, line, Vector2(x, ly), 14, Palette.mist)
			ly += 20.0
		return
	finding = clampi(finding, 0, r.findings.size() - 1)
	for i in r.findings.size():
		var f: Dictionary = r.findings[i]
		var on: bool = i == finding
		var why: Array = UI.wrap(f.why, w - 34.0, 12)
		var fix: Array = UI.wrap(f.fix, w - 34.0, 12) if on else []
		if not on:
			why = why.slice(0, 1)
		var h := 34.0 + why.size() * 16.0 + (fix.size() * 16.0 + 6.0 if on else 0.0)
		if y + h > bottom:
			UI.text(self, "+%d more  ← →" % (r.findings.size() - i), Vector2(x + w, bottom + 2.0), 11, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
			break
		var rect := Rect2(x, y, w, h)
		_hits.append([rect, "finding", i])
		var hot: bool = _hover == "finding:%d" % i
		UI.plate(self, rect, Color(Palette.bg.darkened(0.3), 0.7) if on else Color(1, 1, 1, 0.06 if hot else 0.025), Color(1, 1, 1, 0.18 if on else 0.08), 8.0)
		if on:
			draw_rect(Rect2(x, y + 3.0, 3.0, h - 6.0), Palette.accent)
		UI.text(self, UI.fit(f.title, w - 28.0, 15, UI.BOLD), Vector2(x + 16.0, y + 22.0), 15, Palette.paper if on else Color(Palette.paper, 0.85), UI.BOLD)
		var ly := y + 40.0
		for k in why.size():
			var line: String = why[k]
			UI.text(self, UI.fit(line, w - 34.0, 12) if on else UI.fit(line + ("…" if not on and UI.wrap(f.why, w - 34.0, 12).size() > 1 else ""), w - 34.0, 12), Vector2(x + 16.0, ly), 12, Palette.mist)
			ly += 16.0
		if on:
			ly += 4.0
			for line in fix:
				UI.text(self, line, Vector2(x + 16.0, ly), 12, Palette.accent)
				ly += 16.0
		y += h + 6.0


func _draw_tabs(_W: float) -> void:
	var x := RIGHT_X
	var y := 100.0
	for i in TABS.size():
		var w := UI.tw(TABS[i], 14) + 40.0
		var rect := Rect2(x, y, w, 30.0)
		var on: bool = i == tab
		_hits.append([rect, "tab", i])
		if _hover == "tab:%d" % i and not on:
			draw_rect(rect, Color(1, 1, 1, 0.05))
		UI.text(self, str(i + 1), Vector2(x + 10.0, y + 20.0), 10, Color(Palette.accent if on else Palette.mist, 0.9), UI.CAPS)
		UI.text(self, TABS[i], Vector2(x + 26.0, y + 20.0), 14, Palette.paper if on else Palette.mist)
		if on:
			draw_rect(Rect2(x + 4.0, y + 28.0, w - 8.0, 3.0), Palette.accent)
		x += w + 4.0


# ---- patterns

func _draw_patterns(r: Dictionary, p: Rect2) -> void:
	var x := p.position.x + 16.0
	var right := p.end.x - 16.0
	var list: Array = r.patterns
	if list.is_empty():
		UI.text(self, "No pattern has come up often enough yet.", p.get_center(), 15, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var cols := [right - 300.0, right - 232.0, right - 158.0, right - 78.0, right]
	var y := p.position.y + 20.0
	_label("PATTERN", x, y)
	_label("WRONG", cols[0], y, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_RIGHT)
	_label("AT THIS SPEED", cols[1] + 34.0, y, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_RIGHT)
	_label("EXTRA", cols[2] + 26.0, y, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_RIGHT)
	_label("SURE?", cols[4], y, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_RIGHT)
	y += 8.0
	var detail_h := 142.0
	var rh := 31.0
	var rows := int((p.size.y - 28.0 - detail_h) / rh)
	var sel: int = clampi(_sel.Patterns, 0, list.size() - 1)
	_sel.Patterns = sel
	var first := clampi(sel - rows / 2, 0, maxi(0, list.size() - rows))
	for i in range(first, mini(first + rows, list.size())):
		var q: Dictionary = list[i]
		var rect := Rect2(p.position.x + 6.0, y + (i - first) * rh, p.size.x - 12.0, rh - 2.0)
		_hits.append([rect, "pattern", i])
		var on: bool = i == sel
		if on:
			draw_rect(rect, Color(1, 1, 1, 0.07))
			draw_rect(Rect2(rect.position.x, rect.position.y, 3.0, rect.size.y), Palette.accent)
		elif _hover == "pattern:%d" % i:
			draw_rect(rect, Color(1, 1, 1, 0.03))
		var ty := rect.position.y + 20.0
		var cx := x
		if q.stream:
			UI.text(self, "…", Vector2(cx, ty - 1.0), 14, Palette.mist)
			cx += 14.0
		cx = _chips(cx, rect.get_center().y, q.shape, 7.0)
		UI.text(self, "%s%s" % [q.cls, "  stream" if q.stream else ""], Vector2(cx + 8.0, ty - 2.0), 11, Palette.mist)
		UI.text(self, _pct(float(q.k) / q.n), Vector2(cols[0], ty), 14, Palette.paper, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		UI.text(self, _pct(q.e / q.n), Vector2(cols[1] + 34.0, ty), 14, Palette.mist, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		UI.text(self, "%+.0f" % q.excess, Vector2(cols[2] + 26.0, ty), 14, Palette.accent if q.excess >= 2.0 else Palette.mist, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		var ev: Array = EVID[q.evidence]
		UI.text(self, ev[0], Vector2(cols[4], ty - 1.0), 10, ev[1], UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	# the selected pattern
	var q: Dictionary = list[sel]
	var dy := p.end.y - detail_h
	draw_line(Vector2(p.position.x + 8.0, dy), Vector2(p.end.x - 8.0, dy), Color(1, 1, 1, 0.12), 1.0)
	var top := 1
	for v in q.pos_k:
		top = maxi(top, v)
	var heat: Array = q.pos_k.map(func(v): return float(v) / top)
	var cy := dy + 58.0
	_label("WHICH NOTE", x, dy + 18.0)
	var nx := _chips(x, cy + 12.0, q.shape, 12.0, 1.0, heat, 30.0)
	for i in q.pos_k.size():
		UI.text(self, str(q.pos_k[i]), Vector2(x + 12.0 + i * 30.0, cy + 42.0), 12, Palette.paper if q.pos_k[i] > 0 else Palette.mist, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	var dx := maxf(nx + 24.0, x + 170.0)
	if r.alt:
		_label("STARTING HAND", dx, dy + 18.0)
	for i in (2 if r.alt else 0):
		var h: String = ["L", "R"][i]
		var s: Array = q.start[h]
		var rate = "%s of %d" % [_pct(float(s[0]) / s[1]) if s[1] > 0 else "–", s[1]]
		UI.text(self, h, Vector2(dx, dy + 40.0 + i * 20.0), 13, Palette.mist)
		UI.text(self, rate, Vector2(dx + 16.0, dy + 40.0 + i * 20.0), 13, Palette.paper)
	UI.text(self, "%.1f notes/s" % q.nps.m, Vector2(dx, dy + 92.0), 12, Palette.mist)
	UI.text(self, "seen %d× in %d song%s" % [q.seen.size(), q.songs.size(), "" if q.songs.size() == 1 else "s"], Vector2(dx, dy + 108.0), 12, Palette.mist)
	var ex := dx + 150.0
	_label("WHAT HAPPENED", ex, dy + 18.0)
	var ly := dy + 40.0
	var causes: Array = q.causes.keys()
	causes.sort_custom(func(a, b): return q.causes[a] > q.causes[b])
	if causes.is_empty():
		UI.text(self, "no misses" if kind_i == 0 else "OK hits only", Vector2(ex, ly), 12, Palette.mist)
	for c in causes.slice(0, 3):
		draw_rect(Rect2(ex, ly - 9.0, 8.0, 8.0), CAUSE_COL[c])
		UI.text(self, "%s  %d" % [Diagnosis.CAUSE_NAMES[c], q.causes[c]], Vector2(ex + 13.0, ly), 12, Palette.paper)
		ly += 18.0
	var w := Diagnosis.worst_place(q)
	if not w.is_empty():
		var h: Dictionary = _heads[w.run]
		var label := UI.fit("Practise m%d–%d of %s" % [w.m, w.m + 1, h.title], right - ex - 80.0, 12)
		_practise_button(ex, dy + 100.0, right, label)


func _practise_button(x: float, y: float, right: float, label: String) -> void:
	var rect := Rect2(x, y, right - x, 28.0)
	var hot: bool = _hover == "practise:0"
	UI.plate(self, rect, Color(Palette.accent, 0.22 if hot else 0.1), Color(Palette.accent, 0.8), 7.0)
	UI.text(self, label, Vector2(x + 12.0, y + 19.0), 12, Palette.paper)
	UI.text(self, "SPACE", Vector2(right - 10.0, y + 18.0), 9, Palette.mist, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	_hits.append([rect, "practise", 0])


# ---- misses: one at a time

func _draw_misses(r: Dictionary, p: Rect2) -> void:
	var x := p.position.x + 16.0
	var right := p.end.x - 16.0
	if r.clusters.is_empty():
		UI.text(self, "No misses here. Nothing to look at.", p.get_center(), 15, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		return
	_sel.Misses = clampi(_sel.Misses, 0, r.clusters.size() - 1)
	var c: Dictionary = r.clusters[_sel.Misses]
	var notes: Array = r.by_run[c.run]
	var h: Dictionary = _heads[c.run]
	var a: Dictionary = notes[c.i]
	UI.text(self, UI.fit(str(h.title), right - x - 170.0, 15, UI.BOLD), Vector2(x, p.position.y + 24.0), 15, Palette.paper, UI.BOLD)
	var clusters_here := 0
	var idx := 0
	for i in r.clusters.size():
		if r.clusters[i].run == c.run:
			clusters_here += 1
			if i < _sel.Misses:
				idx += 1
	UI.text(self, "%s  ·  MISS %d OF %d" % [UI.stamp(float(h.t)).to_upper(), idx + 1, clusters_here], Vector2(right, p.position.y + 22.0), 10, Palette.mist, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	# the run as a strip, a tick per first miss
	var sy := p.position.y + 36.0
	var t0: float = notes[0].t
	var t1: float = maxf(notes[-1].t, t0 + 1.0)
	var sw := right - x
	draw_rect(Rect2(x, sy, sw, 16.0), Color(0, 0, 0, 0.35))
	for i in r.clusters.size():
		var q: Dictionary = r.clusters[i]
		if q.run != c.run:
			continue
		var mx: float = x + (r.by_run[q.run][q.i].t - t0) / (t1 - t0) * sw
		var tick := Rect2(mx - 1.5, sy, 3.0, 16.0)
		draw_rect(tick, CAUSE_COL[q.cause])
		_hits.append([Rect2(mx - 5.0, sy - 2.0, 10.0, 20.0), "miss", i])
	var sx: float = x + (a.t - t0) / (t1 - t0) * sw
	draw_rect(Rect2(sx - 3.0, sy - 3.0, 6.0, 22.0), Palette.paper, false, 1.5)
	# the notes around it, spaced as they are in time
	var lane := Rect2(p.position.x + 8.0, sy + 30.0, p.size.x - 16.0, 86.0)
	draw_rect(lane, Color(Palette.plate, 0.8))
	var cy := lane.position.y + 34.0
	var cx := lane.position.x + lane.size.x * 0.4
	var scale := 0.42  # px per chart ms
	draw_line(Vector2(cx, lane.position.y), Vector2(cx, lane.end.y), Color(Palette.paper, 0.18), 1.0)
	for i in range(maxi(0, c.i - 14), mini(notes.size(), c.i + 16)):
		var n: Dictionary = notes[i]
		var nx: float = cx + (n.t - a.t) * scale
		if nx < lane.position.x + 12.0 or nx > lane.end.x - 12.0:
			continue
		var big: bool = n.kind == "D" or n.kind == "K"
		var rad := 13.0 if big else 10.0
		var col: Color = Player.C_DON if n.c == "d" else Player.C_KA
		draw_circle(Vector2(nx, cy), rad, Color(col, 1.0 if n.grade == "b" else 0.5), true, -1, true)
		if n.grade == "b":
			var ring: Color = Palette.paper if i == c.i else Color(Palette.paper, 0.6)
			draw_arc(Vector2(nx, cy), rad + 3.0, 0.0, TAU, 28, ring, 2.5 if i == c.i else 1.5, true)
		var press: String = n.hand if n.hand != "" else "–"
		var pc: Color = Palette.mist if n.grade != "b" else Palette.paper
		if n.slip:
			pc = Hud.SLIP_COL
		UI.text(self, press, Vector2(nx, cy + 34.0), 12, pc, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		if n.pc != "" and n.pc != n.c:  # pressed the other colour: a small dot of it
			draw_circle(Vector2(nx, cy + 41.0), 3.5, Player.C_DON if n.pc == "d" else Player.C_KA, true, -1, true)
	_label("HANDS", lane.position.x + 6.0, cy + 34.0)
	# what happened, in words
	var y := lane.end.y + 22.0
	var lines := _explain(r, c, a, h, notes)
	UI.text(self, lines.title, Vector2(x, y), 16, Palette.paper, UI.BOLD)
	y += 20.0
	for line in UI.wrap(lines.detail, right - x, 13):
		UI.text(self, line, Vector2(x, y), 13, Palette.mist)
		y += 18.0
	# the numbers
	y += 8.0
	var tw := (right - x) / 4.0
	var facts: Array = lines.facts
	for i in facts.size():
		var fx := x + i * tw
		if i > 0:
			draw_line(Vector2(fx - 10.0, y - 4.0), Vector2(fx - 10.0, y + 32.0), Color(1, 1, 1, 0.1), 1.0)
		UI.text(self, facts[i][0], Vector2(fx, y + 16.0), 19, Palette.paper, UI.NUM)
		UI.text(self, facts[i][1], Vector2(fx, y + 32.0), 9, Palette.mist, UI.CAPS)
	y += 52.0
	# every first miss of this run
	draw_line(Vector2(x - 8.0, y - 6.0), Vector2(right + 8.0, y - 6.0), Color(1, 1, 1, 0.1), 1.0)
	var bottom := p.end.y - 44.0
	var rh := 21.0
	var rows := maxi(1, int((bottom - y) / rh))
	var here: Array = []
	for i in r.clusters.size():
		if r.clusters[i].run == c.run:
			here.append(i)
	var first := clampi(idx - rows / 2, 0, maxi(0, here.size() - rows))
	for k in range(first, mini(first + rows, here.size())):
		var ci: int = here[k]
		var q: Dictionary = r.clusters[ci]
		var n: Dictionary = notes[q.i]
		var rect := Rect2(x - 8.0, y + (k - first) * rh, right - x + 16.0, rh - 1.0)
		_hits.append([rect, "miss", ci])
		if ci == _sel.Misses:
			draw_rect(rect, Color(1, 1, 1, 0.08))
			draw_rect(Rect2(rect.position.x, rect.position.y, 3.0, rect.size.y), Palette.accent)
		elif _hover == "miss:%d" % ci:
			draw_rect(rect, Color(1, 1, 1, 0.04))
		var ty := rect.position.y + 15.0
		draw_rect(Rect2(x, ty - 9.0, 8.0, 8.0), CAUSE_COL[q.cause])
		UI.text(self, "M%d" % q.m, Vector2(x + 16.0, ty), 12, Palette.paper)
		UI.text(self, Diagnosis.CAUSE_NAMES[q.cause], Vector2(x + 62.0, ty), 12, Palette.mist)
		UI.text(self, "%.1f notes/s" % n.nps, Vector2(right - 90.0, ty), 12, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
		UI.text(self, "+%d after" % (q.count - 1) if q.count > 1 else "", Vector2(right, ty), 12, Palette.paper, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
	_practise_button(x, p.end.y - 38.0, right, "Practise m%d–%d" % [a.m, a.m + 1])


## one miss in words: {title, detail, facts [[value, label]]}
func _explain(r: Dictionary, c: Dictionary, a: Dictionary, _h: Dictionary, notes: Array) -> Dictionary:
	var names := {"d": "don", "k": "kat"}
	var title := ""
	var detail := ""
	match a.cause:
		"none":
			title = "M%d: no key pressed" % a.m
			detail = "The %s went by with no press." % names[a.c]
		"colour_finger":
			title = "M%d: wrong colour, right hand" % a.m
			detail = "Pressed %s where a %s was due. Your hand order was fine, so this is the finger, not alternation." % [names[a.pc], names[a.c]]
		"colour":
			title = "M%d: wrong colour" % a.m
			detail = "Pressed %s where a %s was due." % [names[a.pc], names[a.c]]
		"colour_hand":
			title = "M%d: wrong colour and wrong hand" % a.m
			detail = "Pressed %s with your %s where a %s on your %s was due: the colour chose the hand." % [names[a.pc], "left" if a.hand == "L" else "right", names[a.c], "left" if a.exp == "L" else "right"]
		"early":
			title = "M%d: right key, too early" % a.m
			detail = "The right key %.0f ms before the note, outside the OK window." % absf(a.dt)
		"late":
			title = "M%d: right key, too late" % a.m
			detail = "The right key %.0f ms after the note, outside the OK window." % a.dt
	if a.wc == "stuck":
		detail += " The finger stayed on the previous note's colour."
	elif a.wc == "ahead":
		detail += " The colour changed one note too soon: the next note is that colour."
	if a.get("after_slip", false):
		detail += " It came just after a same-hand slip."
	if c.count > 1:
		detail += " %d more missed right after it." % (c.count - 1)
	var band: Dictionary = r.bands[a.band]
	var pat := "–"
	if a.b >= 0:
		pat = Diagnosis.shape_text(a.shape).replace(" ", "") + (" n%d" % (a.pos + 1))
	return {"title": title, "detail": detail, "facts": [
		["%.1f" % a.nps, "NOTES / SECOND"],
		[_pct(band.rate), "YOUR %s AT THIS SPEED" % ("MISS RATE" if kind_i == 0 else "RATE")],
		["%+.0f ms" % a.dt if not is_nan(a.dt) else "–", "PRESS TIMING"],
		[pat, "BURST, WHICH NOTE"],
	]}


# ---- speed

func _draw_speed(r: Dictionary, p: Rect2) -> void:
	var x := p.position.x + 54.0
	var w := p.size.x - 54.0 - 20.0
	var bands: Array = r.bands
	var top := 0.02
	for b in bands:
		if b.n >= 20:
			top = maxf(top, b.rate)
	var nb := bands.size()
	var bw := w / nb
	var y0 := p.position.y + 40.0
	var h1 := 190.0
	UI.text(self, "How often notes go wrong, by speed", Vector2(p.position.x + 16.0, p.position.y + 24.0), 15, Palette.paper)
	var base := y0 + h1
	draw_line(Vector2(x, base), Vector2(x + w, base), Color(1, 1, 1, 0.25), 1.0)
	var bx: float = base - h1 * clampf(r.base / top, 0.0, 1.0)
	draw_line(Vector2(x, bx), Vector2(x + w, bx), Color(Palette.paper, 0.3), 1.0)
	UI.text(self, _pct(r.base), Vector2(x - 6.0, bx + 4.0), 11, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in nb:
		var b: Dictionary = bands[i]
		var rect_x := x + i * bw + 6.0
		var enough: bool = b.n >= 20
		var hh: float = h1 * clampf(_e("band%d" % i, b.rate if enough else 0.0) / top, 0.0, 1.0)
		if enough:
			draw_rect(Rect2(rect_x, base - hh, bw - 12.0, hh), Palette.accent)
			UI.text(self, _pct(b.rate), Vector2(rect_x + (bw - 12.0) / 2.0, base - hh - 6.0), 13, Palette.paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		elif b.n > 0:
			UI.text(self, "few", Vector2(rect_x + (bw - 12.0) / 2.0, base - 6.0), 11, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		UI.text(self, b.name, Vector2(rect_x + (bw - 12.0) / 2.0, base + 16.0), 12, Palette.paper, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		UI.text(self, "%s" % UI.grouped(b.n), Vector2(rect_x + (bw - 12.0) / 2.0, base + 31.0), 10, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
	_label("NOTES / SECOND, AND HOW MANY NOTES", x, base + 46.0)
	# timing spread, its own chart on the same columns
	var y1 := base + 84.0
	UI.text(self, "How spread your timing is (ms, lower = steadier)", Vector2(p.position.x + 16.0, y1 - 8.0), 15, Palette.paper)
	var h2 := p.end.y - y1 - 34.0
	var sdtop := 10.0
	for b in bands:
		if b.t.n >= 20:
			sdtop = maxf(sdtop, Diagnosis.sd(b.t))
	var base2 := y1 + h2
	draw_line(Vector2(x, base2), Vector2(x + w, base2), Color(1, 1, 1, 0.25), 1.0)
	for i in nb:
		var b: Dictionary = bands[i]
		if b.t.n < 20:
			continue
		var s: float = Diagnosis.sd(b.t)
		var hh: float = h2 * clampf(_e("sd%d" % i, s) / sdtop, 0.0, 1.0)
		var rect_x := x + i * bw + 6.0
		draw_rect(Rect2(rect_x, base2 - hh, bw - 12.0, hh), Palette.mist)
		UI.text(self, "±%.0f" % s, Vector2(rect_x + (bw - 12.0) / 2.0, base2 - hh - 5.0), 12, Palette.paper, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		UI.text(self, "%+.0f" % b.t.m, Vector2(rect_x + (bw - 12.0) / 2.0, base2 + 15.0), 11, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
	_label("AVERAGE", x - 44.0, base2 + 15.0)


# ---- hands

func _draw_hands(r: Dictionary, p: Rect2) -> void:
	var x := p.position.x + 16.0
	var w := p.size.x - 32.0
	var y := p.position.y + 12.0
	_label("EACH FINGER, AS ON THE DRUM  ·  THE TICK IS WHAT THE SPEED PREDICTS", x, y + 8.0)
	y += 18.0
	var order: Array = []  # one tile per finger, left to right; kkdd's two left keys are one colour, so one tile
	var keys: Array = Settings.get_v("keys")
	for i in 4:
		var id: String = ("L" if i < 2 else "R") + layout[i]
		var key_name := OS.get_keycode_string(int(keys[i])) if i < keys.size() else ""
		var known := order.filter(func(o): return o[0] == id)
		if known.is_empty():
			order.append([id, "%s %s" % [id[0], "don" if layout[i] == "d" else "kat"], key_name])
		else:
			known[0][2] += " " + key_name
	var tw := (w - 6.0 * (order.size() - 1)) / order.size()
	for i in order.size():
		var f: Dictionary = r.fingers[order[i][0]]
		var rect := Rect2(x + i * (tw + 6.0), y, tw, 86.0)
		UI.plate(self, rect, Color(1, 1, 1, 0.04), Color(1, 1, 1, 0.1), 7.0)
		draw_circle(Vector2(rect.position.x + 16.0, rect.position.y + 17.0), 7.0, Player.C_KA if order[i][0].ends_with("k") else Player.C_DON, true, -1, true)
		UI.text(self, order[i][1], Vector2(rect.position.x + 29.0, rect.position.y + 22.0), 12, Palette.paper)
		UI.text(self, order[i][2], Vector2(rect.end.x - 12.0, rect.position.y + 22.0), 10, Palette.mist, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		var rate = float(f.k) / f.n if f.n > 0 else 0.0
		UI.text(self, _pct(_e("fin" + order[i][0], rate)) if f.n > 0 else "–", Vector2(rect.position.x + 12.0, rect.position.y + 50.0), 22, Palette.paper, UI.NUM)
		UI.text(self, "expected %s" % _pct(f.e / f.n) if f.n > 0 else "", Vector2(rect.end.x - 10.0, rect.position.y + 48.0), 10, Palette.mist, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
		UI.text(self, "%+.0f ms  ±%.0f" % [f.t.m, Diagnosis.sd(f.t)] if f.t.n > 0 else "", Vector2(rect.position.x + 12.0, rect.position.y + 72.0), 11, Palette.mist)
	y += 100.0
	var sl: Dictionary = r.slices
	var top := 0.02
	for k in sl:
		if sl[k].n >= 20:
			top = maxf(top, float(sl[k].k) / sl[k].n)
	for d in r.depth:
		if d.n >= 20:
			top = maxf(top, float(d.k) / d.n)
	top *= 1.1
	var groups := [["COLOUR", [["Colour just changed", "change"], ["Same colour as before", "same"]]],
		["WHERE IN A BURST", [["First note", "first"], ["Middle", "middle"], ["Last note", "last"], ["After a rest", "free"]]]]
	for g in groups:
		_label(g[0], x, y + 8.0)
		y += 14.0
		for item in g[1]:
			var e: Dictionary = sl.get(item[1], {"n": 0, "k": 0, "e": 0.0})
			_rate_row(x, y, w, item[0], e.n, e.k, e.e, top, "s" + item[1])
			y += 22.0
		y += 6.0
	_label("DEEP INTO A BURST (NOTE NUMBER)", x, y + 8.0)
	y += 14.0
	for i in r.depth.size():
		var d: Dictionary = r.depth[i]
		if d.n >= 10:
			_rate_row(x, y, w, "Note %s" % d.name, d.n, d.k, d.e, top, "d%d" % i)
			y += 22.0
	y += 4.0
	var clean: float = 100.0 * (r.checked - r.slips) / maxi(1, r.checked)
	var sb: Dictionary = r.timing.slip_by
	_label("ALTERNATION", x, y + 8.0)
	var alt_text := "%.1f%% clean  ·  %d slips  ·  on a colour change %d of %d, same colour %d of %d" % [clean, r.slips, sb.change[0], sb.change[1], sb.same[0], sb.same[1]]
	UI.text(self, alt_text if r.alt else "Not checked: on %s each colour has its own hand" % layout, Vector2(x + 110.0, y + 9.0), 12, Palette.paper if r.alt else Palette.mist)
