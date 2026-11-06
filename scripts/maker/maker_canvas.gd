class_name MakerCanvas
extends Control
## The rows of the chart, stacked down the screen, scrolled by the wheel. A few MakerRow (the left
## end of a row) and MakerBody (the rest of it) controls are reused as rows scroll past (retained: a
## row is drawn again only when its data changes); the playhead, the cursor, the brush's ghost and the
## tap card are painted every frame on one MakerLayer over them.
##
## Zoom: every row spans the lane's full width whatever its bars add up to, and the zoom stretches
## every row along its time axis at once (ZOOMS, 1x .. 8x of what fits the screen), so rows get
## wider than the screen and all pan sideways together by one offset `pan_q`, in the reference
## scale `px_q` (the widest row's, and the head row's): at the same pan every row shows the same
## fraction of itself. Notes keep their size. Panning moves the bodies under a clip, it redraws
## nothing; zooming redraws each row once. The zoom keeps the reference column under the mouse
## where it was.
##
## Mouse: the cursor follows the mouse and shows the snapped position under it. The wheel scrolls
## rows, Shift+wheel pans, Ctrl+wheel steps the snap, Alt+wheel the zoom. A click on a row's ruler
## band seeks there, a drag on it pans. In the rows:
##   brush tool    left click places the brush (Shift: every note big); Shift+drag selects a range
##   roll / balloon  left drag from the start to the end of it (Shift: a big roll)
##   right click   deletes the note, roll or balloon under the cursor (a click cancels a drag)
## Blueprints: every use of one is a tinted band under its notes with a name tape at its start (a
## speech bubble "... name" where it carries on in the next row). A right click on a use asks the
## screen for its menu; a press on a selected stretch, or on a name tape, and a drag pulls it out
## (a carry: the screen runs it, the canvas shows the blueprint's ghost at the snapped place).
## A blueprint's notes are edited in BLUEPRINT mode, not here: the rows show its uses, never edit it.
## Under each row is its timing strip (MakerTime, MakerTimeline): the sections, the go-go band, the
## flags and the speed graph, edited by dragging, clicking and right clicking in place.
## Hold the middle button and drag anywhere over the rows (or the shelves beside them) to pan, as in
## an editor: the content follows the hand, rows up and down, the bars sideways when zoomed in.
## The canvas only says what was done (the signals); the screen turns it into a command on the
## chart. Everything else (keys, playing) is the screen's.

signal seek(t: float)  ## a click on a ruler band: audio seconds of the snapped position
signal snap_step(dir: int)  ## Ctrl+wheel: +1 finer, -1 coarser
signal zoom_step(dir: int, anchor_x: float)  ## Alt+wheel: +1 closer, -1 further, about this x
signal place(pos: Vector4i, big: bool)  ## a click with the brush: where, and Shift was held
signal span_done(tool: String, a: Vector4i, b: Vector4i, shift: bool)  ## a roll or balloon dragged
signal erase(note: Dictionary)  ## a right click on a note
signal selected(a: Vector4i, b: Vector4i)  ## a range dragged with Shift
signal use_menu(use: Dictionary, gpos: Vector2)  ## a right click on a use of a blueprint
signal pickup(kind: String, use: Dictionary)  ## a drag began on the selection ("selection") or a name tape ("use")
signal carry_move(gpos: Vector2, alt: bool)  ## the pointer moved while something is carried from here
signal carry_drop(gpos: Vector2, alt: bool)
signal carry_cancel
signal view_moved  ## a middle-button pan moved the rows (the strip at the bottom follows)
signal zoom_delta(factor: float, anchor_x: float)  ## TIMING's wheel: multiply the zoom, about this x
signal offset_drag(samples: int, phase: String)  ## bar 1 dragged: "begin", "move", "end" (offset in samples)
signal tempo_drag(pos: Vector4i, bpm: float, phase: String)  ## a beat line dragged: that span's BPM

const VIEW_ROW_H := 112.0 + MakerTimeline.H + MakerTimeline.GAP  ## about how tall a row (paper and timing strip) wants to be, px at TIMING's strip
const ZOOMS := [1.0, 1.5, 2.0, 3.0, 4.0, 6.0, 8.0]  ## the time axis stretched this many times
const MARGIN := 16.0  ## px of paper left of each row's first bar, so a note on the downbeat is whole
const DRAG_PX := 5.0  ## a Shift+press that moves further than this is a selection, not a click
const PAPER_H := 112.0  ## a row's lane and its ruler, without the strip under it
const LANE_MIN := 70.0  ## px a row's paper keeps: below it the canvas shows fewer rows instead (the
## preview drawer takes the bottom of the canvas at 720p, and two whole rows beat three 33 px ones)
const HEAD_SPAN := 32.0  ## quarter notes the head row reaches back before bar 1 (8 bars)
const HEAD_H := 66.0  ## the head row above row 1 in TIMING: the audio before bar 1, px
const LINE_GRAB := 5.0  ## px either side of a bar or beat line that a press takes as that line
const ZOOM_MAX := 400000.0  ## px per quarter note at the deepest zoom (~100 samples across the lane)
const ZOOM_STEP := 1.35  ## the wheel's factor per notch in TIMING (without limit)

var grid: MakerGrid
var mode := "timing"  ## the mode in hand (MakerModes): which parts the strip has, and how tall it is
## The head row above row 1: the "silence before the song" lane the TIMING waveform card adds, 0
## until that card lands. Everything that places a row goes through _row_y(); a card that sets
## this must also take it out of the point-to-place maths in hit() (MakerTime) and _update_cursor.
var head_h := 0.0
var snap := 4
var hero := Color.WHITE
var scroll := 0.0  ## the row at the top, a float
var scroll_target := 0.0
var hot_row := 0  ## the row the playhead is in
var playhead_t := 0.0
var cur_row := -1  ## the row under the mouse (-1: none) and the snapped place in it
var cur_col := 0.0  ## ... as quarter notes from the row's first bar
var cur_pos := TkcPos.NONE
var card: Dictionary = {}  ## the tap card to show: {count, bpm, text}, empty for none
var row_notes: Array = []  ## [row] -> the notes drawn in it (a roll in every row it touches)
var uses: Array = []  ## every use of a blueprint (MakerBp.uses)
var row_uses: Array = []  ## [row] -> the uses drawn in it (one in every row it touches)
var use_sel := {}  ## uses selected: {name, ats}, empty for none
var carry := {}  ## what is carried over the rows: {src, notes, tint, name, copy, why}, empty for none
var tapes: Array = []  ## [{rect, use}] the name tapes as last painted (canvas coordinates)
var time: MakerTime  ## the timing strips under the rows
var grab := {}  ## a middle-button pan in hand: {px, scroll, pan}, empty for none

var tool := "brush"  ## "brush", "roll" or "balloon": what a left press does
var wave: MakerWave  ## the TIMING waveform (the screen's): lanes and the head row
var suggest := {}  ## the SUGGEST helper's answer (bpm, offset_s) to draw faint: {} for none
var last_snap_ms := NAN  ## the last timing drag's snap (MakerSnap.ms_of): how far its hit was, ms
var brush: MakerBrush  ## the screen's brush, for the ghost
var hand: MakerHand  ## the screen's hand, for what is in the way and the selection
var shift := false  ## Shift is held (the ghost shows every note big)
var ghost_on := true  ## the screen turns the ghost off while something else (the radial) has the mouse
var notes_ok := true  ## the mode's brush, rolls and selection: off in SECTIONS and BLUEPRINT
var drag: Dictionary = {}  ## the drag in hand: {kind: "hold" | "span" | "select" | "ruler", a, b, px}
var zoom_i := 0
var zoom := 1.0
var px_q := 29.0  ## px per quarter note of the REFERENCE row (the widest, and the head row's):
## the pan and the zoom maths run in it. A row's own scale comes from row_px / row_px_s below.
var pan_q := 0.0  ## the column at the left edge, in the reference scale
var pan_target := 0.0

# the metrics every row reads
var view_rows := 5
var row_h := 112.0
var row_gap := 10.0
var rh := 102.0  ## a row's paper
var ruler_h := 22.0
var gutter := 112.0
var grid_w := 800.0
var pad_r := 16.0
var note_r := 13.0

var layer: MakerLayer
var view: Control  ## clips the rows' bodies at the gutter
var _rows: Array[MakerRow] = []
var _bodies: Array[MakerBody] = []
var _rev := -1
var _snap_shown := -1


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK  # a click here takes the keyboard from a field being typed in
	view = Control.new()
	view.clip_contents = true
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)
	layer = MakerLayer.new()
	layer.painter = _paint
	layer.clip_contents = true  # it paints in the canvas's coordinates but shows nothing over the gutters
	add_child(layer)
	time = MakerTime.new(self)


func _ready() -> void:
	resized.connect(relayout)
	mouse_exited.connect(func():
		cur_row = -1
		time.leave()
		layer.queue_redraw())


## the chart and its tables
func setup(g: MakerGrid) -> void:
	grid = g
	_rev = -1
	scroll = 0.0
	scroll_target = 0.0
	hot_row = 0
	cur_row = -1
	drag = {}
	grab = {}
	if time != null:
		time.cancel()
	use_sel = {}
	carry = {}
	pan_q = 0.0
	pan_target = 0.0
	relayout()


## The mode in hand (MakerModes): the strip's parts and height under each row, and whether the
## brush works here. The view (scroll, pan, zoom, snap) and the selection stay where they are: the
## same bars stay on screen, a mode only changes the lens on them. TIMING gets the head row.
func set_mode(m: String) -> void:
	if m == mode:
		return
	cancel_drag()
	mode = m
	notes_ok = MakerModes.notes_ok(m)
	head_h = HEAD_H if m == "timing" else 0.0
	if time != null:
		time.relayout()
	relayout()


## metrics from the size, and as many rows as the screen holds
func relayout() -> void:
	if size.x < 10.0 or size.y < 10.0:
		return
	var strip := MakerModes.strip_h(mode) + MakerTimeline.GAP
	head_h = HEAD_H if mode == "timing" else 0.0
	row_gap = 10.0
	# As many rows as the screen holds at a row's natural height, but never at the cost of a squashed
	# lane: the preview drawer takes the bottom of the canvas, and giving a row back its height (two
	# rows at 720p with V on) keeps the waveform readable and the row number whole, where five 33 px
	# papers read as a crack. Fewer rows on screen is the trade; the wheel still scrolls them all.
	var fit := maxf(size.y - head_h, 40.0)
	view_rows = maxi(1, int(round(fit / (PAPER_H + strip))))
	view_rows = mini(view_rows, maxi(1, int(floor(fit / (LANE_MIN + row_gap + strip)))))
	row_h = fit / float(view_rows)
	rh = row_h - row_gap - strip  ## the notes' paper: the mode's strip is under it
	ruler_h = 22.0
	note_r = clampf((rh - ruler_h) * 0.125, 8.0, 14.0)
	var lean := UI.SLANT * rh
	grid_w = size.x - gutter - MARGIN - pad_r - lean - 8.0
	view.position = Vector2(gutter, 0.0)
	view.size = Vector2(maxf(size.x - gutter, 1.0), size.y)
	layer.position = view.position
	layer.size = view.size
	var need := view_rows + 2
	while _rows.size() < need:
		var row := MakerRow.new()
		row.cv = self
		row.size = Vector2(gutter + lean + 6.0, row_h)
		_rows.append(row)
		add_child(row)
		var body := MakerBody.new()
		body.cv = self
		_bodies.append(body)
		view.add_child(body)
		move_child(layer, -1)
	while _rows.size() > need:
		_rows.pop_back().queue_free()
		_bodies.pop_back().queue_free()
	for row in _rows:
		row.size = Vector2(gutter + lean + 6.0, row_h)
	refresh(true)
	queue_redraw()  # the head row's gutter is the canvas's own face


## the scale: one screen is `fit_q` quarter notes at zoom 1, and `zoom` times fewer at zoom
func _set_scale() -> void:
	if grid == null:
		return
	px_q = grid_w / grid.fit_q * zoom
	pan_q = clampf(pan_q, _min_pan(), _max_pan())
	pan_target = clampf(pan_target, _min_pan(), _max_pan())


## quarter notes of the reference row (the widest) the rows show at a time
func view_q() -> float:
	return grid_w / px_q


func _max_pan() -> float:
	return maxf(_min_pan(), grid.fit_q - view_q())


## TIMING can scroll a row's worth left of bar 1: that is where the head row's audio (the song before
## bar 1) is drawn. The other modes stop at bar 1.
func _min_pan() -> float:
	return -HEAD_SPAN if head_h > 0.0 else 0.0


## The deepest zoom: about MakerWave.MIN_SAMPLES samples across the lane (the card's ~100 samples).
func zoom_max() -> float:
	if grid == null:
		return 1.0
	var bpm: float = maxf(float(grid.doc.tempos[0].bpm), 0.001)
	return clampf(grid.fit_q * 60.0 / bpm * float(grid.doc.rate) / MakerWave.MIN_SAMPLES, 1.0, ZOOM_MAX)


## the samples across the lane at the zoom in hand (the depth the panel names)
func sample_span() -> float:
	if grid == null:
		return 0.0
	return view_q() * 60.0 / maxf(float(grid.doc.tempos[0].bpm), 0.001) * float(grid.doc.rate)


func zoom_text() -> String:
	if is_equal_approx(zoom, 1.0):
		return "1×"
	if zoom < 10.0:
		return "%s×" % str(snappedf(zoom, 0.1))
	return "%s×" % UI.grouped(int(round(zoom)))


## The zoom (continuous: `zoom` is the multiplier of what fits the screen), keeping the column under
## screen x `anchor_x` where it is. True when it changed.
func set_zoom_f(z: float, anchor_x := -1.0) -> bool:
	if grid == null:
		return false
	z = clampf(z, 1.0, zoom_max())
	if is_equal_approx(z, zoom):
		return false
	var o := gutter + MARGIN
	var ax := clampf(anchor_x if anchor_x >= o else o + grid_w * 0.5, o, o + grid_w)
	var u := pan_q + (ax - o) / px_q
	zoom = z
	zoom_i = _ladder_i()
	px_q = grid_w / grid.fit_q * zoom
	pan_q = clampf(u - (ax - o) / px_q, _min_pan(), _max_pan())
	pan_target = pan_q
	for b in _bodies:
		b.queue_redraw()
	_place()
	_update_cursor(get_local_mouse_position())
	layer.queue_redraw()
	return true


## the ZOOMS stop nearest the zoom in hand (the ladder the NOTES panel shows)
func _ladder_i() -> int:
	var best := 0
	var bd := INF
	for i in ZOOMS.size():
		var d := absf(log(ZOOMS[i]) - log(zoom))
		if d < bd:
			bd = d
			best = i
	return best


## The zoom, one step of the ladder (an index of ZOOMS). True when it changed.
func set_zoom(i: int, anchor_x := -1.0) -> bool:
	i = clampi(i, 0, ZOOMS.size() - 1)
	return set_zoom_f(ZOOMS[i], anchor_x)


## the rows' left edge goes to column `v` (eased unless `instant`)
func set_pan(v: float, instant := false) -> void:
	if grid == null:
		return
	pan_target = clampf(v, _min_pan(), _max_pan())
	if instant:
		pan_q = pan_target
		_apply_pan()


func pan_by(dq: float) -> void:
	set_pan(pan_target + dq)


func _apply_pan() -> void:
	for b in _bodies:
		b.position.x = MARGIN - pan_q * px_q
	_update_cursor(get_local_mouse_position())
	layer.queue_redraw()


## pan so a column is on screen (with a margin), it lands a third in from the left when it must
func reveal_col(col: float) -> void:
	if grid == null or zoom_i == 0:
		return
	var m := view_q() * 0.1
	if col < pan_target + m or col > pan_target + view_q() - m:
		set_pan(col - view_q() * 0.3)


func reveal_pos(p: Vector4i) -> void:
	if grid != null:
		reveal_col(grid.col_of_pos(p, grid.row_of_bar(p.x)))


## after any change that rows draw from (the chart moved, the snap, a colour): bring the row
## data up to date and redraw the rows on screen. `force`: even if the chart has not moved.
func refresh(force := false) -> void:
	if grid == null:
		return
	var moved := grid.sync()
	if force or moved or grid.doc.revision != _rev:
		if time.drag.is_empty():
			time.hover = {}
		_rev = grid.doc.revision
		_gather_notes()
		_set_scale()
		scroll_target = clampf(scroll_target, 0.0, _max_scroll())
	_snap_shown = snap
	for row in _rows:
		row.queue_redraw()
	for b in _bodies:
		b.queue_redraw()
	_place()
	layer.queue_redraw()


## each row's notes: the chart's notes (patterns expanded) in every row they touch
func _gather_notes() -> void:
	row_notes.clear()
	for i in grid.nrows:
		row_notes.append([])
	for n in grid.doc.expanded():
		var a := grid.row_of_bar(n.pos.x)
		var b := grid.row_of_bar(n.end.x) if n.kind >= TkcCheck.KIND_ROLL else a
		for r in range(a, mini(b, grid.nrows - 1) + 1):
			row_notes[r].append(n)
	uses = MakerBp.uses(grid.doc)
	row_uses.clear()
	for i in grid.nrows:
		row_uses.append([])
	for u in uses:
		var ra := grid.row_of_bar(u.at.x)
		for r in range(ra, mini(grid.row_of_bar(u.z.x), grid.nrows - 1) + 1):
			row_uses[r].append(u)


func set_snap(n: int) -> void:
	if n != snap:
		snap = n
		for b in _bodies:
			b.queue_redraw()
		_update_cursor(get_local_mouse_position())
		layer.queue_redraw()


func set_hero(c: Color) -> void:
	hero = c
	for row in _rows:
		row.queue_redraw()
	for b in _bodies:
		b.queue_redraw()
	layer.queue_redraw()


## rows at their places for the current scroll; a row shows the number it is at
func _place() -> void:
	var first := floori(scroll)
	for i in _rows.size():
		var row := _rows[i]
		var body := _bodies[i]
		var r := first + i
		row.visible = r >= 0 and r < grid.nrows
		body.visible = row.visible
		var y := head_h + (float(r) - scroll) * row_h
		row.position = Vector2(0.0, y)
		row.show_row(r if row.visible else -1)
		if row.visible:
			var lean := UI.SLANT * rh
			body.size = Vector2(row_w(r) + pad_r + lean + 4.0, row_h)
		body.position = Vector2(MARGIN - pan_q * px_q, y)
		body.show_row(r if row.visible else -1)


## Once per frame: the scroll and the pan ease to their targets. True while one is still moving.
func step(delta: float) -> bool:
	if grid == null:
		return false
	var moving := false
	if not is_equal_approx(scroll, scroll_target):
		scroll = lerpf(scroll, scroll_target, 1.0 - exp(-delta * 16.0))
		if absf(scroll - scroll_target) < 0.002:
			scroll = scroll_target
		_place()
		moving = true
	if not is_equal_approx(pan_q, pan_target):
		pan_q = lerpf(pan_q, pan_target, 1.0 - exp(-delta * 16.0))
		if absf(pan_q - pan_target) * px_q < 0.3:
			pan_q = pan_target
		_apply_pan()
		moving = true
	if moving:
		_update_cursor(get_local_mouse_position())
		layer.queue_redraw()
	return moving


## the last row may sit at the second place from the top, no further: not a screen of wall
func _max_scroll() -> float:
	return maxf(0.0, float(grid.nrows - view_rows + 1))


## put a row at the top (clamped to the chart)
func scroll_to_row(r: float, instant := false) -> void:
	if grid == null:
		return
	scroll_target = clampf(r, 0.0, _max_scroll())
	if instant:
		scroll = scroll_target
		_place()
		layer.queue_redraw()


## the bar under the mouse, -1 when it is not over a row's paper
func hover_bar() -> int:
	if cur_row < 0:
		return -1
	return mini(cur_pos.x, grid.row_last_bar(cur_row))


## the playhead moved: it is drawn over the rows, and the row it is in is marked
func set_playhead(t: float) -> void:
	playhead_t = t
	if grid == null:
		return
	var r := int(grid.locate(t).x)
	if r != hot_row:
		hot_row = r
		for row in _rows:
			row.queue_redraw()
	layer.queue_redraw()


# ---------- where things are on the screen ----------

func _row_y(r: float) -> float:
	return head_h + (r - scroll) * row_h + row_gap * 0.5


## the y of the middle of a row's lane (where notes sit)
func row_cy(r: int) -> float:
	return _row_y(float(r)) + ruler_h + (rh - ruler_h) * 0.5


## The x (canvas coordinates) of bar 1 in the head row: its lane's right end, where column 0 sits.
## The head row is its own window: it shows a row's worth of bars before bar 1 whatever the rows' pan.
func head_right() -> float:
	return gutter + MARGIN + grid_w


## The scale: every row spans the lane's full width (grid_w at 1x, times the zoom), whatever its
## bars add up to — no dead area at a row's end. NOTES (and BLUEPRINT's uses, SECTIONS) stretch the
## row's musical length, so a beat is the same width along a row; TIMING stretches the row's TIME
## (the waveform's axis), so a tempo change inside a row bends the beat widths but the samples stay
## put. `px_q` stays the reference scale (the widest row's, and the head row's).

## the width of a row's body (px at the zoom in hand)
func row_w(r: int) -> float:
	return grid_w * zoom


## px per quarter note in row r (the musical modes: the row's bars over the lane)
func row_px(r: int) -> float:
	return row_w(r) / maxf(grid.row_span(r), 1e-6)


## the chart seconds row r's bars span (TIMING's scale)
func row_time(r: int) -> float:
	return grid.chart_s(grid.row_q0(r) + grid.row_span(r)) - grid.chart_s(grid.row_q0(r))


## px per chart second in row r (TIMING)
func row_px_s(r: int) -> float:
	return row_w(r) / maxf(row_time(r), 1e-9)


## body-local x of column `col` (quarter notes from row r's first bar)
func bx_of_col(col: float, r: int) -> float:
	if mode == "timing":
		return (grid.chart_s(grid.row_q0(r) + col) - grid.chart_s(grid.row_q0(r))) * row_px_s(r)
	return col * row_px(r)


## body-local x of a place q (quarter notes from bar 1) in row r
func bx_of_q(q: float, r: int) -> float:
	return bx_of_col(q - grid.row_q0(r), r)


## the column (quarter notes from the row's first bar) at body-local x in row r
func col_of_bx(x: float, r: int) -> float:
	if mode == "timing":
		var t := grid.chart_s(grid.row_q0(r)) + x / row_px_s(r)
		return grid.q_of_t(t + float(grid.doc.offset) / float(grid.doc.rate)) - grid.row_q0(r)
	return x / row_px(r)


## the x (canvas coordinates) of a column in row r at the current zoom and pan
func col_x(col: float, r: int) -> float:
	return gutter + MARGIN + bx_of_col(col, r) - pan_q * px_q


## the column at canvas x in row r (raw: it may sit outside the row)
func x_col(x: float, r: int) -> float:
	return col_of_bx(x - gutter - MARGIN + pan_q * px_q, r)


## the body-local x a canvas x is at in row r
func bx_at(x: float, r: int) -> float:
	return x - col_x(0.0, r)


## the canvas x of a body-local x in row r
func bx_x(x: float, r: int) -> float:
	return col_x(0.0, r) + x


## where a position is drawn (x, the y of its row's middle); NAN when it is not on screen
func xy_of(p: Vector4i) -> Vector2:
	var r := grid.row_of_bar(p.x)
	var y := row_cy(r)
	if y < -row_h or y > size.y + row_h:
		return Vector2(NAN, NAN)
	var x := col_x(grid.col_of_pos(p, r), r)
	if x < gutter - 40.0 or x > size.x + 40.0:
		return Vector2(NAN, NAN)
	return Vector2(x, y)


## the written or pattern note under a point (a hit within a few pixels, a roll or balloon
## anywhere along it), or null
func note_at_point(p: Vector2) -> Variant:
	_update_cursor(p)
	if cur_row < 0 or cur_row >= row_notes.size():
		return null
	var q0 := grid.row_q0(cur_row)
	var span := grid.row_span(cur_row)
	var tol := maxf(note_r * 1.5, 6.0)
	var best = null
	var best_d := INF
	for n in row_notes[cur_row]:
		var qs: float = grid.q_of_pos(n.pos)
		var x := col_x(qs - q0, cur_row)
		var d := INF
		if n.kind >= TkcCheck.KIND_ROLL:
			var qt: float = grid.q_of_pos(n.end)
			var xa := col_x(maxf(qs, q0) - q0, cur_row)
			var xb := col_x(minf(qt, q0 + span) - q0, cur_row)
			if p.x >= xa - 3.0 and p.x <= xb + 3.0:
				d = 0.0 if p.x >= xa and p.x <= xb else 3.0
		elif qs >= q0 - 1e-9 and qs < q0 + span - 1e-9:
			d = absf(p.x - x)
			if d > tol:
				d = INF
		if d < best_d:
			best_d = d
			best = n
	return best


# ---------- the mouse ----------

func _gui_input(event: InputEvent) -> void:
	if grid == null:
		return
	if event is InputEventMouseMotion:
		shift = event.shift_pressed
		if not grab.is_empty():
			return
		if time.motion(event.position, event):  # a key, a handle or a flag is being dragged
			return
		if drag.get("kind", "") == "carry":  # something is pulled out of here: the screen runs it
			carry_move.emit(event.global_position, event.alt_pressed)
			return
		_update_cursor(event.position)
		time.hovering(event.position)
		_drag_to(event.position, event.global_position, event.alt_pressed)
		layer.queue_redraw()
	elif event is InputEventMouseButton:
		shift = event.shift_pressed
		if event.pressed:
			_press(event)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_release(event)


func _press(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			var up: bool = event.button_index == MOUSE_BUTTON_WHEEL_UP
			if mode == "timing" and not event.shift_pressed and not event.ctrl_pressed:
				zoom_delta.emit(ZOOM_STEP if up else 1.0 / ZOOM_STEP, event.position.x)
			elif event.alt_pressed:
				zoom_step.emit(1 if up else -1, event.position.x)
			elif event.ctrl_pressed:
				snap_step.emit(1 if up else -1)
			elif event.shift_pressed:
				pan_by(view_q() * (-0.2 if up else 0.2))
			else:
				scroll_to_row(scroll_target + (-1.0 if up else 1.0))
			accept_event()
		MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT:  # a sideways wheel pans too
			pan_by(view_q() * (-0.2 if event.button_index == MOUSE_BUTTON_WHEEL_LEFT else 0.2))
			accept_event()
		MOUSE_BUTTON_LEFT:
			if drag.is_empty() and time.press(event.position, event.double_click):  # the timing strip under a row
				accept_event()
				layer.queue_redraw()
				return
			if drag.is_empty() and _head_press(event):
				return
			_update_cursor(event.position)
			if cur_row < 0:
				return
			if mode == "timing" and _line_press(event):  # bar 1's line, or a beat line: the offset and the BPM
				return
			if not notes_ok and not _in_ruler(event.position):  # SECTIONS and BLUEPRINT are not places to put notes
				return
			accept_event()
			var tape = _tape_at(event.position)
			if _in_ruler(event.position):  # a click seeks (when it is let go), a drag pans
				drag = {"kind": "ruler", "px": event.position, "pan0": pan_q, "t": grid.doc.time_of(cur_pos), "moved": false}
			elif tape != null:  # a name tape: a drag moves the use
				drag = {"kind": "tape", "px": event.position, "use": tape}
			elif tool != "brush":
				drag = {"kind": "span", "a": cur_pos, "b": cur_pos, "px": event.position}
			elif event.shift_pressed:
				drag = {"kind": "hold", "a": cur_pos, "b": cur_pos, "px": event.position}
			elif in_selection(cur_pos):  # a click places as always, a drag carries the selection
				drag = {"kind": "pick", "a": cur_pos, "px": event.position}
			elif event.shift_pressed:
				drag = {"kind": "hold", "a": cur_pos, "b": cur_pos, "px": event.position}
			else:
				place.emit(cur_pos, false)
			layer.queue_redraw()
		MOUSE_BUTTON_RIGHT:
			accept_event()
			if not drag.is_empty() or not time.drag.is_empty():
				cancel_drag()
				return
			if time.context(event.position, event.global_position):
				return
			if not notes_ok:
				return  # no notes to erase, no blueprint bands to ask about here
			var n = note_at_point(event.position)
			if n != null and not n.has("src"):  # a written note: the screen decides
				if n != null:
					erase.emit(n)
				return
			var u = use_at_point(event.position, n)
			if u != null:
				use_menu.emit(u, event.global_position)


## A press in the head row: bar 1's line (the offset) is taken, anywhere along the audio before it.
## True when it did.
func _head_press(event: InputEventMouseButton) -> bool:
	if head_h <= 0.0 or event.position.y > head_h or event.position.x < gutter:
		return false
	drag = {"kind": "bar1", "px": event.position, "off0": grid.doc.offset, "v": grid.doc.offset,
		"moved": false, "bx": head_right()}
	if wave != null:
		wave.hold_offset = grid.doc.offset  # the audio stays still while the line is dragged over it
	accept_event()
	layer.queue_redraw()
	return true


## A press on a bar or beat line in a row's lane (TIMING): bar 1's line drags the offset, a later
## line the BPM of that span. True when one was taken.
func _line_press(event: InputEventMouseButton) -> bool:
	if _in_ruler(event.position) or cur_row < 0:
		return false
	var q := grid.row_q0(cur_row) + x_col(event.position.x, cur_row)
	var line := _line_near(cur_row, q)
	if is_nan(line):
		return false
	if line <= 1e-6:  # bar 1 itself
		drag = {"kind": "bar1", "px": event.position, "off0": grid.doc.offset, "v": grid.doc.offset, "moved": false, "row": cur_row}
		if wave != null:
			wave.hold_offset = grid.doc.offset
	else:
		# the tempo line in force at that beat: the span that stretches. Its place and BPM are taken
		# as the drag began, so each move measures against the chart it started from (not against the
		# tempo the move before it set).
		var bi := 0
		var doc := grid.doc
		for i in doc.tempos.size():
			if grid.q_of_pos(doc.tempos[i].pos) <= line + 1e-9:
				bi = i
		var tpos: Vector4i = doc.tempos[bi].pos
		var qi := grid.q_of_pos(tpos)
		var off_s := float(doc.offset) / float(doc.rate)
		drag = {"kind": "beat", "px": event.position, "q": line, "row": cur_row, "moved": false,
			"tpos": tpos, "qi": qi, "bpm0": float(doc.tempos[bi].bpm),
			"cs0": grid.t_of_q(qi) - off_s, "off_s": off_s}
	accept_event()
	layer.queue_redraw()
	return true


## The bar or beat line nearest quarter note `q` in row `r`, within LINE_GRAB px of the row's own
## scale (the distance is measured in x, not quarters — a row's px per quarter is its own); NAN for
## none.
func _line_near(r: int, q: float) -> float:
	var best := NAN
	var bd := INF
	for bar in range(grid.row_first_bar(r), grid.row_last_bar(r) + 1):
		var bl := 4.0 / float(grid.bar_den[bar])
		for i in grid.beats(bar):
			var qb := grid.bar_q[bar] + float(i) * bl
			var d := absf(bx_of_q(qb, r) - bx_of_q(q, r))
			if d <= LINE_GRAB and d < bd:
				bd = d
				best = qb
	return best


## The bar 1 or beat line drag in hand, at screen point `p`. `alt`: no snapping. Both snap through
## worker-2's SNAP (MakerSnap: the audio's onsets, the chart's own rate), which also answers how far
## the hit it found is from the place the pointer named — the label the drag draws.
func _drag_timing(p: Vector2, alt: bool) -> void:
	drag.alt = alt
	if drag.get("kind", "") == "bar1":
		if not drag.moved:
			drag.moved = true
			offset_drag.emit(int(drag.v), "begin")
		drag.qx = p.x
		var col: float
		var s: float
		if drag.has("bx"):  # the head row: column 0 is its right end
			col = (p.x - float(drag.bx)) / px_q
			s = MakerWave.sample_at_q(grid, col, int(drag.off0))
		else:  # bar 1's line inside a row: the row's own scale
			col = x_col(p.x, int(drag.get("row", 0)))
			var r: int = drag.get("row", 0)
			s = MakerWave.sample_at_q(grid, grid.row_q0(r) + col, int(drag.off0))
		drag.snap_ms = NAN
		if not alt and wave != null and wave.ready():
			var win := maxf(float(wave.rate) * 0.03, 8.0 * _samples_per_q())
			var place := s / float(wave.rate)
			var hit := _snap_sample(s, win)
			if hit != MakerSnap.NONE:
				drag.snap_ms = MakerSnap.ms_of(grid.doc, hit, place)
				s = float(hit)
		last_snap_ms = drag.snap_ms
		drag.v = int(round(s))
		offset_drag.emit(int(drag.v), "move")
	elif drag.get("kind", "") == "beat":
		if not drag.moved:
			drag.moved = true
			drag.phase0 = "begin"
		var qi: float = drag.qi
		var bpm0: float = drag.bpm0
		var cs0: float = drag.cs0
		var off_s: float = drag.off_s
		var r2: int = drag.row
		var qp := grid.row_q0(r2) + x_col(p.x, r2)
		drag.qx = p.x
		drag.snap_ms = NAN
		if not alt and wave != null and wave.ready():
			# the place the pointer is over, in the chart as the drag began, and the hit whose own
			# audio time is nearest it: the line is put where that hit is
			var place := cs0 + (qp - qi) * 60.0 / bpm0 + off_s
			var win2 := maxf(float(wave.rate) * 0.03, 8.0 * _samples_per_q())
			var hit2 := _snap_sample(place * float(wave.rate), win2)
			if hit2 != MakerSnap.NONE:
				drag.snap_ms = MakerSnap.ms_of(grid.doc, hit2, place)
				qp = qi + (float(hit2) / float(wave.rate) - off_s - cs0) * bpm0 / 60.0
		last_snap_ms = drag.snap_ms
		if qp - qi <= 1e-9:
			return
		# a dragged BPM lands on a thousandth, read back the way the file reads it
		var v: float = bpm0 * (float(drag.q) - qi) / (qp - qi)
		var cut: Variant = TkcNum.typed(String.num(v, 3))
		var bpm := TkcDoc.norm_decimal(float(cut) if cut != null else snappedf(v, 0.001))
		var phase: String = drag.get("phase0", "move")
		drag.phase0 = "move"
		drag.last_pos = drag.tpos
		drag.last_bpm = bpm
		tempo_drag.emit(drag.tpos, bpm, phase)


## the samples one quarter note is worth at the zoom in hand (a drag's snap window)
func _samples_per_q() -> float:
	return 60.0 / maxf(float(grid.doc.tempos[0].bpm), 0.001) * float(grid.doc.rate) / px_q


## The hit nearest the audio sample `sample` within `win` samples, or MakerSnap.NONE: worker-2's
## SNAP reads the wave's onsets (the bridge's TaikoAudio), in the chart's own seconds.
func _snap_sample(sample: float, win: float) -> int:
	if wave == null or not wave.ready():
		return MakerSnap.NONE
	return MakerSnap.for_time(grid.doc, wave.onsets, sample / float(wave.rate),
		win * 1000.0 / float(wave.rate))


func _release(event: InputEventMouseButton) -> void:
	if time.release(event.position, event.global_position):
		layer.queue_redraw()
		return
	if drag.is_empty():
		return
	var d := drag
	drag = {}
	match d.kind:
		"hold":
			place.emit(d.a, true)
		"select":
			selected.emit(d.a, d.b)
		"pick":  # not pulled: a click, as it would have been
			place.emit(d.a, false)
		"carry":
			carry_drop.emit(event.global_position, event.alt_pressed)
		"span":
			span_done.emit(tool, d.a, d.b, event.shift_pressed)
		"bar1":
			if wave != null:
				wave.hold_offset = -1
			if d.moved:
				offset_drag.emit(int(d.get("v", 0)), "end")
			elif wave != null:
				# the same mapping the drag drew with: the head row's own window, or the row's scale
				var s: float
				if d.has("bx"):
					s = MakerWave.sample_at_q(grid, (event.position.x - float(d.bx)) / px_q,
						int(d.get("off0", 0)))
				else:
					var rb: int = int(d.get("row", 0))
					s = MakerWave.sample_at_q(grid, grid.row_q0(rb) + x_col(event.position.x, rb),
						int(d.get("off0", 0)))
				seek.emit(maxf(s / float(wave.rate), 0.0))
		"beat":
			if d.moved:
				tempo_drag.emit(d.get("last_pos", TkcPos.START), float(d.get("last_bpm", 0.0)), "end")
		"ruler":
			if not d.moved:
				seek.emit(d.t)
	layer.queue_redraw()


func _drag_to(p: Vector2, gp := Vector2.ZERO, alt := false) -> void:
	if drag.is_empty():
		return
	if drag.kind == "bar1" or drag.kind == "beat":
		if drag.moved or p.distance_to(drag.px) > DRAG_PX:
			_drag_timing(p, alt)
		return
	if drag.kind == "pick" or drag.kind == "tape":
		if p.distance_to(drag.px) > DRAG_PX:
			var kind: String = "selection" if drag.kind == "pick" else "use"
			var u: Dictionary = drag.get("use", {})
			drag = {"kind": "carry"}
			pickup.emit(kind, u)
			carry_move.emit(gp, false)
		return
	if drag.kind == "ruler":
		if drag.moved or p.distance_to(drag.px) > DRAG_PX:
			drag.moved = true
			pan_target = clampf(drag.pan0 - (p.x - drag.px.x) / px_q, _min_pan(), _max_pan())
			pan_q = pan_target
			_apply_pan()
		return
	if drag.kind == "hold" and p.distance_to(drag.px) > DRAG_PX:
		drag.kind = "select"
	if drag.kind != "hold" and cur_row >= 0:
		drag.b = cur_pos


func cancel_drag() -> void:
	time.cancel()
	if wave != null:
		wave.hold_offset = -1
	if not drag.is_empty():
		var carried: bool = drag.kind == "carry"
		drag = {}
		if carried:
			carry_cancel.emit()
		layer.queue_redraw()


func set_shift(on: bool) -> void:
	if on != shift:
		shift = on
		layer.queue_redraw()


func _in_ruler(p: Vector2) -> bool:
	var y := p.y - head_h - (float(floori(scroll + (p.y - head_h) / row_h)) - scroll) * row_h - row_gap * 0.5
	return y >= 0.0 and y <= ruler_h


## which row and snapped place the mouse is at (none over a gutter, a gap, the head row, the wall, or
## past the end of a short row)
func _update_cursor(p: Vector2) -> void:
	cur_row = -1
	if grid == null or not Rect2(Vector2.ZERO, size).has_point(p) or p.x < gutter:
		return
	if p.y < head_h:
		return
	var ay := p.y - head_h
	var r := floori(scroll + ay / row_h)
	if r < 0 or r >= grid.nrows:
		return
	if ay - (float(r) - scroll) * row_h > row_gap * 0.5 + rh:  # under the paper: the timing strip, not a place for notes
		return
	var col := x_col(p.x, r)
	if col < -0.15 or col > grid.row_span(r) + 0.15:
		return
	cur_row = r
	cur_pos = grid.snap_at(r, col, snap)
	cur_col = clampf(grid.col_of_pos(cur_pos, r), 0.0, grid.row_span(r))


# ---------- the middle button: pan ----------

## A middle-button pan begins at global point `gpos` (the screen feeds it, also from over the shelves
## beside the rows): the rows follow the hand one to one, up and down by rows and, zoomed in, sideways.
func grab_start(gpos: Vector2) -> void:
	if grid == null:
		return
	cancel_drag()
	grab = {"g": gpos, "scroll": scroll, "pan": pan_q, "cursor": mouse_default_cursor_shape}
	cur_row = -1
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	time.leave()
	layer.queue_redraw()


func grab_move(gpos: Vector2) -> void:
	if grab.is_empty() or grid == null:
		return
	var d: Vector2 = gpos - grab.g
	scroll_target = clampf(float(grab.scroll) - d.y / row_h, 0.0, _max_scroll())
	scroll = scroll_target
	pan_target = clampf(float(grab.pan) - d.x / px_q, _min_pan(), _max_pan())
	pan_q = pan_target
	_place()
	_apply_pan()
	view_moved.emit()


func grab_end() -> void:
	if grab.is_empty():
		return
	mouse_default_cursor_shape = grab.cursor
	grab = {}
	_update_cursor(get_local_mouse_position())
	layer.queue_redraw()


# ---------- blueprints ----------

## uses selected (name + their positions), or none (empty)
func set_use_sel(pname: String, ats: Array) -> void:
	use_sel = {} if ats.is_empty() else {"name": pname, "ats": ats.duplicate()}
	layer.queue_redraw()


## what the screen carries (a blueprint's notes, tint and name), or {} for nothing
func set_carry(c: Dictionary) -> void:
	carry = c
	if not c.is_empty():
		carry.copy = false
		carry.why = ""
	_update_cursor(get_local_mouse_position() if c.is_empty() else Vector2(-1, -1))
	layer.queue_redraw()


## the pointer is at `p` (canvas coordinates) while something is carried; `alt`: a plain copy
func carry_over(p: Vector2, alt: bool) -> void:
	_update_cursor(p)
	if not carry.is_empty():
		carry.copy = alt
		carry.why = ""
		if cur_row >= 0 and carry.src != "use":
			carry.why = MakerBp.fit_why(grid.doc, carry.notes, cur_pos)
	layer.queue_redraw()


## whether a position is inside the selected stretch (and notes are selected)
func in_selection(p: Vector4i) -> bool:
	return hand != null and hand.has_selection() and not hand.picked.is_empty() \
		and TkcPos.cmp(p, hand.sel_a) >= 0 and TkcPos.cmp(p, hand.sel_b) <= 0


## the place a use covers in a row, as body-local x with the room a note's width needs at both
## ends: [from, to], or [] when it is not in the row
func use_cols(u: Dictionary, r: int) -> Array:
	var span := grid.row_span(r)
	var qa := grid.q_of_pos(u.at) - grid.row_q0(r)
	var qz := grid.q_of_pos(u.z) - grid.row_q0(r)
	if qz < 0.0 or qa > span:
		return []
	var pad := note_r + 5.0
	return [bx_of_col(maxf(qa, 0.0), r) - (pad if qa >= 0.0 else 0.0),
		bx_of_col(minf(qz, span), r) + (pad if qz <= span else 0.0)]


## the use under a point (the note's own use when `n` is a pattern note, else the topmost band
## that holds the point), or null
func use_at_point(p: Vector2, n) -> Variant:
	if n != null and n.has("src"):
		for u in uses:
			if u.name == n.src and u.at == n.at:
				return u
	_update_cursor(p)
	if cur_row < 0:
		return null
	var bx := bx_at(p.x, cur_row)
	var found = null
	for u in row_uses[cur_row]:
		var c := use_cols(u, cur_row)
		if not c.is_empty() and bx >= c[0] and bx <= c[1]:
			found = u
	return found


func _tape_at(p: Vector2) -> Variant:
	for t in tapes:
		if (t.rect as Rect2).has_point(p):
			return t.use
	return null


# ---------- the moving parts ----------

## The head row above row 1: its own lane, bar 1 at its right end (as the mockup has it), showing the
## audio from a row's worth of bars before bar 1 up to bar 1 — and the silence before the song when
## the offset is large. TIMING's waveform draws it here, on this layer, in the canvas's coordinates.
## Bar 1's line is the lane's right end; a drag on the lane draws a ghost line at the pointer while
## the audio stays still (MakerWave.hold_offset), and the offset is what it lands on.
func _paint_head(ci: CanvasItem) -> void:
	if head_h <= 0.0 or grid == null or wave == null:
		return
	var ghost := NAN
	if drag.get("kind", "") == "bar1" and drag.moved:
		ghost = float(drag.get("qx", head_right()))
	wave.paint_head(ci, self, 0.0, head_h - 3.0, wave.hold_offset, ghost)


## The canvas's own face: the head row's gutter (the layer over the rows is clipped at the gutter, so
## the head's bar number has to be drawn here).
func _draw() -> void:
	if head_h <= 0.0 or grid == null:
		return
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	var h := head_h - 3.0
	draw_rect(Rect2(0, 0, gutter, h), Palette.PRINT_PLATE)
	draw_rect(Rect2(0, 0, gutter - 10.0, h), Color(ink, 0.55))
	UI.text(self, "0", Vector2(14.0, 28.0), 24, paper, UI.NUM)
	UI.text(self, "BEFORE BAR 1", Vector2(14.0, 46.0), UI.LABEL, Palette.PRINT_GREY, UI.CAPS)
	UI.text(self, "ENDS AT BAR 1", Vector2(14.0, 58.0), 10, Color(Palette.PRINT_GREY, 0.85), UI.CAPS)


## The suggestion's grid, faint and dashed, in the rows it would put its beats in: worker-2's
## SUGGEST answer (bpm, offset_s), drawn under the chart's own lines so the two read together.
## Nothing is changed by it: ACCEPT is the only way in.
func _paint_suggest(ci: Control) -> void:
	if mode != "timing" or suggest.is_empty() or grid == null:
		return
	var bpm := float(suggest.get("bpm", 0.0))
	if bpm <= 0.0:
		return
	var off := float(suggest.get("offset_s", 0.0))
	var first := maxi(floori(scroll), 0)
	var last := mini(first + view_rows, grid.nrows)
	for r in range(first, last):
		var y := _row_y(float(r))
		if y > size.y or y + row_h < head_h:
			continue
		for bar in range(grid.row_first_bar(r), grid.row_last_bar(r) + 1):
			var bl := 4.0 / float(grid.bar_den[bar])
			for b in grid.beats(bar):
				var q := grid.bar_q[bar] + float(b) * bl
				var at := grid.locate(off + q * 60.0 / bpm)
				if int(at.x) != r:  # the suggested beat lands in another row (or off the chart)
					continue
				var x := col_x(at.y, r)
				if x < gutter or x > size.x:
					continue
				var yy := y + 3.0
				while yy < y + rh - 3.0:
					ci.draw_line(Vector2(x, yy), Vector2(x, yy + 3.0),
						Color(Palette.PRINT_PAPER, 0.26 if b == 0 else 0.14), 1.0)
					yy += 7.0


## The label beside a dragged bar or beat line: the hit it snapped to and how far that hit is from
## the place the pointer named (MakerSnap.ms_of: signed ms, + = the hit is later). Alt drags are
## free, and a place with no hit in reach says that.
func _paint_drag_label(ci: Control) -> void:
	if drag.is_empty() or not drag.get("moved", false):
		return
	if drag.get("kind", "") != "bar1" and drag.get("kind", "") != "beat":
		return
	var x := float(drag.get("qx", NAN))
	if is_nan(x) or x < gutter:
		return
	var label := "NO HIT IN REACH"
	if drag.has("snap_ms") and not is_nan(float(drag.snap_ms)):
		label = "SNAPPED TO THE HIT  %+d ms" % int(round(float(drag.snap_ms)))
	elif drag.get("alt", false):
		label = "FREE  (ALT)"
	# the lane the line is in: its row's paper, or the head row for a bar-1 drag above row 1
	var y := 0.0
	var h := head_h
	if drag.has("row"):
		var r := int(drag.row)
		if r < 0 or r >= grid.nrows:
			return
		y = _row_y(float(r))
		h = rh
	var w := UI.tw(label, 9, UI.CAPS) + 14.0
	var lx := clampf(x + 8.0, gutter + 4.0, size.x - w - 4.0)
	var ly := y + h - 22.0
	ci.draw_rect(Rect2(lx, ly, w, 15.0), Palette.PRINT_INK)
	ci.draw_rect(Rect2(lx, ly, w, 15.0), Color(hero, 0.9), false, 1.0)
	UI.text(ci, label, Vector2(lx + 7.0, ly + 11.0), 9, Palette.PRINT_PAPER, UI.CAPS)


func _paint(ci: Control) -> void:
	if grid == null:
		return
	ci.draw_set_transform(Vector2(-gutter, 0.0))  # the layer starts at the gutter's edge; draw in the canvas's coordinates
	var paper := Palette.PRINT_PAPER
	var ink := Palette.PRINT_INK
	_paint_head(ci)
	# the suggestion's grid, under the chart's own lines (TIMING only); the chart's everything else
	_paint_suggest(ci)
	# the selection and the brush's ghost, under the cursor
	MakerGhost.paint(ci, self)
	MakerUses.paint(ci, self)
	MakerTimeline.paint_overlay(ci, self)
	# a bar or beat line being dragged: how far the hit it snapped to is
	_paint_drag_label(ci)
	# the cursor: a thin line down the row with the position beside it
	if cur_row >= 0 and ghost_on:
		var y := _row_y(float(cur_row))
		var x := col_x(cur_col, cur_row)
		ci.draw_line(Vector2(x, y), Vector2(x, y + rh), Color(hero, 0.9), 2.0)
		var label := UI.fit(MakerGhost.label(self), minf(size.x - gutter - 40.0, 520.0), UI.LABEL, UI.CAPS)
		var lw := UI.tw(label, UI.LABEL, UI.CAPS) + 14.0
		var lx := x + 6.0 if x + 6.0 + lw < size.x - 4.0 else x - 6.0 - lw
		lx = maxf(lx, gutter + 4.0)
		var ly := y + 2.0
		ci.draw_rect(Rect2(lx, ly, lw, 18.0), Color(ink, 0.92))
		UI.text(ci, label, Vector2(lx + 7.0, ly + 13.0), UI.LABEL, paper, UI.CAPS)
	# the playhead: the hero, a bold line down the row it is in with a flag on top
	var at := grid.locate(playhead_t)
	var py := _row_y(at.x)
	var px := col_x(at.y, int(at.x))
	if py > -row_h and py < size.y and px > gutter - 8.0 and px < size.x + 8.0:
		ci.draw_rect(Rect2(px - 1.5, py, 3.0, rh), hero)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(px - 7.0, py), Vector2(px + 7.0, py), Vector2(px, py + 10.0)]), hero)
	# the tap tempo card
	if not card.is_empty():
		var lines_t: Array = card.lines
		var cw := 250.0
		var chh := 24.0 + lines_t.size() * 20.0
		var cr := Rect2(size.x - cw - 18.0, 14.0, cw, chh)
		UI.fill(ci, UI.cut_panel_pts(cr), Color(ink, 0.95))
		UI.outline(ci, UI.cut_panel_pts(cr), Color(hero, 0.9), 1.5)
		var yy := cr.position.y + 26.0
		for i in lines_t.size():
			UI.text(ci, lines_t[i], Vector2(cr.position.x + 16.0, yy), 20 if i == 0 else UI.SMALL, paper if i == 0 else Palette.PRINT_GREY, UI.NUM if i == 0 else UI.REG)
			yy += 26.0 if i == 0 else 20.0
