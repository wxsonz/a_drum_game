class_name DiagnosePage
extends Control
## The diagnose page: what's really going wrong when you practise. The numbers come from Diagnosis,
## worked out on a worker from runs saved note by note (NoteLog). Street print, shaped as a case file:
##   left   the hero sheet: the finding in view, big, on a slab in the course colour (a big figure, the finding, why it
##          is so, what to do), and on its ink band what the misses are (first misses against knock-ons, and their causes)
##   right  four printouts, clipped to the wall, which a finding jumps to:
##          Patterns  ranked by misses beyond what the speed explains, and which note of each
##          Misses    every first miss in a run: the notes around it, the keys pressed, and why
##          Speed     how often notes go wrong, and how spread your timing is, at each speed
##          Hands     each finger; colour changes; where in a burst; slips
##   foot   the other findings, pinned as small cards (the next ones after the one in view)
## Keys: ← → finding · ↑↓ row · 1-4 view · PgUp PgDn run (Misses) · Tab scope · W runs · G what counts
## · Space practise this spot · Esc back. Everything is clickable.
## Colour: the base is ink, paper and grey; colour comes only from the course (the hero slab, the marks on a chart) and
## the song cover's palette (the tags, the causes, the dots on the wall). Note colours stay fixed: they carry meaning.
## Cost per frame: no heavy drawing. The halftones are baked once (UI.halftone_in), text lines are cached by UI, and the
## layout of the hero and the cards is worked out once per result (_cached).

signal done

signal play(dir: String, course: String, opts: Dictionary)

const TABS := ["Patterns", "Misses", "Speed", "Hands"]
const SCOPES := ["This run", "This chart", "All songs"]
const WINDOWS := [30, 100, 0]
const EVID := {"strong": "CLEAR", "maybe": "LIKELY", "thin": "TOO FEW", "fine": "OK"}
const CAUSE_WORD := {"none": "No key", "colour_hand": "Colour + hand", "colour_finger": "Wrong colour", "colour": "Wrong colour", "early": "Early", "late": "Late"}
const MARGIN := 36.0  ## the wall's edge to the sheets
const SHEET_TOP := 76.0
const FOOT := 48.0  ## the strip at the bottom for the key hints
const HERO_ROT := -0.021  ## radians: the hero sheet's turn
const PRINT_ROT := 0.010
const CARD_ROTS := [-0.028, 0.021, -0.016]
const CARD_H := 88.0
const CARD_SLOTS := 3
const HANDS_SLICES := 6  ## the Hands view's fixed rows: 2 colour slices and 4 burst ones
const HANDS_LEAD := 198.0  ## its header and finger tiles, down to the first of those rows, px
const HANDS_TAIL := 26.0  ## under the ALTERNATION line's baseline: its descenders and the sheet's margin
const CAUSE_LUM := 0.20  ## the causes' relative luminance: >= 4:1 against ink and against paper
const CAUSE_SAT := 0.55  ## ...at this saturation, so every hue reaches that luminance
const CAUSE_HUE_GAP := 30.0  ## degrees: hues closer than this read as one colour, so one is dropped
const BAND_H := 108.0  ## the ink band at the hero sheet's foot
const HERO_PAD := 30.0  ## the hero sheet's side margin
const DOTS_H := 200.0  ## the hero slab's dotted top, px (the slab is never lower than this)
const SLAB_X0 := 64.0  ## its top edge starts here (its left side leans back by UI.SLANT)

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
var _hits: Array = []  ## [bounding rect, action, arg, polygon on screen]
var _hover := ""
var _ease := {}  ## key -> value shown, easing toward its target
var _dt := 0.016
var _gen := 0  ## counts results: what _cached holds belongs to one
var _memo := {}
var _xf := Transform2D.IDENTITY  ## the turn of the sheet being drawn, for the hit areas

var _ink: Color
var _paper: Color
var _grey: Color
var _plate: Color
var _stock: Color
var _cc: Color  ## the course colour
var _pal: Array = []  ## the cover's palette [[colour, share]], or just the course colour
var _cause_cols: Array = []  ## the six cause colours of this palette (see _cause_pal)
var _cause_key := ""
var _cover: Variant = null


func _ready() -> void:
	var vp := get_viewport()
	size = vp.get_visible_rect().size
	vp.size_changed.connect(func(): size = vp.get_visible_rect().size)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ink = Palette.PRINT_INK
	_paper = Palette.PRINT_PAPER
	_grey = Palette.PRINT_GREY
	_plate = Palette.PRINT_PLATE
	_stock = Palette.PRINT_STOCK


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
	_gen += 1
	_memo.clear()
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
		if h[0].has_point(pos) and Geometry2D.is_point_in_polygon(pos, h[3]):
			return h
	return null


## a click area, in the coordinates of the sheet being drawn: kept as the polygon it covers on screen
func _hit(r: Rect2, action: String, arg: int) -> void:
	var poly := PackedVector2Array()
	var bb := Rect2(_xf * r.position, Vector2.ZERO)
	for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var q: Vector2 = _xf * c
		poly.append(q)
		bb = bb.expand(q)
	_hits.append([bb, action, arg, poly])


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


## what a layout took work to find, kept until the next result (or window size)
func _cached(key: String, make: Callable) -> Variant:
	var k := "%d|%d|%s" % [_gen, kind_i, key]
	var v = _memo.get(k)
	if v == null:
		v = make.call()
		_memo[k] = v
	return v


# ---------- small parts ----------

func _dim() -> Color:
	return Color(_ink, 0.6)


## the colour of a cause of a first miss: the cover's hues when it has six that differ, else its main hue
## turned evenly round the wheel. All six share one lightness, so each reads on ink and on paper.
func _cause_col(c: String) -> Color:
	var i := Diagnosis.CAUSES.find(c)
	return _cause_pal()[maxi(i, 0)]


## The six cause colours, worked out once per palette: six different hues at the same lightness.
## A cover with six usable hues gives them (its own colours, re-lit to a shade that reads); a one-colour
## cover, no cover at all, or a grey one gives its main hue turned round the wheel in six even steps, so
## `early` and `late` stay as visible on the ink band as `none` is.
func _cause_pal() -> Array:
	var key := "%d|%s" % [_gen, str(_pal)]
	if not _cause_cols.is_empty() and _cause_key == key:
		return _cause_cols
	var hues: Array = []
	for item in _pal:
		var c: Color = item[0]
		if c.s * c.v < 0.15:  # a grey: no hue to keep
			continue
		var h := c.h * 360.0
		var far := true
		for u in hues:
			if absf(fposmod(h - u + 180.0, 360.0) - 180.0) < CAUSE_HUE_GAP:
				far = false
		if far:
			hues.append(h)
	_cause_cols = []
	if hues.size() >= Diagnosis.CAUSES.size():
		for k in Diagnosis.CAUSES.size():
			_cause_cols.append(_cause_tone(hues[k]))
	else:
		var main: float = hues[0] if not hues.is_empty() else (_cc.h * 360.0 if _cc.s >= 0.15 else 0.0)
		for k in Diagnosis.CAUSES.size():
			_cause_cols.append(_cause_tone(main + 360.0 * float(k) / Diagnosis.CAUSES.size()))
	_cause_key = key
	return _cause_cols


## one hue at the causes' fixed luminance, found by bisection: >= 4:1 against both ink and paper
func _cause_tone(hue: float) -> Color:
	var lo := 0.0
	var hi := 1.0
	for i in 18:
		var v := (lo + hi) / 2.0
		if _rel_lum(Color.from_hsv(fposmod(hue, 360.0) / 360.0, CAUSE_SAT, v)) < CAUSE_LUM:
			lo = v
		else:
			hi = v
	return Color.from_hsv(fposmod(hue, 360.0) / 360.0, CAUSE_SAT, (lo + hi) / 2.0)


## relative luminance, as WCAG measures contrast
static func _rel_lum(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b


## a ruled swatch of a cause, on paper or on ink
func _swatch(x: float, y: float, c: String, on_ink := false) -> void:
	var r := Rect2(x, y, 8.0, 8.0)
	draw_rect(r, _cause_col(c))
	if not on_ink:
		draw_rect(r, Color(_ink, 0.45), false, 1.0)


## the segmented controls of the wall: slanted slabs, the chosen one paper. Returns the left edge.
func _seg(right: float, y: float, items: Array, sel: int, action: String) -> float:
	var widths: Array = items.map(func(s): return UI.tw(str(s).to_upper(), UI.LABEL, UI.CAPS) + 26.0)
	var total := 0.0
	for w in widths:
		total += w + 3.0
	var x := right - total + 3.0
	var left := x
	for i in items.size():
		var r := Rect2(x, y, widths[i], 26.0)
		var on: bool = i == sel
		var hot: bool = _hover == "%s:%d" % [action, i]
		UI.fill(self, UI.slab_pts(r.position.x, r.position.y, r.end.x, r.end.y, 6.0), _paper if on else (_plate.lightened(0.14) if hot else _plate))
		UI.text(self, str(items[i]).to_upper(), Vector2(x + widths[i] / 2.0 + 3.0, y + 17.0), UI.LABEL, _ink if on else (_paper if hot else _grey), UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		_hit(Rect2(r.position.x, r.position.y, r.size.x + 6.0, r.size.y), action, i)
		x += widths[i] + 3.0
	return left


## a shape as notes: don red, kat blue. heat (optional): per note 0..1, drawn as a bar above it
func _chips(x: float, y: float, shape: String, r: float, a := 1.0, heat: Array = [], step := 0.0) -> float:
	if step <= 0.0:
		step = r * 2.0 + 3.0
	for i in shape.length():
		var c := Vector2(x + r + i * step, y)
		if not heat.is_empty():
			var bh: float = 22.0 * heat[i]
			draw_rect(Rect2(c.x - r * 0.7, y - r - 5.0 - 22.0, r * 1.4, 22.0), Color(_ink, 0.08 * a))
			if bh > 0.0:
				draw_rect(Rect2(c.x - r * 0.7, y - r - 5.0 - bh, r * 1.4, bh), Color(_cc, a))
		draw_circle(c, r, Color(Player.C_DON if shape[i] == "d" else Player.C_KA, a), true, -1, true)
	return x + shape.length() * step


func _label(s: String, x: float, y: float, col := Color(0, 0, 0, 0), align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	UI.text(self, s, Vector2(x, y), UI.LABEL, _dim() if col.a == 0.0 else col, UI.CAPS, align)


func _pct(x: float) -> String:
	return "%.0f%%" % (x * 100.0) if x >= 0.095 else "%.1f%%" % (x * 100.0)


## label, rate bar with a tick at what the speed predicts, numbers; a row of the Hands view
func _rate_row(x: float, y: float, w: float, label: String, n: int, k: int, e: float, top: float, id: String) -> void:
	UI.text(self, label, Vector2(x, y + 12.0), UI.SMALL, _ink)
	var bx := x + 170.0
	var bw := w - 170.0 - 150.0
	var rate = float(k) / n if n > 0 else 0.0
	draw_rect(Rect2(bx, y + 2.0, bw, 12.0), Color(_ink, 0.08))
	draw_rect(Rect2(bx, y + 2.0, bw * clampf(_e(id, rate) / top, 0.0, 1.0), 12.0), _cc)
	if n > 0:
		var ex := bx + bw * clampf(e / n / top, 0.0, 1.0)
		draw_line(Vector2(ex, y), Vector2(ex, y + 16.0), _ink, 2.0)
	UI.text(self, _pct(rate) if n > 0 else "–", Vector2(bx + bw + 56.0, y + 13.0), UI.SMALL, _ink, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
	UI.text(self, "of %s" % UI.grouped(n), Vector2(x + w, y + 12.0), UI.LABEL, _dim(), UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)


## A sheet of paper laid on the wall, turned: draw in its own coordinates (0,0 its corner), then _sheet_end.
func _sheet(centre: Vector2, sz: Vector2, rot: float, stock: Color) -> void:
	UI.poster(self, centre, sz, rot, stock)
	_xf = Transform2D(rot, centre - (sz / 2.0).rotated(rot))


func _sheet_end() -> void:
	UI.poster_end(self)
	_xf = Transform2D.IDENTITY


## a practise button: ink slab, the course colour when pointed at
func _practise_button(x: float, y: float, right: float, label: String) -> void:
	var rect := Rect2(x, y, right - x, 28.0)
	var hot: bool = _hover == "practise:0"
	UI.fill(self, UI.slab_pts(rect.position.x, rect.position.y, rect.end.x - 8.0, rect.end.y, 8.0), _cc if hot else _ink)
	UI.text(self, UI.fit(label, rect.size.x - 96.0, UI.SMALL), Vector2(x + 14.0, y + 19.0), UI.SMALL, _ink if hot else _paper)
	UI.text(self, "SPACE", Vector2(right - 20.0, y + 18.0), UI.LABEL, Color(_ink, 0.7) if hot else _grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	_hit(rect, "practise", 0)


# ---------- drawing ----------

func _draw() -> void:
	var W := size.x
	var H := size.y
	_hits.clear()
	_xf = Transform2D.IDENTITY
	var cv = browser.cover_for(str(_heads[-1].dir)) if browser and not _heads.is_empty() else null
	_cover = cv
	_cc = Browser.level_color(float(_heads[-1].get("level", 7))) if not _heads.is_empty() else Browser.level_color(7.0)
	_pal = cv[3] if cv else [[_cc, 1.0]]
	if _memo.get("w") != W:
		_memo.clear()
		_memo["w"] = W
	draw_rect(Rect2(0, 0, W, H), _ink)
	_draw_wall(W, H)
	_draw_header(W)
	var x := MARGIN
	var hints := [["← →", "Finding"], ["↑↓", "Row"], ["1-4", "View"], ["Tab", "Scope"], ["W", "Runs"], ["G", "What counts"]]
	if not _target().is_empty():
		hints.append(["Space", "Practise this spot"])
	hints.append(["Esc", "Back"])
	for hint in hints:
		x = UI.keycap(self, hint[0], hint[1], x, H - 16.0, Color(_paper, 0.85), Color(_grey, 0.9))
	var r := _r()
	if r.is_empty():
		_draw_note(W, H, "Reading…", "Reading your runs.")
		return
	if r.notes == 0:
		_draw_note(W, H, "No notes yet", "No note-by-note runs here yet. Every run you finish from now on is recorded note by note. Try All songs (Tab), or play one.")
		return
	var left_w := roundf(W * 0.44)
	var sheet_h := H - SHEET_TOP - FOOT
	var rx := MARGIN + left_w + 28.0
	var cards: bool = r.findings.size() > 1
	_draw_printout(r, _print_box(W, H, cards))
	_draw_cards(r, Rect2(rx, SHEET_TOP + sheet_h - CARD_H, W - MARGIN - rx, CARD_H))
	_draw_hero(r, Rect2(MARGIN, SHEET_TOP, left_w, sheet_h))


## the printout's sheet: the wall's right column, under the tabs, above the cards
func _print_box(W: float, H: float, cards: bool) -> Rect2:
	var left_w := roundf(W * 0.44)
	var sheet_h := H - SHEET_TOP - FOOT
	var rx := MARGIN + left_w + 28.0
	var print_top := SHEET_TOP + 42.0
	var print_h := sheet_h - 42.0 - ((CARD_H + 24.0) if cards else 0.0)
	return Rect2(rx, print_top, W - MARGIN - rx, print_h)


## the wall: two slanted fields of the cover's dots, one down from the top edge and one up from the foot
func _draw_wall(W: float, H: float) -> void:
	var a: Color = _pal[0][0]
	var b: Color = _pal[1][0] if _pal.size() > 1 else a
	UI.halftone_in(self, UI.slant_pts(W * 0.5, W + 90.0, 0.0, 70.0), 16.0, 7.0, Vector3(0.95, 0.0, -0.95 / 70.0), Color(a, 0.55))
	var y0 := H - 84.0
	UI.halftone_in(self, UI.slant_pts(W * 0.74, W + 90.0, y0, H), 16.0, 7.0, Vector3(-y0 * 0.95 / 84.0, 0.0, 0.95 / 84.0), Color(b, 0.5))


func _draw_header(W: float) -> void:
	var x := MARGIN
	var cv = _cover
	if cv:
		var cp := UI.cut_panel_pts(Rect2(x, 14.0, 78.0, 52.0))
		UI.cover_poly(self, cp, Rect2(x, 14.0 - 12.0, 78.0, 78.0), cv[0])
		x += 78.0 + 20.0
	UI.icon(self, "diagnose", Vector2(x + 9.0, 29.0), 18.0, _paper)
	UI.text(self, "DIAGNOSE", Vector2(x + 28.0, 35.0), UI.SMALL, _paper, UI.CAPS)
	var rx := W - MARGIN
	rx = _seg(rx, 20.0, ["Last 30", "Last 100", "All"], window_i, "window") - 14.0
	rx = _seg(rx, 20.0, SCOPES, scope, "scope") - 14.0
	rx = _seg(rx, 20.0, ["Misses", "Not GOOD"], kind_i, "kind") - 14.0
	rx = _seg(rx, 20.0, [layout], -1, "layout")
	UI.text(self, UI.fit(_header_text(W), _header_room(W, x), UI.LABEL, UI.CAPS), Vector2(x + 2.0, 58.0), UI.LABEL, _grey, UI.CAPS)


## the line under the title: what is in view, and how many runs it reads
func _header_text(_W: float) -> String:
	var what := "ALL SONGS"
	if scope < 2 and not _heads.is_empty():
		what = ("%s  ·  %s" % [_heads[-1].title, _heads[-1].course]).to_upper()
	if scope == 0 and not _heads.is_empty():
		what = "%s  ·  %s" % [UI.stamp(float(_heads[-1].t), true).to_upper(), what]
	var runs := "%d RUN%s" % [_heads.size(), "" if _heads.size() == 1 else "S"]
	return "%s   ·   %s" % [what, runs]


## how wide that line may be: it stops short of the wall's top halftone, so it never runs over the dots
## (on a narrow window there is no such room, and it uses the wall's edge as before)
func _header_room(W: float, x: float) -> float:
	var room := (W * 0.5 - UI.SLANT * 70.0 - 10.0) - x - 2.0
	return room if room >= 160.0 else W - MARGIN - x


## a sheet alone on the wall: a title on its slab, a few lines under it (no result yet, or no notes)
func _draw_note(W: float, H: float, title: String, body: String) -> void:
	var sz := Vector2(560.0, 320.0)
	_sheet(Vector2(W / 2.0, H / 2.0 + 8.0), sz, HERO_ROT, _stock)
	var slab := UI.slant_pts(SLAB_X0, sz.x - 16.0, 0.0, 150.0)
	UI.fill(self, slab, _cc)
	UI.halftone_in(self, slab, 14.0, 6.2, Vector3(-0.9, 2.2 / sz.x, -0.5 / 150.0), Palette.ink_tinted(_cc))
	UI.text(self, UI.fit(title, 420.0, UI.TITLE, UI.BOLD), Vector2(SLAB_X0 - UI.SLANT * 100.0 + 24.0, 100.0), UI.TITLE, _ink, UI.BOLD)
	var y := 196.0
	for line in UI.wrap(body, sz.x - 60.0, UI.SMALL):
		UI.text(self, line, Vector2(30.0, y), UI.SMALL, Color(_ink, 0.8))
		y += 20.0
	_sheet_end()


# ---------- the hero: the finding in view ----------

## The figure a finding is stamped with, and the title to print under it: [big text, caption, short title].
## When the figure is lifted out of the title, the title comes back without it ("of first misses: wrong
## colour"), so the hero never says its number twice; a figure taken from somewhere else keeps the title.
func _figure(f: Dictionary, i: int) -> Array:
	var t: String = f.title
	if f.has("place"):
		return ["+%.0f" % f.place.excess, "EXTRA " + ("MISSES" if kind_i == 0 else "NON-GOOD"), t.replace("%.0f " % f.place.excess, "")]
	var head := t.get_slice("%", 0)
	if t.contains("%") and head.is_valid_float():
		return [head + "%", "", t.substr(head.length() + 2)]
	if t.begins_with("One mistake becomes "):
		return ["×" + t.trim_prefix("One mistake becomes "), "MISSES PER MISTAKE", "One mistake takes others with it"]
	if t.begins_with("Speed wall at "):
		return [t.trim_prefix("Speed wall at ").trim_suffix(" notes/s"), "NOTES / SECOND", "Speed wall"]
	var ms := t.find(" ms later")
	if ms > 0:
		var whole := t.get_slice(": ", 0) if t.contains(": ") else t
		return [t.left(ms).split(" ")[-1] + " ms", "LATER", whole]
	var why: String = f.why
	var pc := why.find("%")
	if pc > 0:
		var s := pc
		while s > 0 and (why[s - 1].is_valid_int() or why[s - 1] == "."):
			s -= 1
		if s < pc:
			return [why.substr(s, pc - s + 1), "", ""]
	return ["#%d" % (i + 1), "", ""]


## the hero's text and sizes, worked out once per result and sheet: {fig, cap, fig_size, title, title_size, title_lines,
## why_lines, fix_lines, slab_h}. The figure gives way (down to 96 px) when the words under the slab need the room.
func _hero_layout(r: Dictionary, w: float, sh: float) -> Dictionary:
	var tw := (w - 16.0 - SLAB_X0) - 52.0
	var out := {}
	if r.findings.is_empty():
		var few: bool = r.notes < Diagnosis.MIN_NOTES
		out = {"fig": UI.grouped(r.notes), "cap": ("OF %d NOTES NEEDED" % Diagnosis.MIN_NOTES) if few else "NOTES READ",
			"title": "Too few notes to say" if few else "Nothing stands out from chance yet",
			"why": "Patterns on the right are ranked anyway, marked by how sure the numbers are.", "fix": "Try All songs (Tab), or play more." if few else ""}
	else:
		var f: Dictionary = r.findings[clampi(finding, 0, r.findings.size() - 1)]
		var fg := _figure(f, finding)
		out = {"fig": fg[0], "cap": fg[1], "title": fg[2] if fg[2] != "" else f.title, "why": f.why, "fix": f.fix}
	out.merge(_fit_title(out.title, tw))
	out.why_lines = UI.wrap(out.why, w - 2.0 * HERO_PAD, UI.SMALL)
	out.fix_lines = UI.wrap(out.fix, w - 2.0 * HERO_PAD, UI.SMALL, UI.BOLD)
	var ts: int = out.title_size
	var nl: int = out.title_lines.size()
	var fs := UI.HERO
	var fw := UI.tw(out.fig, fs, UI.NUM)
	var room := w - 16.0 - 26.0 - (SLAB_X0 - UI.SLANT * 110.0 + 26.0)
	if fw > room:
		fs = int(fs * room / fw)
	var limit := sh - (UI.POSTER_RIM + BAND_H + UI.BAND_LEAD + 8.0)
	var words: int = out.why_lines.size() + out.fix_lines.size()
	var slab_h := 48.0 + 0.7 * fs + 18.0 + 0.78 * ts + (nl - 1) * (ts + 6.0) + 24.0
	while fs > 96 and slab_h + 47.0 + 19.0 * words > limit:
		fs -= 16
		slab_h = 48.0 + 0.7 * fs + 18.0 + 0.78 * ts + (nl - 1) * (ts + 6.0) + 24.0
	out.fig_size = fs
	out.slab_h = roundf(slab_h)
	return out


## The largest title size that fits: one line if it can, else two lines of even length (a greedy wrap
## can leave a single word on the last line); else 32 in three, the last one cut.
func _fit_title(s: String, w: float) -> Dictionary:
	for sz in [UI.TITLE, 44, 38]:
		if UI.tw(s, sz, UI.BOLD) <= w:
			return {"title_size": sz, "title_lines": [s]}
		var ls := _two_lines(s, w, sz)
		if not ls.is_empty():
			return {"title_size": sz, "title_lines": ls}
	var ls := UI.wrap(s, w, 32, UI.BOLD)
	if ls.size() > 3:
		ls = [ls[0], ls[1], " ".join(ls.slice(2))]
	return {"title_size": 32, "title_lines": ls.map(func(l): return UI.fit(l, w, 32, UI.BOLD))}


## a string as two lines whose longer line is as short as it can be, both within `w`: [] when it cannot
func _two_lines(s: String, w: float, sz: int) -> Array:
	var words := s.split(" ")
	if words.size() < 2:
		return []
	var best: Array = []
	var best_w := INF
	for i in range(1, words.size()):
		var a := " ".join(words.slice(0, i))
		var b := " ".join(words.slice(i))
		var wa := UI.tw(a, sz, UI.BOLD)
		var wb := UI.tw(b, sz, UI.BOLD)
		if wa <= w and wb <= w and maxf(wa, wb) < best_w:
			best_w = maxf(wa, wb)
			best = [a, b]
	return best


func _draw_hero(r: Dictionary, box: Rect2) -> void:
	var sw := box.size.x
	var sh := box.size.y
	_sheet(box.get_center(), box.size, HERO_ROT, _stock)
	var mx := HERO_PAD
	var lay: Dictionary = _cached("hero%d|%d|%d" % [finding, int(sw), int(sh)], func(): return _hero_layout(r, sw, sh))
	var slab_h: float = lay.slab_h
	var slab := UI.slant_pts(SLAB_X0, sw - 16.0, 0.0, slab_h)
	UI.fill(self, slab, _cc)
	# the dots live in the slab's top DOTS_H px, a shape that does not change with the text: baked once
	UI.halftone_in(self, UI.slant_pts(SLAB_X0, sw - 16.0, 0.0, DOTS_H), 14.0, 6.2, Vector3(-0.9, 2.2 / sw, -1.0 / 150.0), Palette.ink_tinted(_cc))
	var n: int = r.findings.size()
	var edge := func(y: float) -> float: return SLAB_X0 - UI.SLANT * y + 26.0  # text follows the slab's cut
	var tag := ("FINDING %d OF %d" % [finding + 1, n]) if n > 0 else "NOTHING YET"
	UI.text(self, tag, Vector2(edge.call(30.0), 30.0), UI.LABEL, Color(_ink, 0.75), UI.CAPS)
	# the figure, as big as the slab lets it be
	var fs: int = lay.fig_size
	var fw := UI.tw(lay.fig, fs, UI.NUM)
	var fx: float = edge.call(100.0)
	var fy := 48.0 + fs * 0.7
	UI.text(self, lay.fig, Vector2(fx, fy), fs, _ink, UI.NUM)
	if lay.cap != "":
		var cw := UI.tw(lay.cap, UI.LABEL, UI.CAPS)
		if fx + fw + 14.0 + cw < sw - 16.0 - UI.SLANT * 100.0 - 14.0:
			UI.text(self, lay.cap, Vector2(fx + fw + 14.0, fy), UI.LABEL, Color(_ink, 0.8), UI.CAPS)
		else:
			UI.text(self, "·  " + lay.cap, Vector2(edge.call(30.0) + UI.tw(tag, UI.LABEL, UI.CAPS) + 8.0, 30.0), UI.LABEL, Color(_ink, 0.75), UI.CAPS)
	# the finding
	var ts: int = lay.title_size
	var by := fy + 18.0 + ts * 0.78
	for line in lay.title_lines:
		UI.text(self, line, Vector2(edge.call(by - ts * 0.6), by), ts, _ink, UI.BOLD)
		by += ts + 6.0
	var bt := sh - UI.POSTER_RIM - BAND_H
	_hit(Rect2(0, 0, sw, bt), "finding", finding)
	# why it is so, and what to do, on the paper under the slab (all of it, unless the sheet is far too small)
	var y := slab_h + 30.0
	var limit := bt - UI.BAND_LEAD - 8.0
	var tw := sw - 2.0 * mx
	var why: Array = lay.why_lines
	var fix: Array = lay.fix_lines
	var rows := maxi(2, int((limit - y - 17.0) / 19.0))  # lines left over, the label and gaps taken off
	var fix_rows := mini(fix.size(), maxi(1, rows - why.size())) if not fix.is_empty() else 0
	var why_rows := mini(why.size(), maxi(1, rows - fix_rows))
	for k in why_rows:
		var line: String = why[k]
		if k == why_rows - 1 and why_rows < why.size():
			line = UI.fit(" ".join(why.slice(k)), tw, UI.SMALL)
		UI.text(self, line, Vector2(mx, y), UI.SMALL, Color(_ink, 0.8))
		y += 19.0
	y += 14.0
	if not fix.is_empty():
		UI.fill(self, UI.slab_pts(mx, y - 11.0, mx + 56.0, y + 3.0, 5.0), _cc)
		UI.text(self, "TO DO", Vector2(mx + 30.0, y), UI.LABEL, _ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
	y += 22.0
	for k in fix_rows:
		var line: String = fix[k]
		if k == fix_rows - 1 and fix_rows < fix.size():
			line = UI.fit(" ".join(fix.slice(k)), tw, UI.SMALL, UI.BOLD)
		UI.text(self, line, Vector2(mx, y), UI.SMALL, _ink, UI.BOLD)
		y += 19.0
	# the band: what the misses are
	UI.ink_band(self, Rect2(UI.POSTER_RIM, bt, sw - 2.0 * UI.POSTER_RIM, BAND_H), _ink)
	_draw_summary(r, mx, bt, sw - 2.0 * mx)
	_sheet_end()


## in the band, on ink: how many, and (for misses) what the first misses are, as one bar
func _draw_summary(r: Dictionary, x: float, y: float, w: float) -> void:
	if kind_i == 0:
		var big := UI.grouped(r.bad)
		UI.text(self, big, Vector2(x, y + 56.0), UI.TITLE, _paper, UI.NUM)
		var tx := x + UI.tw(big, UI.TITLE, UI.NUM) + 16.0
		UI.text(self, "misses in %s notes (%s)" % [UI.grouped(r.notes), _pct(float(r.bad) / maxi(1, r.notes))], Vector2(tx, y + 32.0), UI.SMALL, _paper)
		UI.text(self, "%d first misses, %d knock-ons" % [r.first, r.knock], Vector2(tx, y + 52.0), UI.LABEL, _grey)
		# the causes of the first misses, one bar
		var by := y + 64.0
		var cx := x
		var firsts: float = maxf(1.0, r.first)
		for c in Diagnosis.CAUSES:
			var cw: float = w * _e("cause" + c, r.causes[c] / firsts)
			if cw >= 1.0:
				draw_rect(Rect2(cx, by, maxf(1.0, cw - 2.0), 12.0), _cause_col(c))
			cx += cw
		var ly := by + 28.0
		var lx := x
		for c in Diagnosis.CAUSES:
			if r.causes[c] == 0:
				continue
			var label := "%s %d" % [CAUSE_WORD[c], r.causes[c]]
			var item := 12.0 + UI.tw(label, UI.LABEL) + 14.0
			if lx + item - 14.0 > x + w:
				lx = x
				ly += 15.0
			_swatch(lx, ly - 9.0, c, true)
			UI.text(self, label, Vector2(lx + 12.0, ly), UI.LABEL, _grey)
			lx += item
	else:
		var big := _pct(float(r.ok + r.bad) / maxi(1, r.notes))
		UI.text(self, big, Vector2(x, y + 56.0), UI.TITLE, _paper, UI.NUM)
		var tx := x + UI.tw(big, UI.TITLE, UI.NUM) + 16.0
		UI.text(self, UI.fit("of %s notes aren't GOOD" % UI.grouped(r.notes), x + w - tx, UI.SMALL), Vector2(tx, y + 32.0), UI.SMALL, _paper)
		UI.text(self, "%d OK, %d BAD" % [r.ok, r.bad], Vector2(tx, y + 52.0), UI.LABEL, _grey)
		UI.text(self, "85% GOOD IS THE BAR FOR MOVING UP", Vector2(x, y + 84.0), UI.LABEL, _grey, UI.CAPS)


# ---------- the other findings: cards pinned along the foot ----------

func _draw_cards(r: Dictionary, box: Rect2) -> void:
	var n: int = r.findings.size()
	if n <= 1:
		return
	var others: Array = []  # the findings after the one in view, round the ring
	for k in range(1, n):
		others.append((finding + k) % n)
	var gap := 16.0
	var cw := (box.size.x - gap * (CARD_SLOTS - 1)) / CARD_SLOTS
	for k in mini(CARD_SLOTS, others.size()):
		var i: int = others[k]
		var f: Dictionary = r.findings[i]
		var hot: bool = _hover == "finding:%d" % i
		var lift := _e("lift%d" % i, 1.0 if hot else 0.0) * 6.0
		var c := Vector2(box.position.x + k * (cw + gap) + cw / 2.0, box.position.y + CARD_H / 2.0 - lift)
		_sheet(c, Vector2(cw, CARD_H), CARD_ROTS[k], _paper if hot else _stock)
		var lines: Array = _cached("card%d|%d" % [i, int(cw)], func():
			var ls := UI.wrap(str(f.title), cw - 28.0, UI.SMALL, UI.BOLD)
			if ls.size() > 2:
				ls = [ls[0], " ".join(ls.slice(1))]
			return ls.map(func(l): return UI.fit(l, cw - 28.0, UI.SMALL, UI.BOLD)))
		UI.fill(self, UI.slab_pts(12.0, -9.0, 50.0, 12.0, 6.0), _pal[i % _pal.size()][0])
		UI.text(self, "%02d" % (i + 1), Vector2(34.0, 7.0), UI.LABEL, _ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		draw_circle(Vector2(cw - 14.0, 12.0), 4.0, _ink, true, -1, true)
		for l in lines.size():
			UI.text(self, lines[l], Vector2(14.0, 38.0 + l * 18.0), UI.SMALL, _ink, UI.BOLD)
		UI.text(self, "→ " + TABS[f.tab].to_upper(), Vector2(14.0, CARD_H - 10.0), UI.LABEL, _dim(), UI.CAPS)
		# the hit covers the card lifted as well as at rest: a hover that pulled it out from under the
		# pointer would flicker at the edge it just left
		_hit(Rect2(0.0, -9.0, cw, CARD_H + 9.0 + lift), "finding", i)
		_sheet_end()
	if others.size() > CARD_SLOTS:  # the rest are one click on this away (it brings the next one in), or ← →
		var more := "+%d more  ← →" % (others.size() - CARD_SLOTS)
		var mw := UI.tw(more, UI.LABEL, UI.CAPS)
		var hot: bool = _hover == "finding:%d" % others[CARD_SLOTS]
		UI.text(self, more, Vector2(box.end.x, box.position.y - 10.0), UI.LABEL, _paper if hot else _grey, UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		_hit(Rect2(box.end.x - mw - 8.0, box.position.y - 24.0, mw + 16.0, 22.0), "finding", others[CARD_SLOTS])


# ---------- the printout: the four views ----------

func _draw_printout(r: Dictionary, box: Rect2) -> void:
	_sheet(box.get_center(), box.size, PRINT_ROT, _stock)
	var p := Rect2(Vector2.ZERO, box.size)
	# the tabs stand above the top edge, the chosen one the paper's own colour
	var x := 14.0
	for i in TABS.size():
		var w := UI.tw(TABS[i], UI.SMALL) + 44.0
		var on: bool = i == tab
		var hot: bool = _hover == "tab:%d" % i
		UI.fill(self, UI.slab_pts(x, -30.0, x + w, 1.0, 8.0), _stock if on else (_plate.lightened(0.14) if hot else _plate))
		if on:
			UI.fill(self, UI.slab_pts(x + 3.0, -30.0, x + w - 3.0, -26.0, 0.7), _cc)
		UI.text(self, str(i + 1), Vector2(x + 10.0, -9.0), UI.LABEL, Color(_ink, 0.6) if on else _grey, UI.CAPS)
		UI.text(self, TABS[i], Vector2(x + 26.0, -9.0), UI.SMALL, _ink if on else (_paper if hot else _grey))
		_hit(Rect2(x, -30.0, w + 8.0, 30.0), "tab", i)
		x += w + 6.0
	match tab:
		0: _draw_patterns(_r(), p)
		1: _draw_misses(_r(), p)
		2: _draw_speed(_r(), p)
		3: _draw_hands(_r(), p)
	# a strip of tape over the top edge, in the cover's colour
	var tape := Transform2D(-0.12, Vector2(box.size.x - 96.0, -5.0))
	var tape_pts := PackedVector2Array()
	for c in [Vector2(-40, -10), Vector2(40, -10), Vector2(40, 10), Vector2(-40, 10)]:
		tape_pts.append(tape * c)
	UI.fill(self, tape_pts, Color(_pal[0][0], 0.9))
	_sheet_end()


# ---- patterns

func _draw_patterns(r: Dictionary, p: Rect2) -> void:
	var x := p.position.x + 20.0
	var right := p.end.x - 20.0
	var list: Array = r.patterns
	if list.is_empty():
		UI.text(self, "No pattern has come up often enough yet.", p.get_center(), UI.SMALL, _dim(), UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var cols := [right - 318.0, right - 205.0, right - 110.0, right]  # the right edges: wrong, at this speed, extra, sure
	var y := p.position.y + 26.0
	_label("PATTERN", x, y)
	_label("WRONG", cols[0], y, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_RIGHT)
	_label("AT THIS SPEED", cols[1], y, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_RIGHT)
	_label("EXTRA", cols[2], y, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_RIGHT)
	_label("SURE?", cols[3], y, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_RIGHT)
	y += 10.0
	var detail_h := 150.0
	var rh := 31.0
	var rows := int((p.size.y - 36.0 - detail_h) / rh)
	var sel: int = clampi(_sel.Patterns, 0, list.size() - 1)
	_sel.Patterns = sel
	var first := clampi(sel - rows / 2, 0, maxi(0, list.size() - rows))
	for i in range(first, mini(first + rows, list.size())):
		var q: Dictionary = list[i]
		var rect := Rect2(p.position.x + 10.0, y + (i - first) * rh, p.size.x - 20.0, rh - 3.0)
		_hit(rect, "pattern", i)
		var on: bool = i == sel
		if on:
			UI.fill(self, UI.slab_pts(rect.position.x, rect.position.y, rect.end.x - 8.0, rect.end.y, 8.0), _ink)
			draw_rect(Rect2(rect.position.x, rect.end.y - 3.0, rect.size.x - 8.0, 3.0), _cc)
		elif _hover == "pattern:%d" % i:
			UI.fill(self, UI.slab_pts(rect.position.x, rect.position.y, rect.end.x - 8.0, rect.end.y, 8.0), Color(_ink, 0.07))
		var tc := _paper if on else _ink
		var dc := _grey if on else _dim()
		var ty := rect.position.y + 20.0
		var cx := x
		if q.stream:
			UI.text(self, "…", Vector2(cx, ty - 1.0), UI.SMALL, dc)
			cx += 14.0
		cx = _chips(cx, rect.get_center().y, q.shape, 7.0)
		UI.text(self, "%s%s" % [q.cls, "  stream" if q.stream else ""], Vector2(cx + 8.0, ty - 2.0), UI.LABEL, dc)
		UI.text(self, _pct(float(q.k) / q.n), Vector2(cols[0], ty), UI.SMALL, tc, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		UI.text(self, _pct(q.e / q.n), Vector2(cols[1], ty), UI.SMALL, dc, UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		var big: bool = q.excess >= 2.0
		var ex := "%+.0f" % q.excess
		if big and not on:  # the extra misses are the number to look at: the course colour behind it
			var ew := UI.tw(ex, UI.SMALL, UI.NUM)
			UI.fill(self, UI.slab_pts(cols[2] - ew - 7.0, ty - 15.0, cols[2] + 5.0, ty + 5.0, 5.0), _cc)
		UI.text(self, ex, Vector2(cols[2], ty), UI.SMALL, _cc if (big and on) else (_ink if big else dc), UI.NUM, HORIZONTAL_ALIGNMENT_RIGHT)
		_evidence(q.evidence, cols[3], ty, on)
	# the selected pattern
	var q: Dictionary = list[sel]
	var dy := p.end.y - detail_h
	draw_line(Vector2(p.position.x + 10.0, dy), Vector2(p.end.x - 10.0, dy), Color(_ink, 0.2), 1.0)
	var top := 1
	for v in q.pos_k:
		top = maxi(top, v)
	var heat: Array = q.pos_k.map(func(v): return float(v) / top)
	var cy := dy + 66.0
	_label("WHICH NOTE", x, dy + 20.0)
	var nx := _chips(x, cy, q.shape, 12.0, 1.0, heat, 28.0)
	for i in q.pos_k.size():
		UI.text(self, str(q.pos_k[i]), Vector2(x + 12.0 + i * 28.0, cy + 30.0), UI.LABEL, _ink if q.pos_k[i] > 0 else _dim(), UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
	var dx := maxf(nx + 20.0, x + 170.0)
	if r.alt:
		_label("STARTING HAND", dx, dy + 20.0)
	for i in (2 if r.alt else 0):
		var h: String = ["L", "R"][i]
		var s: Array = q.start[h]
		var rate = "%s of %d" % [_pct(float(s[0]) / s[1]) if s[1] > 0 else "–", s[1]]
		UI.text(self, h, Vector2(dx, dy + 40.0 + i * 18.0), UI.LABEL, _dim())
		UI.text(self, rate, Vector2(dx + 16.0, dy + 40.0 + i * 18.0), UI.LABEL, _ink)
	UI.text(self, "%.1f notes/s" % q.nps.m, Vector2(dx, dy + 82.0), UI.LABEL, _dim())
	UI.text(self, "seen %d× in %d song%s" % [q.seen.size(), q.songs.size(), "" if q.songs.size() == 1 else "s"], Vector2(dx, dy + 98.0), UI.LABEL, _dim())
	var cx := dx + 128.0
	_label("WHAT HAPPENED", cx, dy + 20.0)
	var ly := dy + 40.0
	var causes: Array = q.causes.keys()
	causes.sort_custom(func(a, b): return q.causes[a] > q.causes[b])
	if causes.is_empty():
		UI.text(self, "no misses" if kind_i == 0 else "OK hits only", Vector2(cx, ly), UI.LABEL, _dim())
	for c in causes.slice(0, 3):
		_swatch(cx, ly - 9.0, c)
		UI.text(self, "%s  %d" % [Diagnosis.CAUSE_NAMES[c], q.causes[c]], Vector2(cx + 14.0, ly), UI.LABEL, _ink)
		ly += 16.0
	var w := Diagnosis.worst_place(q)
	if not w.is_empty():
		var h: Dictionary = _heads[w.run]
		_practise_button(x, dy + 112.0, right, "Practise m%d–%d of %s" % [w.m, w.m + 1, h.title])


## how sure the numbers are, as a small tag
func _evidence(key: String, right: float, ty: float, on: bool) -> void:
	var word: String = EVID[key]
	var w := UI.tw(word, UI.LABEL, UI.CAPS) + 14.0
	match key:
		"strong":
			UI.fill(self, UI.slab_pts(right - w, ty - 14.0, right, ty + 4.0, 5.0), _paper if on else _ink)
			UI.text(self, word, Vector2(right - w / 2.0 + 2.0, ty - 1.0), UI.LABEL, _ink if on else _paper, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		"maybe":
			UI.fill(self, UI.slab_pts(right - w, ty - 14.0, right, ty + 4.0, 5.0), _cc)
			UI.text(self, word, Vector2(right - w / 2.0 + 2.0, ty - 1.0), UI.LABEL, _ink, UI.CAPS, HORIZONTAL_ALIGNMENT_CENTER)
		_:
			UI.text(self, word, Vector2(right, ty - 1.0), UI.LABEL, _grey if on else Color(_ink, 0.45), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)


# ---- misses: one at a time

func _draw_misses(r: Dictionary, p: Rect2) -> void:
	var x := p.position.x + 20.0
	var right := p.end.x - 20.0
	if r.clusters.is_empty():
		UI.text(self, "No misses here. Nothing to look at.", p.get_center(), UI.SMALL, _dim(), UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		return
	_sel.Misses = clampi(_sel.Misses, 0, r.clusters.size() - 1)
	var c: Dictionary = r.clusters[_sel.Misses]
	var notes: Array = r.by_run[c.run]
	var h: Dictionary = _heads[c.run]
	var a: Dictionary = notes[c.i]
	UI.text(self, UI.fit(str(h.title), right - x - 190.0, UI.SMALL, UI.BOLD), Vector2(x, p.position.y + 28.0), UI.SMALL, _ink, UI.BOLD)
	var clusters_here := 0
	var idx := 0
	for i in r.clusters.size():
		if r.clusters[i].run == c.run:
			clusters_here += 1
			if i < _sel.Misses:
				idx += 1
	UI.text(self, "%s  ·  MISS %d OF %d" % [UI.stamp(float(h.t)).to_upper(), idx + 1, clusters_here], Vector2(right, p.position.y + 27.0), UI.LABEL, _dim(), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
	# the run as a strip, a tick per first miss
	var sy := p.position.y + 40.0
	var t0: float = notes[0].t
	var t1: float = maxf(notes[-1].t, t0 + 1.0)
	var sw := right - x
	draw_rect(Rect2(x, sy, sw, 16.0), _ink)
	for i in r.clusters.size():
		var q: Dictionary = r.clusters[i]
		if q.run != c.run:
			continue
		var mx: float = x + (r.by_run[q.run][q.i].t - t0) / (t1 - t0) * sw
		draw_rect(Rect2(mx - 1.5, sy, 3.0, 16.0), _cause_col(q.cause))
		_hit(Rect2(mx - 5.0, sy - 2.0, 10.0, 20.0), "miss", i)
	var sx: float = x + (a.t - t0) / (t1 - t0) * sw
	draw_rect(Rect2(sx - 3.0, sy - 3.0, 6.0, 22.0), _paper, false, 1.5)
	# the notes around it, spaced as they are in time
	var lane := Rect2(p.position.x + 10.0, sy + 30.0, p.size.x - 30.0, 90.0)
	UI.fill(self, UI.slab_pts(lane.position.x, lane.position.y, lane.end.x, lane.end.y, 14.0), Color(_ink, 0.94))
	var cy := lane.position.y + 34.0
	var cx := lane.position.x + lane.size.x * 0.4
	var scale := 0.42  # px per chart ms
	draw_line(Vector2(cx, lane.position.y), Vector2(cx, lane.end.y), Color(_paper, 0.2), 1.0)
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
			var ring: Color = _paper if i == c.i else Color(_paper, 0.6)
			draw_arc(Vector2(nx, cy), rad + 3.0, 0.0, TAU, 28, ring, 2.5 if i == c.i else 1.5, true)
		var press: String = n.hand if n.hand != "" else "–"
		var pc: Color = _grey if n.grade != "b" else _paper
		if n.slip:
			pc = Hud.SLIP_COL
		UI.text(self, press, Vector2(nx, cy + 36.0), UI.LABEL, pc, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		if n.pc != "" and n.pc != n.c:  # pressed the other colour: a small dot of it
			draw_circle(Vector2(nx, cy + 44.0), 3.5, Player.C_DON if n.pc == "d" else Player.C_KA, true, -1, true)
	UI.text(self, "HANDS", Vector2(lane.position.x + 20.0, cy + 36.0), UI.LABEL, Color(_grey, 0.8), UI.CAPS)
	# what happened, in words
	var y := lane.end.y + 26.0
	var lines := _explain(r, c, a, h, notes)
	UI.text(self, lines.title, Vector2(x, y), UI.SMALL, _ink, UI.BOLD)
	y += 20.0
	for line in UI.wrap(lines.detail, right - x, UI.SMALL):
		UI.text(self, line, Vector2(x, y), UI.SMALL, Color(_ink, 0.75))
		y += 19.0
	# the numbers
	y += 6.0
	var tw := (right - x) / 4.0
	var facts: Array = lines.facts
	for i in facts.size():
		var fx := x + i * tw
		if i > 0:
			draw_line(Vector2(fx - 10.0, y - 4.0), Vector2(fx - 4.0, y + 40.0), Color(_ink, 0.2), 1.0)
		UI.text(self, UI.fit(facts[i][0], tw - 16.0, UI.SMALL, UI.NUM), Vector2(fx, y + 14.0), UI.SMALL, _ink, UI.NUM)
		var fl := UI.wrap(facts[i][1], tw - 16.0, UI.LABEL, UI.CAPS)
		for k in mini(fl.size(), 2):
			UI.text(self, UI.fit(fl[k], tw - 16.0, UI.LABEL, UI.CAPS), Vector2(fx, y + 30.0 + k * 14.0), UI.LABEL, _dim(), UI.CAPS)
	y += 62.0
	# every first miss of this run
	draw_line(Vector2(x - 10.0, y - 6.0), Vector2(right + 10.0, y - 6.0), Color(_ink, 0.2), 1.0)
	var bottom := p.end.y - 48.0
	var rh := 22.0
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
		var rect := Rect2(x - 10.0, y + (k - first) * rh, right - x + 20.0, rh - 2.0)
		_hit(rect, "miss", ci)
		var on: bool = ci == _sel.Misses
		if on:
			UI.fill(self, UI.slab_pts(rect.position.x, rect.position.y, rect.end.x - 6.0, rect.end.y, 6.0), _ink)
		elif _hover == "miss:%d" % ci:
			UI.fill(self, UI.slab_pts(rect.position.x, rect.position.y, rect.end.x - 6.0, rect.end.y, 6.0), Color(_ink, 0.07))
		var ty := rect.position.y + 15.0
		_swatch(x, ty - 9.0, q.cause, on)
		UI.text(self, "M%d" % q.m, Vector2(x + 16.0, ty), UI.LABEL, _paper if on else _ink)
		UI.text(self, Diagnosis.CAUSE_NAMES[q.cause], Vector2(x + 62.0, ty), UI.LABEL, _grey if on else _dim())
		UI.text(self, "%.1f notes/s" % n.nps, Vector2(right - 90.0, ty), UI.LABEL, _grey if on else _dim(), UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
		UI.text(self, "+%d after" % (q.count - 1) if q.count > 1 else "", Vector2(right - 4.0, ty), UI.LABEL, _paper if on else _ink, UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
	_practise_button(x, p.end.y - 42.0, right, "Practise m%d–%d" % [a.m, a.m + 1])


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
	var pat := _burst_text(a)
	return {"title": title, "detail": detail, "facts": [
		["%.1f" % a.nps, "NOTES / SECOND"],
		[_pct(band.rate), "YOUR %s AT THIS SPEED" % ("MISS RATE" if kind_i == 0 else "RATE")],
		["%+.0f ms" % a.dt if not is_nan(a.dt) else "–", "PRESS TIMING"],
		[pat, "BURST, WHICH NOTE"],
	]}


## the burst a miss sits in, as the Patterns view names it: the shape and which note of it. A stream is
## shown by the four notes the Patterns view counts it in, so the fact stays one short word.
func _burst_text(a: Dictionary) -> String:
	if a.b < 0:
		return "–"
	var shape: String = a.shape
	var lead := ""
	if a.blen > Diagnosis.MAX_SHAPE:
		shape = a.shape.substr(maxi(0, a.pos - 3), mini(a.pos, 3) + 1)
		lead = "…"
	return lead + Diagnosis.shape_text(shape).replace(" ", "") + (" n%d" % (a.pos + 1))


# ---- speed

func _draw_speed(r: Dictionary, p: Rect2) -> void:
	var x := p.position.x + 58.0
	var w := p.size.x - 58.0 - 24.0
	var bands: Array = r.bands
	var top := 0.02
	for b in bands:
		if b.n >= 20:
			top = maxf(top, b.rate)
	var nb := bands.size()
	var bw := w / nb
	var y0 := p.position.y + 44.0
	var h1 := 150.0
	UI.text(self, "How often notes go wrong, by speed", Vector2(p.position.x + 20.0, p.position.y + 28.0), UI.SMALL, _ink, UI.BOLD)
	var base := y0 + h1
	draw_line(Vector2(x, base), Vector2(x + w, base), Color(_ink, 0.5), 1.0)
	var bx: float = base - h1 * clampf(r.base / top, 0.0, 1.0)
	draw_line(Vector2(x, bx), Vector2(x + w, bx), Color(_ink, 0.4), 1.0)
	UI.text(self, _pct(r.base), Vector2(x - 6.0, bx + 4.0), UI.LABEL, _dim(), UI.REG, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in nb:
		var b: Dictionary = bands[i]
		var rect_x := x + i * bw + 6.0
		var enough: bool = b.n >= 20
		var hh: float = h1 * clampf(_e("band%d" % i, b.rate if enough else 0.0) / top, 0.0, 1.0)
		if enough:
			UI.fill(self, UI.slab_pts(rect_x, base - hh, rect_x + bw - 12.0 - minf(hh * UI.SLANT, 10.0), base, minf(hh * UI.SLANT, 10.0)), _cc)
			UI.text(self, _pct(b.rate), Vector2(rect_x + (bw - 12.0) / 2.0, base - hh - 7.0), UI.SMALL, _ink, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		elif b.n > 0:
			UI.text(self, "few", Vector2(rect_x + (bw - 12.0) / 2.0, base - 6.0), UI.LABEL, _dim(), UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		UI.text(self, b.name, Vector2(rect_x + (bw - 12.0) / 2.0, base + 17.0), UI.SMALL, _ink, UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
		UI.text(self, "%s" % UI.grouped(b.n), Vector2(rect_x + (bw - 12.0) / 2.0, base + 32.0), UI.LABEL, _dim(), UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
	_label("NOTES / SECOND, AND HOW MANY NOTES", x, base + 50.0)
	# timing spread, its own chart on the same columns
	var y1 := base + 88.0
	UI.text(self, "How spread your timing is (ms, lower = steadier)", Vector2(p.position.x + 20.0, y1 - 8.0), UI.SMALL, _ink, UI.BOLD)
	var h2 := p.end.y - y1 - 40.0
	var sdtop := 10.0
	for b in bands:
		if b.t.n >= 20:
			sdtop = maxf(sdtop, Diagnosis.sd(b.t))
	var base2 := y1 + h2
	draw_line(Vector2(x, base2), Vector2(x + w, base2), Color(_ink, 0.5), 1.0)
	for i in nb:
		var b: Dictionary = bands[i]
		if b.t.n < 20:
			continue
		var s: float = Diagnosis.sd(b.t)
		var hh: float = h2 * clampf(_e("sd%d" % i, s) / sdtop, 0.0, 1.0)
		var rect_x := x + i * bw + 6.0
		draw_rect(Rect2(rect_x, base2 - hh, bw - 12.0, hh), Color(_ink, 0.55))
		UI.text(self, "±%.0f" % s, Vector2(rect_x + (bw - 12.0) / 2.0, base2 - hh - 6.0), UI.LABEL, _ink, UI.NUM, HORIZONTAL_ALIGNMENT_CENTER)
		UI.text(self, "%+.0f" % b.t.m, Vector2(rect_x + (bw - 12.0) / 2.0, base2 + 16.0), UI.LABEL, _dim(), UI.REG, HORIZONTAL_ALIGNMENT_CENTER)
	_label("AVERAGE", x - 46.0, base2 + 16.0)


# ---- hands

func _draw_hands(r: Dictionary, p: Rect2) -> void:
	var x := p.position.x + 20.0
	var w := p.size.x - 40.0
	var y := p.position.y + 14.0
	_label("EACH FINGER, AS ON THE DRUM  ·  THE TICK IS WHAT THE SPEED PREDICTS", x, y + 10.0)
	y += 20.0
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
	var tw := (w - 8.0 * (order.size() - 1)) / order.size()
	for i in order.size():
		var f: Dictionary = r.fingers[order[i][0]]
		var rect := Rect2(x + i * (tw + 8.0), y, tw, 92.0)
		UI.fill(self, UI.slab_pts(rect.position.x, rect.position.y, rect.end.x - 8.0, rect.end.y, 8.0), Color(_ink, 0.06))
		draw_circle(Vector2(rect.position.x + 20.0, rect.position.y + 17.0), 7.0, Player.C_KA if order[i][0].ends_with("k") else Player.C_DON, true, -1, true)
		UI.text(self, order[i][1], Vector2(rect.position.x + 33.0, rect.position.y + 22.0), UI.LABEL, _ink)
		UI.text(self, order[i][2], Vector2(rect.end.x - 18.0, rect.position.y + 22.0), UI.LABEL, _dim(), UI.CAPS, HORIZONTAL_ALIGNMENT_RIGHT)
		var rate = float(f.k) / f.n if f.n > 0 else 0.0
		UI.text(self, _pct(_e("fin" + order[i][0], rate)) if f.n > 0 else "–", Vector2(rect.position.x + 16.0, rect.position.y + 48.0), UI.SMALL, _ink, UI.NUM)
		UI.text(self, "expected %s" % _pct(f.e / f.n) if f.n > 0 else "", Vector2(rect.position.x + 16.0, rect.position.y + 66.0), UI.LABEL, _dim())
		UI.text(self, "%+.0f ms  ±%.0f" % [f.t.m, Diagnosis.sd(f.t)] if f.t.n > 0 else "", Vector2(rect.position.x + 16.0, rect.position.y + 83.0), UI.LABEL, _dim())
	y += 106.0
	var plan: Dictionary = _hands_plan(r, p)
	var rh: float = plan.rh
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
			y += rh
		y += 6.0
	_label("DEEP INTO A BURST (NOTE NUMBER)", x, y + 8.0)
	y += 14.0
	for i in r.depth.size():
		var d: Dictionary = r.depth[i]
		if d.n >= 10:
			_rate_row(x, y, w, "Note %s" % d.name, d.n, d.k, d.e, top, "d%d" % i)
			y += rh
	y += 4.0
	var clean: float = 100.0 * (r.checked - r.slips) / maxi(1, r.checked)
	var sb: Dictionary = r.timing.slip_by
	_label("ALTERNATION", x, plan.alt_y)
	var alt_text := "%.1f%% clean  ·  %d slips  ·  on a colour change %d of %d, same colour %d of %d" % [clean, r.slips, sb.change[0], sb.change[1], sb.same[0], sb.same[1]]
	var alt_s := alt_text if r.alt else "Not checked: on %s each colour has its own hand" % layout
	UI.text(self, UI.fit(alt_s, w - 100.0, UI.LABEL), Vector2(x + 100.0, plan.alt_y), UI.LABEL, _ink if r.alt else _dim())


## The Hands view's rows, worked out before they are drawn: {rh, depths, rows_y, alt_y}. The ALTERNATION
## line at the foot keeps clear of the last row and its margin under it, so the row height gives way for
## the rows that must fit above it (21 px, then tighter, down to 15).
func _hands_plan(r: Dictionary, p: Rect2) -> Dictionary:
	var depths := 0
	for d in r.depth:
		if d.n >= 10:
			depths += 1
	var rows := HANDS_SLICES + depths
	var rh := 21.0
	while rh > 15.0 and HANDS_LEAD + rows * rh + HANDS_TAIL > p.size.y:
		rh -= 1.0
	var rows_y := p.position.y + HANDS_LEAD + rows * rh
	return {"rh": rh, "depths": depths, "rows_y": rows_y, "alt_y": minf(rows_y + 10.0, p.end.y - 14.0)}
