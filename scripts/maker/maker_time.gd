class_name MakerTime
extends RefCounted
## The timing strip's brain: under each row of the canvas there is a strip with the sections, the go-go
## band, the flags (tempo, meter, barline) and the speed graph (G-007). This works out what is where
## (`layout`), what is under a point (`hit`), and what a press, a drag, a click or a right click does.
## Drawing is MakerTimeline's. Every change is a TkcEdit command: a drag is one undo step (live_*).
##
## Coordinates: an item's `rect` is in its row's BODY coordinates (x = quarter notes from the row's first
## bar times px_q, y from the top of the row), the same as MakerBody draws in; `to_canvas` moves it.
##
## The strip asks the screen for what it cannot do itself, with signals: a typed value (`ask_value`), a
## menu (`ask_menu`) and a line to say (`say`).

signal say(text: String)
signal ask_value(kind: String, ctx: Dictionary, gpos: Vector2, text: String)
signal ask_menu(title: String, rows: Array, gpos: Vector2)

const DRAG_PX := 4.0
const SPEED_STEP := 0.05  ## a dragged key's speed lands on a multiple of this (Ctrl: any, to 0.001)
const CURVE_STEP := 0.01  ## a dragged handle's numbers land on a multiple of this (Ctrl: 0.001)
const KEY_R := 6.0
const HANDLE_R := 4.5

var cv: MakerCanvas
var edit: TkcEdit
var hover := {}  ## the item under the pointer (for its highlight)
var drag := {}  ## the press in hand: {item, px, live, why, ...}
var show_speeds := false  ## a key or handle is being dragged: the notes show the speed they get
var scale_lo := -1.4  ## the graph's speed range, log2 (shared by every row: a curve continues on the next)
var scale_hi := 1.4

var _ctx := {}  ## what the open menu is about
var _lay := {}  ## row -> {items}, valid for `_lay_key`
var _lay_key := ""
var _kq := PackedFloat64Array()  ## each scroll line's place in quarter notes
var _scale_rev := -1
var _locked := false
var _mp := Vector2(-1, -1)
var _hover_rev := -1


func _init(canvas: MakerCanvas) -> void:
	cv = canvas


func bind(e: TkcEdit) -> void:
	edit = e
	drag = {}
	hover = {}
	show_speeds = false
	_locked = false
	_lay_key = ""
	_scale_rev = -1


# ---------- the graph's speed scale ----------

func _sync() -> void:
	var doc := cv.grid.doc
	var key := "%d|%s|%s|%s|%s|%s" % [doc.revision, cv.px_q, cv.rh, cv.row_gap, cv.grid.nrows, cv.mode]
	if key == _lay_key:
		return
	_lay_key = key
	_lay.clear()
	_kq.resize(doc.scrolls.size())
	for i in doc.scrolls.size():
		_kq[i] = cv.grid.q_of_pos(doc.scrolls[i].pos)
	if _scale_rev != doc.revision and not _locked:
		_scale_rev = doc.revision
		var lo := -1.0
		var hi := 1.0
		for s in doc.scrolls:
			var l := log(maxf(s.x, 1e-6)) / log(2.0)
			lo = minf(lo, l)
			hi = maxf(hi, l)
		scale_lo = lo - 0.4
		scale_hi = hi + 0.4


## the rows' geometry changed (a mode, a resize): what is laid out is worked out again
func relayout() -> void:
	_lay_key = ""


func lock_scale(on: bool) -> void:
	_locked = on
	if not on:
		_lay_key = ""


## y in the strip (0 at its top) of a speed
func y_of_speed(x: float) -> float:
	var t := (log(maxf(x, 1e-6)) / log(2.0) - scale_lo) / (scale_hi - scale_lo)
	return lerpf(gy1(), gy0(), clampf(t, -0.04, 1.04))


## the speed at a y in the strip
func speed_of_y(y: float) -> float:
	var t := clampf((gy1() - y) / (gy1() - gy0()), 0.0, 1.0)
	return pow(2.0, scale_lo + t * (scale_hi - scale_lo))


# ---------- the mode's strip ----------

## The strip's height in the mode in hand (MakerModes): the rows make room for it (MakerCanvas).
func strip_h() -> float:
	return MakerModes.strip_h(cv.mode)


## which parts the mode's strip holds: sections, gogo, tempo, meter, barline, graph
func parts() -> Dictionary:
	return MakerModes.parts(cv.mode)


## the speed graph's top and bottom in the strip
func gy0() -> float:
	return MakerModes.graph_y(cv.mode).x


func gy1() -> float:
	return MakerModes.graph_y(cv.mode).y


## the speed the line has at a place (quarter notes from bar 1): what the graph draws
func speed_at_q(q: float) -> float:
	_sync()
	var doc := cv.grid.doc
	var lo := 0
	var hi := _kq.size()
	while lo < hi:  # the keys at or before q
		var mid := (lo + hi) >> 1
		if _kq[mid] <= q:
			lo = mid + 1
		else:
			hi = mid
	var i := lo - 1
	if i < 0:
		return 1.0
	var s: Dictionary = doc.scrolls[i]
	if not s.has("curve") or i + 1 >= doc.scrolls.size():
		return s.x
	var p := clampf((q - _kq[i]) / (_kq[i + 1] - _kq[i]), 0.0, 1.0)
	return TkcDoc.eased_speed(s.x, doc.scrolls[i + 1].x, s.curve, p)


func key_q(i: int) -> float:
	_sync()
	return _kq[i]


# ---------- where things are ----------

## the top of a row's strip, in the row's own coordinates
func strip_top() -> float:
	return cv.row_gap * 0.5 + cv.rh + MakerTimeline.GAP


## a row-body point to the canvas's coordinates
func to_canvas(r: int, local: Vector2) -> Vector2:
	return Vector2(cv.gutter + MakerCanvas.MARGIN - cv.pan_q * cv.px_q + local.x, (float(r) - cv.scroll) * cv.row_h + local.y)


func rect_to_canvas(r: int, rc: Rect2) -> Rect2:
	return Rect2(to_canvas(r, rc.position), rc.size)


## Every item of a row's strip, in the order they are drawn (the last one drawn is the first hit).
## Each: {kind, rect, row, ...}. kinds: section, sec_end, gogo, gogo_a, gogo_b, tempo, meter, barline,
## key, h1, h2.
func layout(r: int) -> Array:
	_sync()
	if _lay.has(r):
		return _lay[r]
	var g := cv.grid
	var doc := g.doc
	var items: Array = []
	var q0 := g.row_q0(r)
	var px := cv.px_q
	var w := g.row_span(r) * px
	var first := g.row_first_bar(r)
	var last := g.row_last_bar(r)
	var p0 := Vector4i(first, 0, 0, 1)
	var p1 := Vector4i(last + 1, 0, 0, 1)
	var top := strip_top()
	var part := parts()
	# 1. the sections: a tape over the bars it holds
	for s in (doc.sections if part.sections else []):
		if s.to < first or s.from > last:
			continue
		var xa := (g.bar_q[maxi(s.from, first)] - q0) * px
		var xb := (g.bar_q[mini(s.to, last) + 1] - q0) * px
		var rc := Rect2(xa, top + MakerTimeline.SEC_Y, xb - xa, MakerTimeline.SEC_H)
		items.append({"kind": "section", "row": r, "rect": rc, "from": s.from, "to": s.to, "label": s.label, "head": s.from >= first})
		if s.to <= last:
			items.append({"kind": "sec_end", "row": r, "rect": Rect2(xb - 6.0, rc.position.y, 10.0, rc.size.y), "from": s.from, "to": s.to, "label": s.label})
	# 2. the go-go band, its ends
	for gg in (doc.gogos if part.gogo else []):
		if TkcPos.cmp(gg.to, p0) <= 0 or TkcPos.cmp(gg.from, p1) >= 0:
			continue
		var a: float = g.q_of_pos(gg.from)
		var b: float = g.q_of_pos(gg.to)
		var xa := clampf((a - q0) * px, 0.0, w)
		var xb := clampf((b - q0) * px, 0.0, w)
		var y := top + MakerTimeline.GOGO_Y
		items.append({"kind": "gogo", "row": r, "rect": Rect2(xa, y, maxf(xb - xa, 1.0), MakerTimeline.GOGO_H), "from": gg.from, "to": gg.to})
		if TkcPos.cmp(gg.from, p0) >= 0:
			items.append({"kind": "gogo_a", "row": r, "rect": Rect2(xa - 5.0, y, 10.0, MakerTimeline.GOGO_H), "from": gg.from, "to": gg.to})
		if TkcPos.cmp(gg.to, p1) <= 0:
			items.append({"kind": "gogo_b", "row": r, "rect": Rect2(xb - 5.0, y, 10.0, MakerTimeline.GOGO_H), "from": gg.from, "to": gg.to})
	# 3. the flags: tempo, meter and barline at their places; ones that would overlap sit side by side
	var flags: Array = []
	if part.tempo:
		var i0 := TkcPos.lower_bound(doc.tempos, "pos", p0)
		var i1 := TkcPos.lower_bound(doc.tempos, "pos", p1)
		for i in range(i0, i1):
			var t: Dictionary = doc.tempos[i]
			flags.append({"kind": "tempo", "x": (g.q_of_pos(t.pos) - q0) * px, "pos": t.pos, "bpm": t.bpm, "order": 0,
				"text": "%s BPM" % TkcDoc.fmt_decimal(t.bpm)})
	if part.meter:
		for m in doc.meters:
			if m.bar >= first and m.bar <= last:
				flags.append({"kind": "meter", "x": (g.bar_q[m.bar] - q0) * px, "bar": m.bar, "num": m.num, "den": m.den, "order": 1,
					"text": "%d/%d" % [m.num, m.den]})
	if part.barline:
		var b0 := TkcPos.lower_bound(doc.barlines, "pos", p0)
		var b1 := TkcPos.lower_bound(doc.barlines, "pos", p1)
		for i in range(b0, b1):
			var bl: Dictionary = doc.barlines[i]
			flags.append({"kind": "barline", "x": (g.bar_q[bl.pos.x] - q0) * px, "bar": bl.pos.x, "on": bl.on, "order": 2,
				"text": "BARLINE ON" if bl.on else "BARLINE OFF"})
	flags.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.order < b.order))
	var next_x := -1e9
	for f in flags:
		var fw := UI.tw(f.text, 10, UI.CAPS) + 12.0
		var x := maxf(f.x, next_x + 2.0)
		f.rect = Rect2(x, top + MakerTimeline.FLAG_Y, fw, MakerTimeline.FLAG_H)
		f.row = r
		next_x = x + fw
		items.append(f)
	# 4. the speed graph: the handles of eased spans first, then the keys over them
	var k0 := _first_key_touching(q0)
	var k_end := q0 + g.row_span(r)
	var keys: Array = []
	var handles: Array = []
	var k := maxi(k0, 0)
	while part.graph and k < doc.scrolls.size() and _kq[k] <= k_end + 1e-9:
		var s: Dictionary = doc.scrolls[k]
		var xk := (_kq[k] - q0) * px
		if _kq[k] >= q0 - 1e-9 and (TkcPos.cmp(s.pos, p1) < 0):
			var yk := top + y_of_speed(s.x)
			keys.append({"kind": "key", "row": r, "idx": k, "pos": s.pos, "x": xk, "y": yk, "speed": s.x, "rect": Rect2(xk - 7.0, yk - 7.0, 14.0, 14.0)})
		if s.has("curve") and k + 1 < doc.scrolls.size():
			var nx: Dictionary = doc.scrolls[k + 1]
			var qa := _kq[k]
			var qb := _kq[k + 1]
			for h in 2:
				var hx := (qa + (qb - qa) * float(s.curve[h * 2])) - q0
				var sp: float = s.x + (nx.x - s.x) * float(s.curve[h * 2 + 1])
				var hxp := hx * px
				if hxp >= -4.0 and hxp <= w + 4.0:
					var hy := top + y_of_speed(sp)
					handles.append({"kind": "h1" if h == 0 else "h2", "row": r, "idx": k, "pos": s.pos, "pos_b": nx.pos, "x": hxp, "y": hy,
						"rect": Rect2(hxp - 7.0, hy - 7.0, 14.0, 14.0)})
		k += 1
	items.append_array(handles)
	items.append_array(keys)
	_lay[r] = items
	return items


## the first scroll line that can matter at q0: the one in force there
func _first_key_touching(q0: float) -> int:
	var lo := 0
	var hi := _kq.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if _kq[mid] <= q0 + 1e-9:
			lo = mid + 1
		else:
			hi = mid
	return lo - 1


# ---------- what is under a point ----------

## The strip item under a canvas point, or {kind: "none", track, row, lx, ly} for an empty place in a
## strip, or {} when the point is not in a strip.
func hit(p: Vector2) -> Dictionary:
	if cv.grid == null or p.x < cv.gutter or p.x > cv.size.x or p.y < cv.head_h or p.y > cv.size.y:
		return {}
	var ay := p.y - cv.head_h
	var r := floori(cv.scroll + ay / cv.row_h)
	if r < 0 or r >= cv.grid.nrows:
		return {}
	var ly := ay - (float(r) - cv.scroll) * cv.row_h
	var top := strip_top()
	if ly < top or ly > top + strip_h():
		return {}
	var lx := p.x - cv.gutter - (MakerCanvas.MARGIN - cv.pan_q * cv.px_q)
	if lx < -MakerCanvas.MARGIN or lx > cv.grid.row_span(r) * cv.px_q + 4.0:
		return {}
	var items := layout(r)
	var pt := Vector2(lx, ly)
	var best := {}
	var best_d := INF
	for k in range(items.size() - 1, -1, -1):
		var it: Dictionary = items[k]
		var rc: Rect2 = it.rect
		if it.kind in ["key", "h1", "h2"]:
			var d := Vector2(it.x, it.y).distance_to(pt)
			if d <= 9.0 and d < best_d:  # the nearest of the dots wins
				best_d = d
				best = it
			continue
		if not best.is_empty():
			break
		if rc.grow(1.0).has_point(pt):
			return it
	if not best.is_empty():
		return best
	var rel := ly - top
	var part := parts()
	var track := "graph"
	if part.sections and rel < MakerTimeline.GOGO_Y - 1.0:
		track = "section"
	elif part.gogo and rel < MakerTimeline.FLAG_Y - 1.0:
		track = "gogo"
	elif (part.tempo or part.meter or part.barline) and rel < gy0() - 6.0:
		track = "flag"
	if track == "graph" and not part.graph:
		return {}  # the mode's strip has no graph: this is not a place to press
	return {"kind": "none", "track": track, "row": r, "lx": lx, "ly": ly}


## is a graph point (strip item "none") within a few pixels of the line?
func near_line(h: Dictionary) -> bool:
	var q: float = cv.grid.row_q0(h.row) + h.lx / cv.px_q
	var y := strip_top() + y_of_speed(speed_at_q(q))
	return absf(h.ly - y) <= 10.0


## the exact position a pointer is at (the snapped place in the row under it)
func pos_at(p: Vector2) -> Vector4i:
	var r := clampi(floori(cv.scroll + (p.y - cv.head_h) / cv.row_h), 0, cv.grid.nrows - 1)
	return cv.grid.snap_at(r, cv.pan_q + (p.x - cv.gutter - MakerCanvas.MARGIN) / cv.px_q, cv.snap)


func bar_at(p: Vector2) -> int:
	var r := clampi(floori(cv.scroll + (p.y - cv.head_h) / cv.row_h), 0, cv.grid.nrows - 1)
	var col := clampf(cv.pan_q + (p.x - cv.gutter - MakerCanvas.MARGIN) / cv.px_q, 0.0, cv.grid.row_span(r) - 0.001)
	return clampi(cv.grid.bar_of_q(cv.grid.row_q0(r) + col), cv.grid.row_first_bar(r), cv.grid.row_last_bar(r))


## quarter notes from bar 1 at a pointer (in the row under it)
func q_at(p: Vector2) -> float:
	var r := clampi(floori(cv.scroll + (p.y - cv.head_h) / cv.row_h), 0, cv.grid.nrows - 1)
	var col := clampf(cv.pan_q + (p.x - cv.gutter - MakerCanvas.MARGIN) / cv.px_q, 0.0, cv.grid.row_span(r))
	return cv.grid.row_q0(r) + col


# ---------- the pointer ----------

func hovering(p: Vector2) -> void:
	_mp = p
	if not drag.is_empty():
		return
	var h := hit(p)
	if h.get("kind", "") == "none" or h.is_empty():
		h = {}
	if not _same_item(h, hover):
		hover = h
		cv.layer.queue_redraw()
	_hover_rev = cv.grid.doc.revision
	cv.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not h.is_empty() else Control.CURSOR_ARROW


func _same_item(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return a.is_empty() and b.is_empty()
	return a.kind == b.kind and a.row == b.row and a.rect == b.rect


func leave() -> void:
	if drag.is_empty() and not hover.is_empty():
		hover = {}
		cv.layer.queue_redraw()


## A left press. True when the strip takes it (the canvas does nothing else with it).
func press(p: Vector2, double_click: bool) -> bool:
	var h := hit(p)
	if h.is_empty():
		return false
	if edit == null:
		return true
	if double_click:
		if h.kind == "none" and h.track == "graph" and near_line(h):
			_say_if(edit.insert_scroll(pos_at(p)))
		elif h.kind == "none" and h.track == "flag":
			_add_tempo_here(p)
		elif h.kind == "none" and h.track == "gogo":
			_add_gogo_here(p)
		return true
	if h.kind == "none":
		return true
	drag = {"item": h, "px": p, "live": false, "why": "", "axis": ""}
	return true


func _say_if(why: String) -> void:
	if why != "":
		say.emit(why)


func motion(p: Vector2, ev: InputEventMouseMotion) -> bool:
	_mp = p
	if drag.is_empty():
		return false
	if not drag.live:
		if p.distance_to(drag.px) <= DRAG_PX:
			return true
		var kind: String = drag.item.kind
		if kind == "tempo" and drag.item.pos == TkcPos.START:
			say.emit("the first tempo stays at 1:0 (click it to change its BPM)")
			drag = {}
			return true
		drag.live = true
		edit.live_begin(_step_name(kind))
		if kind in ["key", "h1", "h2"]:
			show_speeds = true
			lock_scale(true)
		drag.axis = ""
	if ev.shift_pressed and drag.item.kind == "key" and drag.axis == "":
		drag.axis = "x" if absf(p.x - drag.px.x) > absf(p.y - drag.px.y) else "y"
	if not ev.shift_pressed:
		drag.axis = ""
	_drag_to(p, ev.ctrl_pressed)
	cv.layer.queue_redraw()
	return true


static func _step_name(kind: String) -> String:
	match kind:
		"key":
			return "move scroll key"
		"h1", "h2":
			return "shape speed curve"
		"tempo":
			return "move tempo"
		"meter":
			return "move meter"
		"barline":
			return "move barline"
		"gogo_a", "gogo_b":
			return "move go-go end"
		"section":
			return "move section"
		"sec_end":
			return "resize section"
	return "timing"


func _drag_to(p: Vector2, free: bool) -> void:
	var it: Dictionary = drag.item
	var why := ""
	match it.kind:
		"key":
			var to: Vector4i = it.pos if drag.axis == "y" else pos_at(p)
			var x := NAN
			if drag.axis != "x":
				x = _speed_at_pointer(p, free)
			why = edit.live_plan(func(): return edit.plan_key(it.pos, to, x))
			drag.to = to
		"h1", "h2":
			why = edit.live_plan(func(): return _handle_plan(it, p, free))
		"tempo":
			why = edit.live_plan(func(): return edit.plan_move_tempo(it.pos, pos_at(p)))
		"meter":
			why = edit.live_plan(func(): return edit.plan_move_meter(it.bar, bar_at(p)))
		"barline":
			why = edit.live_plan(func(): return edit.plan_move_barline(it.bar, bar_at(p)))
		"gogo_a":
			why = edit.live_plan(func(): return edit.plan_move_gogo(it.from, pos_at(p), it.to))
		"gogo_b":
			why = edit.live_plan(func(): return edit.plan_move_gogo(it.from, it.from, pos_at(p)))
		"section":
			var d := bar_at(p) - bar_at(drag.px)
			why = edit.live_plan(func(): return edit.plan_move_section(it.from, it.from + d, it.to + d))
		"sec_end":
			var to_bar := maxi(bar_at(p), it.from)
			why = edit.live_plan(func(): return edit.plan_move_section(it.from, it.from, to_bar))
	drag.why = why


## the speed a pointer asks for (in the strip of the row it is over), snapped
func _speed_at_pointer(p: Vector2, free: bool) -> float:
	var r := clampi(floori(cv.scroll + p.y / cv.row_h), 0, cv.grid.nrows - 1)
	var ly := p.y - (float(r) - cv.scroll) * cv.row_h - strip_top()
	var v := speed_of_y(ly)
	v = _r3(snappedf(v, 0.001 if free else SPEED_STEP))
	return TkcDoc.norm_decimal(maxf(v, 0.001 if free else SPEED_STEP))


## a number cut to the 3 decimals it was snapped to (snappedf leaves 2.6500000000000004),
## read back the way the core reads it (TkcNum.typed: String.num's spelling is a plain
## decimal with a sign at most, and to_float can sit an ulp off)
static func _r3(x: float) -> float:
	var v: Variant = TkcNum.typed(String.num(x, 3))
	return v if v != null else String.num(x, 3).to_float()


func _handle_plan(it: Dictionary, p: Vector2, free: bool) -> Dictionary:
	var doc := cv.grid.doc
	var a = edit.scroll_at_pos(it.pos)
	var b = edit.scroll_at_pos(it.pos_b)
	if a == null or b == null or not a.has("curve"):
		return {"why": "the curve is gone", "ops": []}
	var qa := cv.grid.q_of_pos(a.pos)
	var qb := cv.grid.q_of_pos(b.pos)
	var step := 0.001 if free else CURVE_STEP
	var xx := clampf((q_at(p) - qa) / (qb - qa), 0.0, 1.0)
	var c: Array = (a.curve as Array).duplicate()
	var hi := 0 if it.kind == "h1" else 2
	c[hi] = _r3(snappedf(xx, step))
	var r := clampi(floori(cv.scroll + p.y / cv.row_h), 0, cv.grid.nrows - 1)
	var ly := p.y - (float(r) - cv.scroll) * cv.row_h - strip_top()
	if absf(b.x - a.x) > 1e-9:
		var yy := clampf((speed_of_y(ly) - a.x) / (b.x - a.x), 0.0, 1.0)
		c[hi + 1] = _r3(snappedf(yy, step))
	return edit.plan_curve(it.pos, TkcDoc.norm_curve(c))


## The left button let go. True when the strip had it.
func release(p: Vector2, gpos: Vector2) -> bool:
	if drag.is_empty():
		return false
	var d := drag
	drag = {}
	if d.live:
		edit.live_end()
		show_speeds = false
		lock_scale(false)
		if d.why != "":
			say.emit(d.why)
		cv.refresh(true)
		cv.layer.queue_redraw()
		return true
	_click(d.item, gpos)
	return true


## a click that did not drag: edit the flag
func _click(it: Dictionary, gpos: Vector2) -> void:
	match it.kind:
		"tempo":
			ask_value.emit("tempo", it, gpos, TkcDoc.fmt_decimal(it.bpm))
		"meter":
			ask_value.emit("meter", it, gpos, "%d/%d" % [it.num, it.den])
		"barline":
			_say_if(edit.set_barline(it.bar, not it.on))
		"section":
			ask_value.emit("section", it, gpos, str(it.label))


func cancel() -> void:
	if drag.is_empty():
		return
	if drag.live:
		edit.live_cancel()
		show_speeds = false
		lock_scale(false)
		cv.refresh(true)
	drag = {}
	cv.layer.queue_redraw()


# ---------- right click: menus ----------

func context(p: Vector2, gpos: Vector2) -> bool:
	var h := hit(p)
	if h.is_empty() or edit == null:
		return false
	var doc := cv.grid.doc
	var rows: Array = []
	var title := ""
	_ctx = {"item": h, "p": p}
	match h.kind:
		"key":
			var s = edit.scroll_at_pos(h.pos)
			if s == null:
				return true
			var last: bool = h.idx >= doc.scrolls.size() - 1
			title = "SPEED KEY  ·  %s  ·  ×%s" % [TkcPos.text(h.pos), TkcDoc.fmt_decimal(h.speed)]
			var c = s.get("curve")
			rows.append({"id": "step", "label": "STEP", "sub": "holds until the next key", "on": c == null})
			if not last:
				rows.append({"id": "linear", "label": "LINEAR", "sub": "runs to the next key's speed", "on": c != null and TkcDoc.curve_is_linear(c)})
				rows.append({"id": "ease", "label": "EASE", "sub": "a curve: drag its two handles", "on": c != null and not TkcDoc.curve_is_linear(c)})
			rows.append({"id": "speed", "label": "SET SPEED…", "sub": "type it", "on": false})
			rows.append({"id": "remove_key", "label": "REMOVE KEY", "sub": "", "on": false})
		"h1", "h2":
			title = "CURVE  ·  FROM %s" % TkcPos.text(h.pos)
			rows = [{"id": "step", "label": "STEP", "sub": "no curve", "on": false},
				{"id": "linear", "label": "LINEAR", "sub": "", "on": false},
				{"id": "ease", "label": "EASE (RESET HANDLES)", "sub": "", "on": false}]
			_ctx.item = {"kind": "key", "pos": h.pos}
		"tempo":
			if h.pos == TkcPos.START:
				say.emit("the first tempo stays at 1:0: click it to change its BPM")
				return true
			title = "TEMPO  ·  %s  ·  %s BPM" % [TkcPos.text(h.pos), TkcDoc.fmt_decimal(h.bpm)]
			rows = [{"id": "remove_tempo", "label": "REMOVE TEMPO", "sub": "", "on": false}]
		"meter":
			title = "METER  ·  BAR %d  ·  %d/%d" % [h.bar, h.num, h.den]
			rows = [{"id": "remove_meter", "label": "REMOVE METER", "sub": "back to the one before", "on": false}]
		"barline":
			title = "BARLINE  ·  BAR %d" % h.bar
			rows = [{"id": "flip_barline", "label": "TURN IT %s" % ("OFF" if h.on else "ON"), "sub": "", "on": false},
				{"id": "remove_barline", "label": "REMOVE THE LINE", "sub": "barlines as before", "on": false}]
		"gogo", "gogo_a", "gogo_b":
			title = "GO-GO  ·  %s TO %s" % [TkcPos.text(h.from), TkcPos.text(h.to)]
			rows = [{"id": "remove_gogo", "label": "REMOVE GO-GO", "sub": "", "on": false}]
		"section", "sec_end":
			title = "SECTION  ·  %s" % str(h.label).to_upper()
			rows = [{"id": "rename_section", "label": "RENAME…", "sub": "", "on": false},
				{"id": "remove_section", "label": "REMOVE SECTION", "sub": "the bars stay", "on": false}]
		"none":
			var pos := pos_at(p)
			_ctx.pos = pos
			_ctx.bar = bar_at(p)
			match h.track:
				"section":
					title = "TIMING  ·  BAR %d" % _ctx.bar
					rows = [{"id": "add_section", "label": "ADD SECTION HERE…", "sub": "bar %d to the row's end" % _ctx.bar, "on": false}]
				"gogo":
					title = "TIMING  ·  %s" % TkcPos.text(pos)
					rows = [{"id": "add_gogo", "label": "ADD GO-GO HERE", "sub": "one bar long: drag its ends", "on": false}]
				"flag":
					title = "TIMING  ·  %s" % TkcPos.text(pos)
					rows = [{"id": "add_tempo", "label": "ADD TEMPO HERE", "sub": "%s BPM now" % TkcDoc.fmt_decimal(cv.grid.doc.bpm_at(pos)), "on": false},
						{"id": "add_meter", "label": "ADD METER AT BAR %d…" % _ctx.bar, "sub": "", "on": false},
						{"id": "add_barline", "label": "BARLINE OFF AT BAR %d" % _ctx.bar, "sub": "", "on": false}]
				_:
					title = "SPEED  ·  %s" % TkcPos.text(pos)
					rows = [{"id": "add_key", "label": "ADD A KEY HERE", "sub": "at the speed the line has", "on": false}]
	ask_menu.emit(title, rows, gpos)
	return true


func menu_pick(id: String, gpos: Vector2) -> void:
	if edit == null:
		return
	var it: Dictionary = _ctx.get("item", {})
	match id:
		"step":
			_say_if(edit.set_curve(it.pos, null))
		"linear":
			_say_if(edit.set_curve(it.pos, TkcEdit.linear_curve()))
		"ease":
			_say_if(edit.set_curve(it.pos, TkcEdit.ease_curve()))
		"speed":
			ask_value.emit("speed", it, gpos, TkcDoc.fmt_decimal(it.speed))
		"remove_key":
			_say_if(edit.remove_scroll(it.pos))
		"remove_tempo":
			_say_if(edit.remove_tempo(it.pos))
		"remove_meter":
			_say_if(edit.remove_meter(it.bar))
		"flip_barline":
			_say_if(edit.set_barline(it.bar, not it.on))
		"remove_barline":
			_say_if(edit.remove_barline(it.bar))
		"remove_gogo":
			_say_if(edit.remove_gogo(it.from))
		"rename_section":
			ask_value.emit("section", it, gpos, str(it.label))
		"remove_section":
			_say_if(edit.remove_section(it.from))
		"add_section":
			ask_value.emit("section_new", {"from": _ctx.bar}, gpos, "section")
		"add_gogo":
			_add_gogo_at(_ctx.pos)
		"add_tempo":
			_say_if(edit.add_tempo(_ctx.pos, cv.grid.doc.bpm_at(_ctx.pos)))
		"add_meter":
			var m := cv.grid.doc.meter_at(_ctx.bar)
			ask_value.emit("meter_new", {"bar": _ctx.bar}, gpos, "%d/%d" % [m.x, m.y])
		"add_barline":
			_say_if(edit.set_barline(_ctx.bar, false))
		"add_key":
			_say_if(edit.insert_scroll(_ctx.pos))


func _add_tempo_here(p: Vector2) -> void:
	var pos := pos_at(p)
	_say_if(edit.add_tempo(pos, cv.grid.doc.bpm_at(pos)))


func _add_gogo_here(p: Vector2) -> void:
	_add_gogo_at(pos_at(p))


func _add_gogo_at(pos: Vector4i) -> void:
	var to := Vector4i(pos.x + 1, 0, 0, 1)
	_say_if(edit.add_gogo(pos, to))


## A value typed into the field the strip asked for. "" when done, else why not.
func apply_value(kind: String, ctx: Dictionary, text: String) -> String:
	text = text.strip_edges()
	match kind:
		"tempo":
			if not text.is_valid_float():
				return "a tempo is a number (BPM)"
			return edit.set_tempo(ctx.pos, TkcDoc.norm_decimal(TkcNum.typed(text)))
		"meter", "meter_new":
			var parts := text.split("/")
			if parts.size() != 2 or not parts[0].strip_edges().is_valid_int() or not parts[1].strip_edges().is_valid_int():
				return "a meter is NUM/DEN, like 3/4 or 6/8"
			var n := parts[0].strip_edges().to_int()
			var d := parts[1].strip_edges().to_int()
			return edit.set_meter(ctx.bar, n, d)
		"speed":
			if not text.is_valid_float():
				return "a speed is a number"
			return edit.set_scroll(ctx.pos, TkcDoc.norm_decimal(TkcNum.typed(text)))
		"section":
			return edit.rename_section(ctx.from, text)
		"section_new":
			var doc := cv.grid.doc
			var to := cv.grid.row_last_bar(cv.grid.row_of_bar(ctx.from))
			for s in doc.sections:  # up to the next section, if that is sooner
				if s.from > ctx.from:
					to = mini(to, s.from - 1)
			return edit.add_section(text, ctx.from, maxi(to, ctx.from))
	return "nothing to do"
